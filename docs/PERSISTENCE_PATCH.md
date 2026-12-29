# v1.1.0 persistence/A13 patch (iPhone 11, iOS 27.2.1)

This branch is based on `v1.1.0` and adds:

## 1. Preference tweaks no longer reset on respring/reboot

`PreferenceStore.write` now calls `lara_flush_cfprefsd()` after a verified
plist overwrite (the same fix that Liquid Glass already used). cfprefsd keeps
its own cached copy of `.GlobalPreferences`, `com.apple.springboard`,
`com.apple.camera`, etc.; without dropping that cache it could write stale
values back over the edited plist during respring or reboot, making System /
Animation / Camera tweaks look reset.

## 2. Tweak Loader runtime tweaks are restored automatically

Runtime effects (Home scale, columns, labels, Snow, IconBounce, Cylinder,
Gravity Lite, linked SnowBoard Lite theme) live in SpringBoard's memory and
are lost when SpringBoard restarts. `LaraTweakAutoApply` now watches
`laramgr.shared.$rcready`, detects a new SpringBoard PID after respring or
reboot, and calls `LoaderSession.reapply()` with the saved configuration once
RemoteCall is connected. No toggles need to be touched again.

`LaraLoaderScreen` shares that same session with the coordinator, and
`LaraTweakHost` synchronizes UserDefaults after apply so a respring triggered
immediately after Apply cannot lose the ownership records.

Limitation: lara-f2 is data-only and intentionally has no launchd/boot
persistence. After a full reboot you still need to open lara and run the
exploit + RemoteCall again; the tweaks then re-apply themselves automatically.

## 3. A13/h12 and stability fixes from v1.1.1-v1.1.3

Ported the hotfixes needed for iPhone 11 (A13/h12, 39-bit):
- native h12 family selection for template loading and slide pin
- `krw_clone_mlir` null/empty guards and `gANEModel` guard
- Terminus runtime geometry/profile safety gating (legacy F2 path for
  non-redirect / wide-VA / MTE targets)
- VFS/SBX 25-second timeouts, wide-VA sandbox seed handle match
- dirtyZero iOS 27 compatibility filter

Build number bumped to 45.
