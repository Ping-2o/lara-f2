//  JinsbSupport.m
//  Glue for the vendored jinsb 2.6.0/main runtime.

#import "JinsbSupport.h"
#import "Bridge.h"
#import "Script.h"
#import "Sources.h"
#import <UIKit/UIKit.h>
#import <os/log.h>
#import <pthread.h>
#import <mach-o/dyld.h>
#import <stdatomic.h>

NSString *const JinsbLogDidChange = @"JinsbLogDidChange";

static NSMutableString *gJinsbLog;
static pthread_mutex_t gJinsbLogLock = PTHREAD_MUTEX_INITIALIZER;
static _Atomic long gLastMinute;

const struct mach_header_64 *jinsb_mh(void) {
    static const struct mach_header_64 *header;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        header = (const struct mach_header_64 *)_dyld_get_image_header(0);
    });
    return header;
}

void jinsb_log_append(const char *line) {
    if (!line) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gJinsbLog = [NSMutableString string];
    });

    NSString *s = [NSString stringWithUTF8String:line] ?: @"(non-utf8 line)";
    pthread_mutex_lock(&gJinsbLogLock);
    [gJinsbLog appendFormat:@"%@\n", s];
    if (gJinsbLog.length > 1500000) {
        [gJinsbLog deleteCharactersInRange:NSMakeRange(0, 500000)];
    }
    pthread_mutex_unlock(&gJinsbLogLock);

    os_log_with_type(OS_LOG_DEFAULT, OS_LOG_TYPE_DEFAULT, "[jinsb] %{public}s", line);
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:JinsbLogDidChange object:nil];
    });
}

NSString *jinsb_log_snapshot(void) {
    pthread_mutex_lock(&gJinsbLogLock);
    NSString *copy = gJinsbLog ? [gJinsbLog copy] : @"";
    pthread_mutex_unlock(&gJinsbLogLock);
    return copy;
}

void jinsb_log_reset(void) {
    pthread_mutex_lock(&gJinsbLogLock);
    [gJinsbLog setString:@""];
    pthread_mutex_unlock(&gJinsbLogLock);
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:JinsbLogDidChange object:nil];
    });
}

void app_log(const char *line) {
    jinsb_log_append(line);
}

// ---- pieces of jinsb's app target that are not part of this port ----

// Cylinder's compiled tweak is not bundled here; keep the preference row valid
// if a schema ever asks for it.
NSArray<NSString *> *jinsb_cylinder_options(void) {
    return @[ @"Cube" ];
}

// Sources.m installs script packages and asks whichever engine owns the
// package to start or stop it.  In this port that is always SpringBoard's
// JavaScript engine (Script.m); the multi-app AppEngine variants are not built.
void tweak_script_set_active(NSString *identifier, BOOL on) {
    script_set_active(identifier, on);
}

BOOL tweak_script_is_running(NSString *identifier) {
    return script_is_running(identifier);
}

BOOL tweak_script_is_loaded(NSString *identifier) {
    return script_is_loaded(identifier);
}
