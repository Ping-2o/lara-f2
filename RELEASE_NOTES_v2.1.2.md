# lara-f2 v2.1.2

Full release on `main` (not a pre-release). Version 2.1.2, build 55.

## jinsb port updated: 2.1.1 → 2.6.0 / main (`b16602c`)

The vendored jinsb runtime under `lara/jinsb/` was updated from jinsb 2.1.1
(PR #310) to upstream **jinsb 2.6.0 / main** (`b16602c`, 2027-01-02), keeping
lara-f2's integration (`JinsbSupport` glue, lara kernel bridge, SwiftUI pages,
profile-driven offsets, no hardcoded kernel addresses). Provenance headers were
added to every adapted runtime file; jinsb credit to **34306**
(https://github.com/34306) and all existing credits/licenses are preserved.

Upstream 2.2–2.6 logic ported/adapted:
- **Sources search, large sources, updates / Update All** (`Sources.m/.h`,
  `JinsbSourcesView`, `JinsbView`): 64 MB index limit, `sources_search` /
  `sources_match` / `sources_words`, `sources_updates` / `sources_update_all` /
  `sources_waiting`, stat-cached installed package reads, clearer repo.json
  errors, source duplicate detection, copy/share source address, source error
  footer, per-source and all-source search, Updates section + Update All,
  waiting footer when an updated script still has its old version running.
- **Tweak crash attribution including SpringBoard scripts** (`LastCall.h/.m`,
  `Script.m`, `Bridge.m`, `JinsbAPI.m`, `JinsbLogView`): the active script
  message is recorded in a small mapped file, `[JS <tweak>] SpringBoard ended
  while this tweak was calling <selector>` is logged, and the log view shows a
  crash attribution banner.
- **Runtime SpringBoard ivar writes + stable ivar lookup** (`TweakRT.m`,
  `RLTweak.h`): `rl_setIvarObject()`, preserved `tl_last` across pump calls,
  larger ivar name/type buffers, `rl_object_getIvar` safety.
- **Tweaks stay when jinsb/lara is closed** (`Resident.h/.m`, `resident.js`,
  `stay.json`, `Script.m`, `Bridge.m`, `TweakRT.m`, `JinsbAPI`/`JinsbView`
  "Stay without lara" toggle): script tweaks run in SpringBoard's own
  JavaScriptCore engine via TouchML/NSInvocation, adopt an earlier engine,
  follow prefs (`setPrefs`), and fall back to lara's script engine when the
  resident engine is unavailable. `kernel_busy()` added to the lara Kernel
  adapter.
- **Script API additions** (`Script.m/.h`): `setPref(key, value)`,
  `traffic()`, `post(name)`, long-call/ended-target logging, `rl_refused`
  reporting, resident eval (`@` prefix in the console).
- **Bridge hardening** (`Bridge.m/.h`, `Hook.m`, `Pump.m`): copy SpringBoard
  lists in one turn before import (#99), refuse constraints between views with
  no common root (#99), `rl_protect()`, `rl_gone_message()` / `rl_gone_clear()`,
  `rl_tweak_switched()`, faster pump exit when SpringBoard ended, `class_replaceMethod`
  for hook aliases left by an earlier run, target mode/live-channel fixes from
  upstream 2.4/2.5.
- **Injection updates** (`Inject.m`): upstream 2.6 target/live-channel fixes
  (single main thread for live processes, AST_DEBUG_ASSERT mask, shared-file
  fallback paths for live targets, keyboard channel support, launch-in-another-app
  check, background-start deadline), with lara's `jinsb_mh()` and
  `JinsbSupport` adaptations retained.
- **Prefs** (`Prefs.m/.h`): `prefs_switches()`, idempotent `prefs_keep_copy()`;
  slider decimals in the SwiftUI prefs view.
- **UI updates** (`JinsbView`, `JinsbSourcesView`, `JinsbLogView`,
  `JinsbPrefsView`, `JinsbAPI`): search in installed tweaks, Updates/Update All,
  source search + context copy/share, device + build + installed-source list
  logged at Inject (`[INFO] <model>, iOS <ver> (<build>)`), crash banner,
  console API text updated to 2.6.0, about text updated to 2.6.0/main.
- **Tweaks UI cleanup**: removed jinsb version labels/mentions from the Tweaks tab and jinsb views/localization strings (`Jinsb`, API text now says "jinsb" without a version); the jinsb credit in Credits (author 34306) and licenses/notices remain intact.
- Not applicable to lara's integrated port and not bundled: jinsb's compiled
  built-in tweaks (Atria/NetHUD/2nd/MilkyWay/ClipLog/Themes/Fonts/KeyboardStyle),
  per-app AppEngine injection, KeepRunning background relaunch, Shortcuts
  action, Logos→JS tooling (upstream tooling remains at 34306/jinsb).

## On-device verification (iPhone17,5, iOS 27.0 RC 24A435, 39-bit non-MTE)

Signed development build installed via `devicectl` (version 2.1.2, build 55):
- `-rctest -rctarget SpringBoard`:
  - `[selftest] done`, `libkrw selftest rc=0`
  - `[rctest] RemoteCall init OK lastInitError=none`
  - `[rctest] remote getpid ret=0x35a (858) target_pid=858 match=1`
  - remote `mmap` + `remote_write64`/`remoteRead64` match=1
  - `[rctest] done ok=0`, `[rctest] result=0`,
    `SOCKET_CARRIER DEINIT PASS reads=13586 writes=70 queue_restored=1`,
    exit 0, no panic/hang.
- `-jinsbtest` (new lightweight smoke flag):
  - `[jinsbtest] bootstrap=1 ready=1 err=none eval=2 hook="function" resident=1 residentEval=2 device=1 build=1`
  - jinsb SpringBoard bootstrap succeeded; script engine returned `1+1 = 2`,
    `typeof hook = "function"`; resident engine inside SpringBoard returned
    `@1+1 = 2`; device/build info present in the jinsb log; hooks removed and
    `SOCKET_CARRIER DEINIT PASS reads=4119 writes=137 queue_restored=1`,
    exit 0, no panic/hang.
- Selftests pass; clean runtime stop; no long sweeps run.

## Verification

- Release `iphoneos` build (unsigned, `lara.xcodeproj`/scheme `lara`):
  **BUILD SUCCEEDED**, version 2.1.2 (55).
- Built binary markers: `removed-tweak-name` = 0, literal `\n` = 0, no kernelcache
  download/fetch/fetchkcache strings, 18 sealed Terminus template families,
  credits/licenses/notices intact including jinsb, `resident.js`/`stay.json`
  bundled.
- `git diff --check` clean.

## Caveats

- 42-bit/MTE hardware (A19/A20/iPhone18,x/19,x) is still unavailable locally;
  the 42-bit/MTE KRW + RemoteCall path remains compile/static verified only.
- jinsb built-in compiled tweaks and per-app injection remain out of scope for
  lara's integrated port (source/SpringBoard script tweaks are supported).

## SHA-256

`fb185e404d51f4f061ab5a6f70f5912112092f972553e1f3bb1c15834e79df71  lara-f2.ipa`
