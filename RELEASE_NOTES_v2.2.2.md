# lara-f2 v2.2.2

Full release on `main` (not a pre-release). Version 2.2.2, build 58.

## Highlights

- **H12/A13 legacy mode restored** — the merge of the fork tweak/UI work had
  dropped the H12/A13 stability fixes from `libkrw.m`. Restored:
  - `krw_legacy_h12_mode()` for subtype 3 / 39-bit classic targets (iPhone 11,
    iPad 9, A13): legacy=1 clone dialect first, 4 attempts, 72-load budget,
    linear allproc walk (no ksfae/anchor shortcut), legacy 0x18-stride PTOV,
    old socket setup read sequence.
  - H12 resume retry loop with fresh `_ANEClient` and backoff.
- **Clone transport stability**
  - `_ANEClient` rotation with a fresh `alloc/init` client (reverts on no
    improvement) to reset aned's per-connection model-load budget.
  - 3-failure ANE model-load cooldown (`ANE_MODEL_LOAD_FAIL -17`, 2s) instead
    of latching the backend dead.
  - Reuse four fixed clone package slots per tag and disable
    `kANEFRetainModelsWithoutSourceURLKey`, preventing multi-MB clone
    directories accumulating in aned's DataVault.
- **PTOV cache by slide** — boot-static PTOV entries are reused on carrier
  resume instead of re-reading every entry (saves ANE clone loads on H13/A14).
- **Selector-0 read offset autodetect** — beta ANE kexts with a shrunken
  0x78 selector-0 output struct no longer return Mach-O header magic for every
  kread; the read result offset is detected from allproc/kernproc reads and
  cached, with allproc validation of cached slides.

## Verification

- Release `iphoneos` build (unsigned, `lara.xcodeproj`/scheme `lara`):
  **BUILD SUCCEEDED**, version 2.2.2 (58).
- Built binary markers: fork-branding mentions = 0, literal `\n` = 0,
  `darksword` = 0, Tweak Loader = 0, SpringBoard Customizer = 0; 18 sealed
  Terminus template families; licenses/credits/notices intact.
- IPA: `lara-f2.ipa` (17 MB), zip integrity OK.
- No on-device test was run for this release.

## SHA-256

`604278f08321a02c99a502354e5b16ec737d5c9c68cf16eb368579206218bf1e  lara-f2.ipa`
