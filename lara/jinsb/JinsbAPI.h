//  JinsbAPI.h
//  Swift-facing entry points for the vendored jinsb 2.1.1 runtime.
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

// Sources (jinsb 2.1.1 repo.json format).
NSArray<NSDictionary<NSString *, id> *> *jinsb_sources_all(void);
NSString * _Nullable jinsb_sources_add(NSString *url);
void jinsb_sources_remove(NSString *url);
void jinsb_sources_refresh(void (^ _Nullable done)(void));
void jinsb_sources_install(NSDictionary<NSString *, id> *package, void (^done)(NSString * _Nullable error));
void jinsb_sources_uninstall(NSString *identifier);
NSDictionary<NSString *, id> * _Nullable jinsb_sources_available(NSString *identifier);
void jinsb_sources_icon(NSDictionary<NSString *, id> *item, void (^done)(UIImage * _Nullable image));

// Installed scripts.
NSArray<NSDictionary<NSString *, id> *> *jinsb_sources_installed(void);
NSDictionary<NSString *, id> * _Nullable jinsb_installed_package(NSString *identifier);
BOOL jinsb_script_start(NSString *identifier);
void jinsb_script_set_active(NSString *identifier, BOOL active);
BOOL jinsb_script_is_running(NSString *identifier);
BOOL jinsb_tweak_on(NSString *identifier);
void jinsb_tweak_set(NSString *identifier, BOOL on);
BOOL jinsb_tweak_fits(NSString *identifier);
BOOL jinsb_device_fits(NSString * _Nullable only);

// Preferences (package "prefs", plus the settings UI).
NSArray<NSDictionary<NSString *, id> *> *jinsb_prefs_schema(NSString *identifier);
id _Nullable jinsb_prefs_get(NSString *identifier, NSString *key);
void jinsb_prefs_set(NSString *identifier, NSString *key, id _Nullable value);
void jinsb_prefs_reset(NSString *identifier);
NSComparisonResult jinsb_compare_versions(NSString *a, NSString *b);

NS_ASSUME_NONNULL_END
