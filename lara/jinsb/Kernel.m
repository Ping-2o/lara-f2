//  Kernel.m
//  lara-f2 adaptation of jinsb 2.1.1's Kernel.m.
//
//  jinsb's injector only needs a small kernel surface (fc_kread, fc_kwrite64,
//  fc_proc, fc_task, fc_strip and fc_kernel_39bit).  lara-f2 already owns a
//  live kernel read/write session, so this adapter routes those calls through
//  lara's ds_* primitives instead of opening a second terminus/ANE session.
//  The injection algorithm itself is jinsb's and is left untouched.

#import "Kernel.h"
#import "../kexploit/krw_bridge.h"
#import "../kexploit/pe/sbx.h"
#import <UIKit/UIKit.h>
#import <sys/sysctl.h>
#import <unistd.h>
#import <string.h>

extern void app_log(const char *line);
extern int sbx_escape(uint64_t self_proc);

static uint64_t gProc, gTask, gAnchor;

uint64_t fc_strip(uint64_t pointer) {
    register uint64_t x0 __asm__("x0") = pointer;
    __asm__(".long 0xdac147e0" : "+r"(x0));      // xpacd x0
    return x0;
}

int fc_kernel_39bit(void) {
    return (ds_get_kernel_base() >> 40) == 0xffffff;
}

// Keep jinsb's address sanity checks.  A bad structure offset must end the
// bootstrap with an error, not with a kernel read of a wild address.
static int addr_ok(uint64_t a) {
    uint64_t base = ds_get_kernel_base();
    uint64_t v = a | 0xff00000000000000ull;
    uint64_t kb = base | 0xff00000000000000ull;
    uint64_t heap = gAnchor | 0xff00000000000000ull;
    if (!base) return 0;
    if (v >= kb - 0x4000000ull && v < kb + 0x10000000ull) return 1;
    if (fc_kernel_39bit() && gAnchor) {
        return (v > heap ? v - heap : heap - v) < (96ull << 30);
    }
    return v >= 0xfffffe0000000000ull && v < 0xfffffffffffff000ull;
}

int fc_kread(uint64_t address, void *out, uint32_t size) {
    if (!out || !size) return -1;
    if (!addr_ok(address) || !addr_ok(address + size - 1)) {
        static int said;
        if (said++ < 4) app_log([[NSString stringWithFormat:@"[K] read of 0x%llx refused: not an address of kernel memory", address] UTF8String]);
        return -1;
    }

    // lara's ds_kread64 is the verified read path; copy qwords across, the
    // same way lara's own buffer helper does.
    uint8_t *dst = (uint8_t *)out;
    uint64_t packed[2] = {0, 0};
    uint64_t cursor = address;
    uint32_t remaining = size;

    while (remaining > 0) {
        uint64_t base = cursor & ~7ULL;
        uint64_t v = 0;
        if (!ds_kread64_checked(base, &v)) {
            return -1;
        }
        size_t off = (size_t)(cursor & 7ULL);
        size_t n = 8 - off;
        if (n > remaining) n = remaining;
        memcpy(dst, ((const uint8_t *)&v) + off, n);
        dst += n;
        cursor += n;
        remaining -= (uint32_t)n;
    }
    (void)packed;
    return 0;
}

uint64_t fc_proc(void) { return gProc; }
uint64_t fc_task(void) { return gTask; }

int fc_kwrite64(const char *what, uint64_t address, uint64_t value, int live) {
    uint64_t old = 0, now = 0;
    if ((address & 7) || fc_kread(address, &old, 8)) {
        app_log([[NSString stringWithFormat:@"[K] %s: cannot read 0x%llx", what, address] UTF8String]);
        return -1;
    }
    if (old == value) return 0;

    for (int attempt = 0; attempt < 3; attempt++) {
        int ok;
        if (live || value == 0 || value > old) {
            // jinsb's one-store path: a raised value, a cleared field, or a
            // field of a thread that may run at any moment ("live").
            ok = ds_kwrite64_exact(address, value) ? 0 : -1;
        } else {
            // jinsb's lowering path: old -> 0, a few milliseconds, then 0 -> new.
            ok = ds_kwrite64_exact(address, 0) ? 0 : -1;
            if (!ok) {
                usleep(2000);
                ok = ds_kwrite64_exact(address, value) ? 0 : -1;
            }
        }
        if (ok) {
            app_log([[NSString stringWithFormat:@"[K] %s: store at 0x%llx failed", what, address] UTF8String]);
            return -1;
        }
        if (live) return 0;

        for (int i = 0; i < 40; i++) {
            if (fc_kread(address, &now, 8)) return -1;
            if (now == value) return 0;
            usleep(5000);
        }
        app_log([[NSString stringWithFormat:@"[K] %s: 0x%llx reads 0x%llx, wanted 0x%llx (was 0x%llx), attempt %d",
                  what, address, now, value, old, attempt] UTF8String]);
        old = now;
    }
    return -1;
}

static int g_sessions;
int kernel_busy(void) { return g_sessions; }
static int kernel_session(void (*hook)(void)) {
    if (!ds_is_ready()) {
        app_log("[K] RESULT: lara kernel read/write is not ready");
        return -1;
    }

    uint64_t proc = fc_strip(ds_get_our_proc());
    uint64_t task = fc_strip(ds_get_our_task());
    if (!proc || !task) {
        app_log("[K] RESULT: own proc / task not available from lara's kernel session");
        return -1;
    }
    gProc = proc;
    gTask = task;
    gAnchor = proc;

    // The call pumps are files shared with SpringBoard under /private/var/tmp.
    // jinsb asks the sandbox for read-write extensions here.  lara's equivalent
    // is its root-path extension escape; make sure it has been applied.
    if (sbx_escape(ds_get_our_proc()) != 0) {
        app_log("[K] RESULT: lara sandbox escape is not available; the shared pump files cannot be created");
        return -1;
    }

    app_log([[NSString stringWithFormat:@"[K] using lara kernel read/write (slide 0x%llx, proc 0x%llx, task 0x%llx)",
              ds_get_kernel_slide(), proc, task] UTF8String]);

    hook();

    app_log("[K] kernel session left open for lara");
    return 0;
}
int kernel_run(void (*hook)(void)) { g_sessions++; int r = kernel_session(hook); g_sessions--; return r; }

int kernel_selftest(void) {
    return -1;
}
