# lara-f2 v2.1.0

Full release on `main` (not a pre-release). Version 2.1.0, build 53.

This is the first full release that merges the Terminus-only branch and the
Cyanide-terminus beta-12/beta-13 42-bit/MTE port into `main`.

## What changed

### Terminus-only merged into main
- Merged `terminus-only` (`f17cb1a`: v2.0.1–v2.0.4-terminus + PR #294
  Glass Control) into `main` (`389e7ee`, v1.1.3). All 39-bit classic F2/23-op
  templates, profile-driven socket carrier, H12/H13 clone transport and
  lifecycle/UI/glass/tweaks are now on `main`.
- 39-bit classic and non-MTE behavior preserved (profile `va_layout.preserve_tag`
  off keeps canonical pointers).

### PRs merged into main
- PR #310 — `feat: port jinsb 2.1.1 runtime to Tweaks tab`
- PR #281 — `fix(3app): remove free-profile marker through containermanagerd`
  (base retargeted from `terminus-only` to `main` before merge)
- PR #305 — `Fix zh-Hans and zh-Hant Localizable.strings parsing`

### Cyanide-terminus beta-12/beta-13 42-bit/MTE KRW + RemoteCall port
Source: `kolbicz/Cyanide-terminus` `beta-13-changes` (`8ad6a5a`) and
`beta-12` (`8106509`), adapted to lara-f2's signed `terminus_port` profile
(no machine/build tables, no kernelcache download/fetch, missing fields fail
closed):
- `83bec90` — MTE-tagged physical aperture VAs + skip empty PTOV slots
  (32-bit PTOV page/live counts; malformed slots non-match).
- `25efc42` + `710d458` — settle, unconditionally repair and verify the bulk
  primary pointer after freeze; restore global bulk cache pointers on
  pre-prime and teardown failure (`restorePending`).
- `23fb7d4` — recognize unkeyed ANE `0x10004` post-store rejects without
  re-storing.
- `e9b243d` + `e9bed98` — bound shared-cache slide scan to the MTE task
  allocation (`task+0x6d8`); never adopt unprobeable static slide hints on MTE.
- `7c9842c` — batch live-resolver reads (thread/thread_ro snapshot, block
  slide window).
- `51da4c5` — detect PAC on arm64e.x1 (subtype 12) and mask
  `CPU_SUBTYPE_MASK`.
- RemoteCall uses profile-driven `TRRCDecodeSMRPointer`/pointer helpers and
  signed `terminus_port` IPC/exception offsets; MTE tag preservation is gated
  by signed `va_layout.preserve_tag` + `tag_mask`.
- Provenance/license notices preserved: `PROVENANCE_Cyanide_beta13.md`,
  `NOTICE_Terminus.txt`, AGPL-3.0 + Terminus GPL-3.0 licenses and credits.
- Removed dead kernelcache cache-path helpers and stale UI/localization text
  that referred to fetching kernelcache offsets.

## Verification

- Release `iphoneos` build (unsigned, `lara.xcodeproj`/scheme `lara`):
  **BUILD SUCCEEDED**, version 2.1.0 (53).
- Built binary markers: `removed-tweak-name` = 0, literal `\n` = 0, no kernelcache
  download/fetch/fetchkcache strings, 18 sealed Terminus template families,
  credits/licenses/notices intact.
- `git diff --check` clean.

## Caveats

- 42-bit/MTE hardware (A19/A20/iPhone18,x/19,x) was not available locally:
  the ported 42-bit/MTE KRW + RemoteCall paths are compile/static verified
  only. 24A435 (iPhone17,5, 39-bit non-MTE) was not re-tested for this
  release; existing 39-bit classic path is preserved in code.
- The repository project is `lara.xcodeproj` (scheme `lara`), not
  `DirtySlide.xcodeproj`.

## SHA-256

`c4b9f770546eb513f3506702594137cd9f9c7af026b0f9d0c65d701ff3877c95  lara-f2.ipa`
