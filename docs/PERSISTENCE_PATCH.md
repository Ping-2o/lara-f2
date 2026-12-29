# larapizdaios2 build patch (pure v1.1.0 base, iPhone 11 / iOS 27.2.1)

This branch is based on the `v1.1.0` tag. It intentionally does **not** include
changes from v1.1.1–v1.1.3, because those versions crash immediately on
iPhone 11 / A13 with "Run Exploit" (upstream issues #221/#223/#230; v1.1.0 is
the last known working version on iPhone 11).

## 1. Tweak persistence after respring/reboot

- `PreferenceStore.write` calls `lara_flush_cfprefsd()` after a verified plist
  write (same as Liquid Glass). Otherwise cfprefsd writes its stale cache back
  over the edited plist during respring/reboot, so Animation / System / Camera
  / UI speed tweaks look reset.
- `Tweak Loader` runtime effects (scale, columns, labels, Snow, IconBounce,
  Cylinder, Gravity Lite, linked SnowBoard theme) live in SpringBoard memory.
  New `LaraTweakAutoApply` watches `laramgr.shared.$rcready`; after every
  exploit + RemoteCall reconnect (including the automatic startup flow below)
  it detects the new SpringBoard PID and calls `LoaderSession.reapply()` with
  the saved configuration. Saved tweaks come back without touching toggles.
- `LaraTweakHost` calls `UserDefaults.synchronize()` after writing ownership
  records, so a respring right after Apply cannot lose them.
- Fonts are overwritten directly on the system volume with backups kept in
  `Documents/Fonts/Originals`; they stay on disk across reboot.

## 2. Auto Start loading screen

`AutoInitView` is shown on launch (can be disabled in Settings, and can be
re-run with the "Auto Start" button on the main screen). It runs in order:

1. check/fetch the signed profile;
2. Run Exploit;
3. Initialize System (VFS + sandbox escape);
4. Initialize RemoteCall on SpringBoard;
5. close the loading screen and open the Tweaks tab.

The separate "Применение моих твиков" step was removed from the loading
screen; `LaraTweakAutoApply` still restores saved tweak runtime effects in the
background as soon as RemoteCall comes back. On the very first launch the
loading screen waits for the location permission alert to be answered before
starting Run Exploit.

If a step fails it shows the error with "Повторить" / "Вручную" buttons.

## 3. Background keep alive (Gold Nugget style, stop button)

- `LaraLocationKeepAlive` runs `CLLocationManager` continuous low-accuracy
  updates with `allowsBackgroundLocationUpdates = true`,
  `pausesLocationUpdatesAutomatically = false` and the `location` background
  mode (Info.plist also keeps `audio`). Location + silent audio keep the app
  running on the home screen / lock screen.
- While keep alive is active (location running, audio enabled, or location
  permission pending) the app switcher / `scenePhase` `.inactive` / `.background`
  hooks no longer tear down RemoteCall or the carrier. Returning to the app
  simply shows the already-working session — no background/foreground resume
  and no freeze/hang.
- Pressing **Стоп** on the main screen or in Settings stops location updates
  and silent audio and writes `keepAlive = false`, `locationKeepAlive = false`;
  after that normal iOS background suspension is restored. The app does not
  stop on its own — only this button (or force-quit) does.
- If location permission is denied, keep alive falls back to the silent-audio
  path and v1.1.0's safe suspend/resume lifecycle still applies.
- If keep alive is off, v1.1.0's lifecycle safety teardown is unchanged
  (RemoteCall detached while backgrounded and restored on foreground).
- Ported from newer releases without touching the working v1.1.0 exploit:
  dirtyZero iOS 27 compatibility filter (#186) and RemoteCall/VFS/sandbox-escape
  init watchdogs in `laramgr.swift`. h12/MTE/offset changes from v1.1.1–v1.1.3
  and the v2.0.x Terminus rewrite are intentionally not included.

Limitation: lara-f2 is data-only and has no launchd/boot persistence. After a
full reboot you unlock the phone, open `larapizdaios2`; Auto Start runs the
exploit/system/RemoteCall sequence and restores your saved tweaks
automatically. Running code before the app opens (at lock screen/boot) would
require a real jailbreak launchd persistence layer, which is out of scope for
the data-only exploit.

## 4. Branding / build

- Display name and UI title: `larapizdaios2`
- Marketing version: `1.1.0-larapizdaios2`, build `47`

## 5. Shortcuts / «Команды» automation

- URL trigger: `lara://autostart` (also `cyanide://autostart`, `lara://auto`) opens
  the app and immediately starts the automatic sequence (exploit → system →
  RemoteCall → auto-reapply saved tweaks).
- App Intent / Shortcuts action: **Auto Start larapizdaios2** (App Shortcuts
  provider `CyanideHomeShortcuts`), opens the app and triggers the same flow.
- In-app guide with copy button: Settings → App → "Shortcuts / Команды".
- iOS limitation: Shortcuts automations open the app in foreground when the
  trigger fires (e.g. "When iPhone unlocks", "When charger connects", or a
  time of day); iOS does not allow third-party apps to launch themselves fully
  silently in the background at boot.
