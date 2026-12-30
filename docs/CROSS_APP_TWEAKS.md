# Cross-App Tweak Visibility

## Problem

RemoteCall-based visual tweaks (StatBar, NiceBar, StageStrip, SystemColor,
StatusBarPalette) only affect SpringBoard.  When you switch to any other app
the tweak UI disappears because:

1. RemoteCall sessions target SpringBoard's process (`mgr.sbProc`).
   Every UIWindow, UILabel, or UIView the tweaks create lives in
   SpringBoard's window-server session.
2. When a foreground app activates, its windows cover SpringBoard's.
   There is no cross-process UIWindow hierarchy.
3. JS tweaks (JSTweakEngine / RepoTweaks) route every `r_msg2` /
   `r_class` call through `activeRemote()` which always returns
   `mgr.sbProc`.

## Approaches

### A. File-based tweaks — already system-wide (SystemColor)

`SystemColor.swift` patches `DarkStandard.car` via VFS overwrite.  The file
change is on disk and **does** affect all apps — but apps cache the
compiled asset catalog in memory.  They see the new colors only after they
are killed and relaunched.

**Improvement — post-apply app termination:**

After `SystemColor` writes the patched `.car`, call SpringBoard's
`terminateApplicationGroup:forReason:` via RemoteCall to kill backgrounded
apps.  On next launch each app reopens the patched `.car`.

Also patch **both** `DarkStandard.car` and `LightStandard.car` so both
appearance modes are covered.

### B. Multi-process RemoteCall

CHRemote can target **any** process if you have its task port — it is not
SpringBoard-specific.  `ch_remote_set_session()` just takes a
`RemoteCall *`.

Theoretically you can:

1. Enumerate running app PIDs (via `sysctl` or task-port walk).
2. Open a RemoteCall session to the foreground app.
3. Create overlay UIWindows there, the same way StatBar does in
   SpringBoard.
4. Tear down when the app backgrounds.

**Drawbacks:** each app switch needs a fresh RemoteCall init (~200 ms on
MTE devices), every overlay has to be recreated, and the target app
can crash or be killed at any time.  Battery and stability cost is
high.

### C. kwrite to shared-cache color tables

The dyld shared cache maps CoreUI and UIKit into every process.
If a color constant lives in a read-only shared page, a `kwrite`
to that physical page changes it everywhere.  This is the most
powerful path:

- Patch `+[UIColor systemBackgroundColor]`'s return or the
  UIColor catalog lookup table in-place.
- Every app that calls the patched symbol gets the new color
  without a restart.

**Risk:** writing the wrong offset corrupts every process.  Needs
per-build offset work and is fragile across iOS versions.

### D. jinsb-style JS injection inside the target process

jinsb runs a JavaScriptCore context **inside SpringBoard** (not in the
host app).  Its `hook()` function uses ObjC runtime APIs (`method_setImplementation`)
directly in the target process, so hooks persist across UI updates.

lara could replicate this by:

1. `dlopen("JavaScriptCore")` in the target via RemoteCall.
2. `JSGlobalContextCreate` + `JSEvaluateScript` to run a tweak
   script inside the target process.
3. The script would have full ObjC runtime access — `hook()`,
   `views()`, `cls()` all work natively.

Combined with approach B (multi-process RemoteCall), this gives
true cross-app tweak execution.

**Complexity:** high.  Needs a small native bootstrap shim injected
into each target, error handling for apps that restrict JIT, and
lifecycle management when apps suspend.

### E. Hybrid: file-patch + app-kill (recommended first step)

Combine approach A with selective app termination:

1. SystemColor patches `.car` files on disk (already works).
2. After apply, kill cached apps via RemoteCall so they reload.
3. Add LightStandard.car patching for light-mode coverage.

This is the lowest-risk path that gives system-wide color tweaks
today.  The other approaches (B/C/D) are future work once the
primitives are proven.

## jinsb Integration

[34306/jinsb](https://github.com/34306/jinsb) is a JS tweak engine
that runs scripts inside SpringBoard via its own injection mechanism.
Its API is:

| jinsb API | lara equivalent | Status |
|-----------|----------------|--------|
| `cls("Name")` | `r_class("Name")` | Shim added |
| `obj.call("sel:", arg)` | `r_msg2(obj, "sel:", arg)` | Shim added |
| `views("Name")` | (new) view enumeration via RemoteCall | Shim added |
| `hook("Class", "sel:", fn)` | — | Needs in-process JS (approach D) |
| `after(s, fn)` | `setTimeout(fn, s*1000)` | Shim added |
| `every(s, fn)` | `setInterval(fn, s*1000)` | Shim added |
| `pref("key")` | `r_pref_str("key")` | Shim added |
| `log(...)` | `log(...)` | Already identical |
| `device` | (new) device-info global | Shim added |
| `onSwitch(fn)` | — | Future: needs engine lifecycle event |
| `whenGone(obj, sel, arg)` | — | Future: needs dealloc tracking |

The `JinsbCompatShim` layer (added in this PR) installs the jinsb
API names as aliases into `JSTweakEngine`'s JSContext so that
jinsb-format scripts run on lara's existing RemoteCall bridge
without modification, except for `hook()` which requires native
method swizzling.

### jinsb source format

jinsb sources use a `source.json` with:

```json
{
  "name": "...",
  "tweaks": [{ "id": "...", "name": "...", "version": "...", ... }]
}
```

Scripts live at `tweaks/<id>/tweak.js` relative to the source URL.
`RepoTweaksStore` now detects this format and resolves relative
script paths when refreshing a jinsb-format source.
