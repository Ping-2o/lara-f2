//
//  USBDebugWake.m
//  lara-f2
//
//  In-process wake helpers for idle daemons whose threads are blocked in
//  kernel waits (the RemoteCall guard AST only fires on return to userspace).
//  These send from lara's own process, so they never touch another RC session.
//

#import <Foundation/Foundation.h>
#import <JavaScriptCore/JavaScriptCore.h>
#import <xpc/xpc.h>
#import <notify.h>
#import <mach/mach.h>
#import <mach/mach_vm.h>
#import <stdint.h>
#import <stdbool.h>

// Private/exported JavaScriptCore symbols (present in the iOS SDK tbd, but not
// declared in public headers): obtain a context's group and set a watchdog that
// terminates execution when the callback returns true.
typedef bool (*LaraJSShouldTerminateCallback)(JSContextRef ctx, void *context);
extern JSContextGroupRef JSContextGetGroup(JSContextRef ctx);
extern void JSContextGroupSetExecutionTimeLimit(JSContextGroupRef group,
                                                double limit,
                                                LaraJSShouldTerminateCallback callback,
                                                void *context);

static bool lara_usdbg_js_should_terminate(JSContextRef ctx, void *context) {
    (void)ctx;
    (void)context;
    return true;
}

void lara_usdbg_js_set_timeout(void *ctxObj, double seconds) {
    if (!ctxObj) return;
    JSContext *ctx = (__bridge JSContext *)ctxObj;
    JSGlobalContextRef global = ctx.JSGlobalContextRef;
    if (!global) return;
    JSContextGroupRef group = JSContextGetGroup(global);
    if (!group) return;
    JSContextGroupSetExecutionTimeLimit(group, seconds, lara_usdbg_js_should_terminate, NULL);
}

void lara_usdbg_xpc_wake(const char *service) {
    if (!service) return;
    xpc_connection_t conn = xpc_connection_create(
        service, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
    if (!conn) return;
    xpc_connection_set_event_handler(conn, ^(xpc_object_t event) {
        (void)event;
    });
    xpc_connection_resume(conn);
    xpc_object_t msg = xpc_dictionary_create(NULL, NULL, 0);
    if (msg) {
        xpc_connection_send_message(conn, msg);
    }
}

void lara_usdbg_notify_post(const char *name) {
    if (name) notify_post(name);
}

bool lara_usdbg_safe_mem_read(uint64_t addr, void *buf, uint64_t len) {
    if (!buf || len == 0) return false;
    mach_vm_size_t out = 0;
    kern_return_t kr = mach_vm_read_overwrite(
        mach_task_self(), (mach_vm_address_t)addr, (mach_vm_size_t)len,
        (mach_vm_address_t)(uintptr_t)buf, &out);
    return kr == KERN_SUCCESS && out == len;
}

bool lara_usdbg_safe_mem_write(uint64_t addr, const void *buf, uint64_t len) {
    if (len == 0) return true;
    if (!buf) return false;
    kern_return_t kr = mach_vm_write(
        mach_task_self(), (mach_vm_address_t)addr,
        (vm_offset_t)(uintptr_t)buf, (mach_msg_type_number_t)len);
    return kr == KERN_SUCCESS;
}
