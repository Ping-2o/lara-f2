//  JinsbAPI.h
//  Swift-facing entry points for the vendored jinsb 2.7.0/main runtime.
//  The implementation forwards to jinsb's own Sources/Script/Prefs/Bridge code.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const JinsbLogDidChange;

// Bridge / injection lifecycle.
BOOL jinsb_bridge_ready(void);
BOOL jinsb_bridge_starting(void);
void jinsb_bootstrap(void (^done)(NSString * _Nullable error));
void jinsb_remove_hooks(void);
NSString *jinsb_log_text(void);
void jinsb_log_clear(void);
NSString *jinsb_eval(NSString *code);
NSString *jinsb_hook_stats(void);

// Sources (jinsb repo.json format; 2.7.0 search/updates/Update All).
NSArray<NSDictionary<NSString *, id> *> *jinsb_sources_all(void);
NSString * _Nullable jinsb_sources_add(NSString *url);
void jinsb_sources_remove(NSString *url);
void jinsb_sources_refresh(void (^ _Nullable done)(void));
void jinsb_sources_install(NSDictionary<NSString *, id> *package, void (^done)(NSString * _Nullable error));
void jinsb_sources_uninstall(NSString *identifier);
NSDictionary<NSString *, id> * _Nullable jinsb_sources_available(NSString *identifier);
void jinsb_sources_icon(NSDictionary<NSString *, id> *item, void (^done)(UIImage * _Nullable image));
NSArray<NSDictionary<NSString *, id> *> *jinsb_sources_search(NSString *query, NSString * _Nullable url);
NSArray<NSDictionary<NSString *, id> *> *jinsb_sources_updates(void);
void jinsb_sources_update_all(void (^done)(NSString * _Nullable error));
NSArray<NSString *> *jinsb_sources_waiting(void);

// Installed scripts.
NSArray<NSDictionary<NSString *, id> *> *jinsb_sources_installed(void);
NSDictionary<NSString *, id> * _Nullable jinsb_installed_package(NSString *identifier);
BOOL jinsb_script_start(NSString *identifier);
void jinsb_script_set_active(NSString *identifier, BOOL active);
BOOL jinsb_script_is_running(NSString *identifier);
BOOL jinsb_script_is_loaded(NSString *identifier);
BOOL jinsb_app_is_running(NSString *bundle);
BOOL jinsb_app_is_entering(void);
void jinsb_app_inject(NSString *bundle, void (^done)(NSString * _Nullable error));
NSArray<NSDictionary<NSString *, id> *> *jinsb_app_tweaks(NSString *bundle);
BOOL jinsb_tweak_on(NSString *identifier);
void jinsb_tweak_set(NSString *identifier, BOOL on);
BOOL jinsb_tweak_fits(NSString *identifier);
BOOL jinsb_device_fits(NSString * _Nullable only);

// Preferences (package "prefs", plus the settings UI).
NSArray<NSDictionary<NSString *, id> *> *jinsb_prefs_schema(NSString *identifier);
id _Nullable jinsb_prefs_get(NSString *identifier, NSString *key);
void jinsb_prefs_set(NSString *identifier, NSString *key, id _Nullable value);
void jinsb_prefs_reset(NSString *identifier);
NSArray<NSDictionary<NSString *, id> *> *jinsb_prefs_switches(void);
NSComparisonResult jinsb_compare_versions(NSString *a, NSString *b);

// Stay-without-lara (Resident.m / resident.js), crash attribution (LastCall.m), device info.
BOOL jinsb_resident_wanted(void);
void jinsb_resident_set_wanted(BOOL on);
void jinsb_log_device_info(void);
void jinsb_prepare_last_call(void);
NSString * _Nullable jinsb_last_crash_who(void);
NSString * _Nullable jinsb_last_crash_what(void);

NS_ASSUME_NONNULL_END
