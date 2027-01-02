//  JinsbAPI.m
//  Swift-facing wrapper around the vendored jinsb 2.7.0/main runtime.

#import "JinsbAPI.h"
#import "JinsbSupport.h"
#import "Bridge.h"
#import "AppInject.h"
#import "Inject.h"
#import "Kernel.h"
#import "Prefs.h"
#import "Script.h"
#import "Sources.h"
#import "Resident.h"
#import "LastCall.h"
#import <UIKit/UIKit.h>
#import <pthread.h>
#import <sys/sysctl.h>

// Declared in Kernel.m (jinsb's Bootstrap globals are defined in Inject.m).
extern int g_inj_ready;
extern int g_rl_ready;
extern int g_inj_local;

static BOOL gStarting;
static BOOL gLifecycleInstalled;
static NSString *gLastBootstrapError;
static BOOL gLastCallPrepared;
static NSString *gLastCrashWho;
static NSString *gLastCrashWhat;

void jinsb_log_device_info(void) {
    char model[32] = {0}, build[32] = {0};
    size_t n = sizeof model - 1; sysctlbyname("hw.machine", model, &n, NULL, 0);
    n = sizeof build - 1; sysctlbyname("kern.osversion", build, &n, NULL, 0);
    NSMutableArray *a = [NSMutableArray array];
    for (NSDictionary *p in sources_installed())
        [a addObject:[NSString stringWithFormat:@"%@ %@%@", p[@"id"], p[@"version"] ?: @"?", rl_tweak_on(p[@"id"]) ? @"" : @" (off)"]];
    jinsb_log_append([[NSString stringWithFormat:@"[INFO] %s, iOS %@ (%s)", model, UIDevice.currentDevice.systemVersion, build] UTF8String]);
    jinsb_log_append([[NSString stringWithFormat:@"[INFO] from sources: %@", a.count ? [a componentsJoinedByString:@", "] : @"none"] UTF8String]);
}

void jinsb_prepare_last_call(void) {
    if (gLastCallPrepared) return;
    gLastCallPrepared = YES;
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject;
    NSString *who = nil, *what = nil;
    if (last_call_open([dir stringByAppendingPathComponent:@"last_call"], &who, &what)) {
        gLastCrashWho = who; gLastCrashWhat = what;
        jinsb_log_append([[NSString stringWithFormat:@"[JS %@] SpringBoard ended in the last run while this tweak was calling %@", who, what] UTF8String]);
    }
    last_call_stay_open([dir stringByAppendingPathComponent:@"last_call_stay"]);
    if (!gLastCrashWho && last_call_stayed(&who, &what)) {
        gLastCrashWho = who; gLastCrashWhat = what;
        jinsb_log_append([[NSString stringWithFormat:@"[JS %@] SpringBoard ended while this tweak was calling %@", who, what] UTF8String]);
    }
    [NSNotificationCenter.defaultCenter addObserverForName:LastCallEnded object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        gLastCrashWho = note.userInfo[@"who"]; gLastCrashWhat = note.userInfo[@"what"];
        jinsb_log_append([[NSString stringWithFormat:@"[JS %@] SpringBoard ended while this tweak was calling %@", gLastCrashWho ?: @"?", gLastCrashWhat ?: @"?"] UTF8String]);
    }];
}
NSString *jinsb_last_crash_who(void) { return gLastCrashWho; }
NSString *jinsb_last_crash_what(void) { return gLastCrashWhat; }
BOOL jinsb_resident_wanted(void) { return rl_resident_wanted(); }
void jinsb_resident_set_wanted(BOOL on) { [NSUserDefaults.standardUserDefaults setBool:on forKey:kResident]; }

static void jinsb_inject_hook(void) {
    int r = inject_bootstrap();
    jinsb_log_append(r == 0 ? "[INJ] RESULT: SpringBoard call channel ready"
                            : r == 2 ? "[INJ] RESULT: target threads armed"
                                     : "[INJ] RESULT: bootstrap failed");
}

static void jinsb_install_lifecycle(void) {
    if (gLifecycleInstalled) return;
    gLifecycleInstalled = YES;

    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserverForName:UIApplicationWillTerminateNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        if (g_rl_ready) {
            jinsb_log_append("[HOOK] app is terminating: removing hooks");
            rl_hooks_remove_all();
        }
    }];
    [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        // Same safety rule as jinsb's ViewController: a suspended app cannot
        // answer hook calls, so without a SpringBoard keep-alive assertion the
        // hooks come out until the app is opened again.
        if (g_rl_ready && !g_rl_keepalive && !g_inj_local) {
            jinsb_log_append("[HOOK] going to the background without keep-alive: hooks removed until the app is opened again");
            rl_hooks_remove_all();
        }
    }];
    [nc addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        if (g_rl_ready && !g_rl_keepalive && !g_inj_local) {
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                rl_hooks_install_pending();
            });
        }
    }];
}

BOOL jinsb_bridge_ready(void) { return g_rl_ready != 0; }
BOOL jinsb_bridge_starting(void) { return gStarting; }

void jinsb_bootstrap(void (^done)(NSString * _Nullable error)) {
    if (g_rl_ready) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(nil); });
        return;
    }
    if (gStarting) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(@"jinsb is already starting."); });
        return;
    }
    gStarting = YES;
    gLastBootstrapError = nil;

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *error = nil;
        prefs_keep_copy();
        jinsb_log_device_info();

        int run = kernel_run(jinsb_inject_hook);
        if (run != 0) {
            error = @"lara's kernel session is not ready, or the shared pump files could not be created.";
        } else if (!g_inj_ready) {
            error = @"jinsb's SpringBoard bootstrap failed. See the Jinsb log for the [INJ] lines.";
        } else if (rl_start() != 0) {
            error = @"jinsb's SpringBoard runtime did not start.";
        } else {
            int kept = rl_keepalive();
            if (kept != 0) {
                jinsb_log_append("[HOOK] SpringBoard keep-alive was not granted; hooks will be removed if lara leaves the foreground");
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                jinsb_install_lifecycle();
            });
        }

        // rl_start() spawns the hook thread and returns; installation of the
        // already-registered hooks happens asynchronously in that thread.  Give
        // it a moment so the completion message reflects the usual outcome.
        if (!error) sleep(1);

        gLastBootstrapError = error;
        gStarting = NO;
        dispatch_async(dispatch_get_main_queue(), ^{
            done(error);
        });
    });
}

void jinsb_remove_hooks(void) {
    if (g_rl_ready) rl_hooks_remove_all();
}

NSString *jinsb_log_text(void) {
    // jinsb_log_append keeps the buffer private; read it through the
    // notification-free helper below.
    extern NSString *jinsb_log_snapshot(void);
    return jinsb_log_snapshot();
}

void jinsb_log_clear(void) {
    extern void jinsb_log_reset(void);
    jinsb_log_reset();
}

NSString *jinsb_eval(NSString *code) {
    return script_eval(code ?: @"");
}

NSString *jinsb_hook_stats(void) {
    return rl_hook_stats() ?: @"";
}

#pragma mark - Sources

NSArray<NSDictionary<NSString *, id> *> *jinsb_sources_all(void) { return sources_all(); }
NSString * _Nullable jinsb_sources_add(NSString *url) { return sources_add(url); }
void jinsb_sources_remove(NSString *url) { sources_remove(url); }
void jinsb_sources_refresh(void (^done)(void)) { sources_refresh(done); }
void jinsb_sources_install(NSDictionary<NSString *, id> *package, void (^done)(NSString *)) { sources_install(package, done); }
void jinsb_sources_uninstall(NSString *identifier) { sources_uninstall(identifier); }
NSDictionary<NSString *, id> * _Nullable jinsb_sources_available(NSString *identifier) { return sources_available_package(identifier); }
void jinsb_sources_icon(NSDictionary<NSString *, id> *item, void (^done)(UIImage *)) { sources_icon(item, done); }
NSArray<NSDictionary<NSString *, id> *> *jinsb_sources_search(NSString *query, NSString *url) { return sources_search(query ?: @"", url); }
NSArray<NSDictionary<NSString *, id> *> *jinsb_sources_updates(void) { return sources_updates(); }
void jinsb_sources_update_all(void (^done)(NSString *)) { sources_update_all(done); }
NSArray<NSString *> *jinsb_sources_waiting(void) { return sources_waiting(); }
NSArray<NSDictionary<NSString *, id> *> *jinsb_sources_installed(void) { return sources_installed(); }
NSDictionary<NSString *, id> * _Nullable jinsb_installed_package(NSString *identifier) { return sources_installed_package(identifier); }
BOOL jinsb_script_start(NSString *identifier) { return script_start(identifier); }
void jinsb_script_set_active(NSString *identifier, BOOL active) { tweak_script_set_active(identifier, active); }
BOOL jinsb_script_is_running(NSString *identifier) { return tweak_script_is_running(identifier); }
BOOL jinsb_script_is_loaded(NSString *identifier) { return tweak_script_is_loaded(identifier); }
BOOL jinsb_app_is_running(NSString *bundle) { return app_is_running_tweaks(bundle); }
BOOL jinsb_app_is_entering(void) { return app_is_entering(); }
void jinsb_app_inject(NSString *bundle, void (^done)(NSString *)) { app_inject(bundle, done); }
NSArray<NSDictionary<NSString *, id> *> *jinsb_app_tweaks(NSString *bundle) { return app_tweaks(bundle); }
BOOL jinsb_tweak_on(NSString *identifier) { return rl_tweak_on(identifier); }
void jinsb_tweak_set(NSString *identifier, BOOL on) { rl_tweak_set(identifier, on); }
BOOL jinsb_tweak_fits(NSString *identifier) { return rl_tweak_fits(identifier); }
BOOL jinsb_device_fits(NSString *only) { return rl_device_fits(only); }
NSComparisonResult jinsb_compare_versions(NSString *a, NSString *b) { return sources_compare_versions(a, b); }

#pragma mark - Preferences

NSArray<NSDictionary<NSString *, id> *> *jinsb_prefs_schema(NSString *identifier) { return prefs_schema(identifier); }
id _Nullable jinsb_prefs_get(NSString *identifier, NSString *key) { return prefs_get(identifier, key); }
void jinsb_prefs_set(NSString *identifier, NSString *key, id value) { prefs_set(identifier, key, value); }
void jinsb_prefs_reset(NSString *identifier) { prefs_reset(identifier); }
NSArray<NSDictionary<NSString *, id> *> *jinsb_prefs_switches(void) { return prefs_switches(); }
