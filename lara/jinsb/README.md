# jinsb 2.1.1 in lara-f2

This folder vendors the runtime half of [jinsb 2.1.1](https://github.com/34306/jinsb) (`ba41305`) by **34306** ([https://github.com/34306](https://github.com/34306)) so its tweaks can be managed from lara-f2's Tweaks tab (PR #310). See `NOTICE_jinsb.txt`.

## What is kept from jinsb

- `Script.m` — jinsb's own JavaScript prelude and script engine (`cls`, `hook`, `always`, `filter`, `views`, `after`, `every`, `pref`, `onPrefs`, `onSwitch`, `whenGone`, `log`, `device`).
- `Inject.m`, `Hook.m`, `Pump.m`, `Bridge.m`, `TweakRT.m` — jinsb's kernel-assisted SpringBoard call channel, hook engine and remote script runtime.
- `Sources.m`, `default_source.json` — the real jinsb `repo.json` / `packages` source format, inline scripts, external `file` + `sha256`, version comparison and installed-package storage.
- `Prefs.m` — jinsb preferences storage and schema.

Scripts run through jinsb's engine, not lara-f2's `JSTweakEngine` / RemoteCall JavaScript shims.

## lara-f2 adaptations

- `Kernel.m` routes jinsb's small kernel surface (`fc_kread`, `fc_kwrite64`, `fc_proc`, `fc_task`, `fc_strip`, `fc_kernel_39bit`) through lara-f2's existing kernel read/write session instead of opening a second terminus/ANE session.
- `JinsbSupport.m` replaces the parts of jinsb's app target that are not part of this port (`app_log`, the compiled-tweak symbols and the main Mach-O header lookup for Debug builds).
- `JinsbAPI.m` exposes the runtime to Swift.
- `Jinsb*.swift` provides the Jinsb section under Tweaks: bridge status/inject, installed tweaks with switches and settings, sources/package browser, bridge log and JavaScript console.

## Scope note

SpringBoard-targeted jinsb source tweaks run with jinsb's native semantics. Compiling C/Objective-C tweaks into the app and jinsb's per-app injection tab are outside this port: app-specific packages can be installed/removed but stay idle and are shown as "App Tweaks (Idle)".
