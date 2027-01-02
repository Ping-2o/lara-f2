# lara-f2 v2.2.0

Full release on `main` (not a pre-release). Version 2.2.0, build 56.

## Highlights

- **Original lara UI restored** — the fork redesign (aurora background, glass cards,
  one-tap MainHomeView, Settings tab, dark-purple theme) was removed; the app
  uses the original lara shell (ContentView "lara", Tweaks/Files/Logs tabs, original
  Settings, Logs and File Manager). New tweak screens render as standard system lists.
- **JIT Enabler fixed** — launch target app → attach through the SpringBoard RemoteCall
  session → verify `CS_DEBUGGED` via `csops`, with `PT_DETACH` retry, `SIGCONT`, stale
  session detection/reconnect, background hold and keep-alive.
- **jinsb runtime updated to 2.7.0 / main (`7738c90`)** — includes upstream AppEngine
  per-app injection (`AppInject.m`, `AppEngine/AE1..AE10`, up to 10 apps at once,
  upstream app type/arm64e checks, slot recycling). App-targeted jinsb tweaks now run
  in their target app through upstream's tested kernel-assisted path; our custom
  resident.js app-tweak runner was removed. lara keeps itself alive with the audio
  keep-alive while an app engine is active. Upstream `AppsUI.m` is replaced by the
  Swift Jinsb UI; `KeepRunning.m` persistence is not bundled.
- **Tweak improvements ported from Eld3rly's lara-f2 fork** (tweak/UI layer only —
  kernel R/W, RemoteCall, offsets and Terminus core stay ours):
  - Saved Tweaks profile (two-phase restore, Panic Guard, backups, JSON export/import)
  - Effects & Customization (Home Screen Snow, Anime Clock, Gravity, Dynamic Island
    Glow, status bar colors/time format, Icon Shapes)
  - Cylinder Live (CLLiveBake/CLLiveBridge, runner/reapply views)
  - Pullover Lite, Marketplace Enabler, Task Manager, Diagnostic Reports, ANE Cache
  - Hide Home Bar backup/restore, SystemColor light/dark themes, App Decrypt streaming/
    ZIP64 and Mach port fixes, SnowBoard/themer iOS 27 fixes
  - RepoTweaks/QuickLoader JS improvements, Save/restart for repo tweaks
  - Device Report, Russian localization, extra icons/animations
- **Removed**: Tweak Loader (files, targets, plugin bundles, docs) and SpringBoard
  Customizer (including Cyanide SBCustomizer extras).
- **Duplicate tweaks removed** (one implementation kept): Passcode Style Extras,
  MobileGestalt Extras, OTA Updates Extras, Font Patcher, Glass Control, Enhanced JIT,
  Enhanced Keep Alive, duplicate Task Manager, and duplicate effect sections in
  RemoteView (effects live in Effects & Customization; Marketplace Enabler has its own
  entry). Jinsb explanatory texts/footers were trimmed.
- **Branding/credits cleanup** — all fork-branding mentions removed from UI, strings,
  docs and binary. Credits restored to the previous lara-f2 list with **Eld3rly** added
  as fork developer; no community-contributors section. All prior credits/licenses
  preserved (Ping-2o, Cyanide, Fluidity, Cylinder-Reborn, Terminus, Lua, jinsb/34306).
- **Core preserved** — signed-profile-only kernel R/W, Terminus runtime and 18 sealed
  template families, 39-bit classic + 42-bit/MTE RemoteCall path, 3 App Bypass/PR #281,
  jinsb 2.7.0 SpringBoard bridge. Only diagnostic helpers and tweak-level post-exploit
  tools were added from the fork.

## On-device verification (iPhone17,5, iOS 27.0 RC 24A435, 39-bit non-MTE)

- `-rctest -rctarget SpringBoard`: RemoteCall init OK, remote `getpid` match=1,
  remote `mmap`/write/read match=1, `[rctest] result=0`, SOCKET_CARRIER DEINIT PASS,
  exit 0, no panic/hang.
- `-jinsbtest` on the final 2.7.0 runtime: `bootstrap=1 ready=1 err=none eval=2
  hook="function" resident=1 residentEval=2 device=1 build=1`, SOCKET_CARRIER DEINIT
  PASS, exit 0.
- Signed development build installed on the device via `devicectl`
  (`com.roooot.lara.3X5K7V8H2L`).
- App-tweak injection uses upstream AppEngine; end-to-end target-app testing requires
  the target app (Facebook/TikTok/X/YouTube/WhatsApp) installed on the device.

## Verification

- Release `iphoneos` build (unsigned, `lara.xcodeproj`/scheme `lara`):
  **BUILD SUCCEEDED**, version 2.2.0 (56).
- Built binary markers: fork-branding mentions = 0, literal `\n` = 0, `darksword` = 0,
  Tweak Loader = 0, SpringBoard Customizer = 0; 18 sealed Terminus template families;
  licenses/credits/notices intact including jinsb 34306.
- IPA: `lara-f2.ipa` (17 MB), zip integrity OK.

## SHA-256

`cb1960761ce37959a801c1c82d6593492d5424e5bdcc1fe2007820a0e8c33e56  lara-f2.ipa`
