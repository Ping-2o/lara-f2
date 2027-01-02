# lara-f2 v2.2.4

Full release on `main` (not a pre-release). Version 2.2.4, build 60.

## Highlights

- **Fix stale `gSockSuspended` blocking calibration after background-before-init**
  — if the app went inactive/background before `Run Exploit`, `ds_suspend_carrier()`
  set `gSockSuspended=1` even though no carrier existed. After v2.2.3's fail-closed
  read guard, `kread64` during calibration returned early (`vf=0x0`), so every
  attempt ended in `CALIBRATION_FAIL -10` even when the slide pin was correct.
  - `krw_suspend_carrier()` skips setting suspension when no carrier/runtime is
    initialized.
  - `krw_clear_carrier_suspension()` clears a stale flag when nothing is active.
  - `krw_init()` clears any stale suspension at the start of a foreground run.
  - The `kread64`/`kwrite64`/exact-write suspension guard only applies once
    `gInited` is set, so initial calibration still uses the legacy F2 path.

## Verification

- Release `iphoneos` build (unsigned, `lara.xcodeproj`/scheme `lara`):
  **BUILD SUCCEEDED**, version 2.2.4 (60).
- Built binary markers: fork-branding mentions = 0, literal `\n` = 0,
  `darksword` = 0, Tweak Loader = 0, SpringBoard Customizer = 0; 18 sealed
  Terminus template families; licenses/credits/notices intact.
- IPA: `lara-f2.ipa` (17 MB), zip integrity OK.
- No on-device test was run for this release.

## SHA-256

`9d806afe95c7b4bd9e3cadbe604d580ba11b76300c0eae50635f617154499a93  lara-f2.ipa`
