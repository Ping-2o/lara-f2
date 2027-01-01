//  JinsbSupport.h
//  Small glue shared by the jinsb 2.1.1 runtime files vendored into lara-f2.

#import <Foundation/Foundation.h>
#import <mach-o/loader.h>

#ifdef __cplusplus
extern "C" {
#endif

// The main executable's Mach-O header.  jinsb's original code uses
// &_mh_execute_header directly, which is unavailable when Xcode links Debug
// builds as lara.debug.dylib.
const struct mach_header_64 *jinsb_mh(void);

// Set by Script.m / Sources.m; implemented by the wrapper so Swift can show
// a live log without changing jinsb's logging call sites.
void jinsb_log_append(const char *line);

#ifdef __cplusplus
}
#endif
