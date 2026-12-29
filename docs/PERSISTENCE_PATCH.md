# larapizdaios build patch (pure v1.1.0 base, iPhone 11 / iOS 27.2.1)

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
5. wait for saved tweaks to be auto-reapplied;
6. close the loading screen and open the Tweaks tab.

If a step fails it shows the error with "Повторить" / "Вручную" buttons.

## 3. Background keep alive

- Silent-audio keep alive is enabled by default (Settings → Keep Alive) with
  `UIBackgroundModes: audio` in Info.plist, so the app stays alive while
  minimized/locked instead of being suspended, and the audio session is
  restarted when returning to foreground.
- Lifecycle safety teardown from v1.1.0 is kept unchanged: RemoteCall is
  detached safely while backgrounded and restored automatically on foreground
  (prevents the SpringBoard panic on app-switcher kill, #94). SpringBoard-side
  tweaks stay applied.

Limitation: lara-f2 is data-only and has no launchd/boot persistence. After a
full reboot you unlock the phone, open `larapizdaios`; Auto Start runs the
exploit/system/RemoteCall sequence and restores your saved tweaks
automatically. Running code before the app opens (at lock screen/boot) would
require a real jailbreak launchd persistence layer, which is out of scope for
the data-only exploit.

## 4. Branding / build

- Display name and UI title: `larapizdaios`
- Marketing version: `1.1.0-larapizdaios`, build `46`

## 5. Shortcuts / «Команды» automation

- URL trigger: `lara://autostart` (also `cyanide://autostart`, `lara://auto`) opens
  the app and immediately starts the automatic sequence (exploit → system →
  RemoteCall → auto-reapply saved tweaks).
- App Intent / Shortcuts action: **Auto Start larapizdaios** (App Shortcuts
  provider `CyanideHomeShortcuts`), opens the app and triggers the same flow.
- In-app guide with copy button: Settings → App → "Shortcuts / Команды".
- iOS limitation: Shortcuts automations open the app in foreground when the
  trigger fires (e.g. "When iPhone unlocks", "When charger connects", or a
  time of day); iOS does not allow third-party apps to launch themselves fully
  silently in the background at boot.
