# lara-f2 v2.2.3

Full release on `main` (not a pre-release). Version 2.2.3, build 59.

## Highlights

- **Foreground resume race on 42-bit/MTE fixed** — after background suspension
  the Terminus runtime is stopped, but `ds_clear_carrier_suspension()` cleared
  the suspension flag before `ds_resume_carrier()` finished reinitializing the
  runtime. Operations started during that window fell through `kread64` to the
  legacy F2 ANE path and failed (e.g. `(sbx) proc_ro invalid`,
  `(vfs) rootvnode global read failed`, `sandbox escape failed`).
  - `gSockSuspended` is now cleared only after the Terminus socket carrier is
    actually active again.
  - `kread64`/`kwrite64`/exact-write paths fail closed while suspended/resuming
    and never fall back to legacy F2 on 42-bit/MTE when `gTerminusReady == 0`.
  - `krw_is_operational()` now requires the Terminus runtime on 42-bit/MTE.
  - Initialize System / Font Overwrite / Initialize VFS / Escape Sandbox are
    disabled while `sceneTransitioning`, and `vfsinit`/`sbxescape` guard
    against starting during a resume.
- **MTE ANE pipe-count mitigation port resolution fixed** — `ipc_entry.ie_object`
  is offset 0 on iOS 27, but `krw_mte_resolve_port_kobject()` treated 0 as
  missing and always returned 0. Removed that false check; the mitigation now
  resolves the `ANEDriver` IOUserClient kobject and can patch `pipe_count`
  (still best-effort if not found).

## Verification

- Release `iphoneos` build (unsigned, `lara.xcodeproj`/scheme `lara`):
  **BUILD SUCCEEDED**, version 2.2.3 (59).
- Built binary markers: fork-branding mentions = 0, literal `\n` = 0,
  `darksword` = 0, Tweak Loader = 0, SpringBoard Customizer = 0; 18 sealed
  Terminus template families; licenses/credits/notices intact.
- IPA: `lara-f2.ipa` (17 MB), zip integrity OK.
- No on-device test was run for this release.

## SHA-256

`6b7a86c73150841e139ec88014c31de3c629e462bb330367e7f3be517596670d  lara-f2.ipa`
