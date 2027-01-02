# lara-f2 v2.2.1

Full release on `main` (not a pre-release). Version 2.2.1, build 57.

## Highlights

- **42-bit / MTE path fixes (Cyanide-terminus beta-12/13 parity)**
  - Fixed `KRWIsApertureAddress` in `terminus_core_util.m`: the previous
    `low56 >> 40 == 0xfffffd` check could never match (16-bit value vs 24-bit
    constant), so `KRWIsCanonicalKernelAddress` rejected every physical-aperture
    address (`0xfffffd...` / `0xfXfffd...`). Terminus socket setup therefore
    failed on MTE page-table walks. It now uses the upstream beta-13 formula
    `((address | 0x0f00000000000000) >> 40) == 0xfffffd`.
  - lara's pointer helpers (`normalize`/`preserve`/`is_kptr`/`is_kernel_va`)
    now recognize 42-bit physical-aperture addresses and keep them raw instead
    of mangling them through the 42-bit canonicalizer.
  - **Hardware-gated MTE tag preservation** — the signed `va_layout.preserve_tag`
    field is set on every 42-bit profile (including non-MTE M1/M2 iPads), so it
    is no longer used as the MTE predicate. Tag preservation now requires
    `hw.optional.arm.FEAT_MTE2`/`FEAT_MTE` hardware plus a signed tag mask,
    matching Cyanide's separate `kernel_va_bits` vs `kernelUsesMTE` flags.
    `lara_profile_is_wide_va()` now means 42-bit VA width only.
  - **Single socket carrier on the 42-bit path** — `tr_init()` already
    activates the Terminus socket carrier. lara now detects `tr_socket_active()`
    and skips its duplicate `krw_socket_setup()`, avoiding the old failure where
    the second setup failed on MTE and tore down the working Terminus carrier.
  - **Lifecycle for the Terminus socket** — background suspend stops the
    Terminus runtime (`tr_fini`, restoring its kernel socket queue); foreground
    resume reinitializes it over the cached slide/context.
  - The lara-only `pipe_count` ANE mitigation is now best-effort on MTE instead
    of blocking a working Terminus socket carrier (Cyanide has no such gate).
  - 42-bit non-MTE iPads now enter the Terminus 42-bit path instead of the
    39-bit classic branch.

## Verification

- Release `iphoneos` build (unsigned, `lara.xcodeproj`/scheme `lara`):
  **BUILD SUCCEEDED**, version 2.2.1 (57).
- Built binary markers: fork-branding mentions = 0, literal `\n` = 0,
  `darksword` = 0, Tweak Loader = 0, SpringBoard Customizer = 0; 18 sealed
  Terminus template families; licenses/credits/notices intact.
- IPA: `lara-f2.ipa` (17 MB), zip integrity OK.
- Per request, no on-device test was run for this release (owner's device is
  non-MTE); the 42-bit/MTE changes are compile/static verified only.

## SHA-256

`eafeb6bee28ff676a5c7a6933aa7e182d583ab4c11873a6c220e61360a07ea6a  lara-f2.ipa`
