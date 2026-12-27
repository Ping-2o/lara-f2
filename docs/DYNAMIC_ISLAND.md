# Dynamic Island customization (ported from Eagle)

This fork carries Eagle's Dynamic Island personalization engine
([leonardob8777-bit/Eagle](https://github.com/leonardob8777-bit/Eagle), AGPL-3.0)
over lara-f2's ANE F2 / libkrw / Terminus-style RemoteCall backend.

Two entry points live under **Tweaks → Dynamic Island**:

| Screen | Source in Eagle | What it does |
|---|---|---|
| **Aura Studio** | `views/new/AuraStudioView.swift`, `EagleCore/AuraStudio/*`, `EagleAdapters/AuraStudio/*` | Colored neon Aura around the Dynamic Island or the Dock: **Glow**, **Pulse**, **Rainbow**, custom color + presets, quarter-point position control (±12 pt), Apply / Restore with read-back verification and rollback. |
| **Island Gallery** | `views/new/IslandGalleryView.swift`, `IslandGalleryPresentation.swift`, `IslandLiveMedia.swift`, `EagleCore/IslandGallery/*`, `EagleAdapters/IslandGallery/*` | Curated Island artwork: **Starlight, Inferno, Horizon, Vortex, Bubblegum, Traffic** (bundled photo styles) plus online **Live** themes (e.g. Singularity) downloaded, SHA-256 verified and extracted on device. Likes/HOT ranking, adjustable shadow and quarter-point position. |

Everything is driven by the same native engine Eagle uses, called through
`eagle_set_aura_studio()` / `eagle_set_island_aura()` in `lara/kexploit/pe/rc.m`.

## Requirements

* **Access**: the exploit must be prepared (`mgr.dsready`, offsets loaded). The
  screens show Eagle's compact *Prepare* card when they are opened before that;
  it runs the same lara-f2 steps as the main tab (`mgr.run` → kernelcache offsets →
  `mgr.sbxescape`).
* **Hardware**: the Island surface requires a Dynamic Island iPhone
  (iPhone 14 Pro/Pro Max, 15/15 Plus/15 Pro/Pro Max, 16/16 Plus/16 Pro/Pro Max,
  17/17 Pro/Pro Max/Air). The list lives in `EagleDynamicIslandCompatibility`
  and fails closed for unknown models. **iPhone 16e (`iPhone17,5`) has no
  Dynamic Island**, so on lara-f2's primary target only the **Dock** surface of
  Aura Studio can be used; Island Gallery and the Island surface stay disabled
  with an explanatory message.
* **Device/build profile**: the port reuses lara-f2's signed offsets-profile
  gate. `eagleSupportAssessment()` now reports *supported* when
  `lara_profile_init()` has selected a verified profile for the running
  device/build (or a verified cached signed profile exists), instead of Eagle's
  DarkSword iOS 16–18/26 matrix.
* **Standard Display Zoom** is required for Island Aura (same rule as Eagle).

## What changed to make Eagle code run over lara-f2

### Native (`lara/kexploit/pe/rc.m`, `rc.h`, `EagleGalleryPosition.h`, `views/new/DockGalleryGlow.h`)

* Ported Eagle's `Eagle Island Aura` and `Eagle Aura Studio` sections:
  `eagle_set_island_aura`, `eagle_set_aura_studio`, the palette/rainbow/spatial
  animation builders, gain-map tint, fallback halo renderer, gallery live-frame
  texture installer, `eagle_configure_island_live_gallery`,
  `eagle_set_island_gallery_shadow_intensity`, `eagle_configure_gallery_position`.
* Eagle gated the engine to iOS 17/18 (`iosMajor < 17 || iosMajor > 18 → -5`)
  because those were its verified SpringBoard releases. lara-f2 targets iOS 27,
  so the upper bound is removed: the engine now attempts iOS 17+ hosts and still
  verifies every surface by read-back (and rolls back on mismatch) before
  reporting success.
* No reference to Eagle's DarkSword kernel layer is used; the engine only talks
  to SpringBoard through `RemoteCall`.

### RemoteCall compatibility (`TaskRop/RemoteCall.h/.m`)

* Added read-only `healthy`, `callInFlight`, `lastCallTimedOut`,
  `lastCallDuration`, `creatingExtraThread` properties. In the Terminus-style
  session an active session reports `creatingExtraThread = true` (the session's
  hijacked runnable thread plays the role of Eagle's extra call thread), health
  is the session's `active` flag, and timeouts/aborts inside
  `rc_term_session_call` are tracked into `lastCallTimedOut` / health.
* Ported `remote_msg_with_four_CGFloats` (used to build `UIColor` values via the
  same `CAMetalDrawable` double-register gadget as the existing
  `remote_getCGRect` / `remote_setCGRect` helpers).

### Session coordination (`classes/laramgr.swift`)

* `prepareFreshRemoteCall(process:timeout:completion:)` — destroys the current
  session and builds a fresh one through lara-f2's own `rcdestroy()` /
  `rcinit()` lifecycle, with a generation counter and timeout quarantine.
* `beginExclusiveRemoteCall` / `endExclusiveRemoteCall` — single native
  operation at a time, identity + PID checked against `find_process_pid`.
* `quarantineRemoteCall(reason:)` — safety lock (`rcSafetyLocked` /
  `rcSafetyReason`) after an unverified native mutation, timeout or SpringBoard
  restart. Like Eagle, the lock lasts for the app run: close and reopen lara.

### Swift feature modules

Copied from Eagle (AGPL-3.0) with only minimal edits:

* `views/new/`: `AuraStudioView`, `IslandGalleryView`,
  `IslandGalleryPresentation`, `IslandLiveMedia`, `GalleryPositionControl`,
  `LaraAccessView`, `LaraRemoteMediaPreview`, and the shared UI helpers they use
  (`EagleScreenBackdrop`, `EagleBackdrop`, `EaglePressableStyle`,
  `EagleRainbowLoadingView`, `EagleMarkSpinner`, `EagleLaunchSplash`,
  `EagleTouchPoint`, `EagleSurfaceShadow`, `EagleSymbolMotion`,
  `EagleScrollDepth`, `EagleGalleryMotion`, `EagleArrival`,
  `EagleDynamicNotification`, `EagleNotificationMorph`).
* `EagleCore/AuraStudio/*`, `EagleCore/IslandGallery/*`, `EagleCore/Gallery/*`,
  `EagleCore/Localization/*`, `EagleCore/Likes/*` (gallery likes / HOT badge /
  online counter; feeds Eagle's public gallery service and degrades silently
  offline).
* `EagleAdapters/AuraStudio/*`, `EagleAdapters/IslandGallery/*`,
  `EagleAdapters/Appearance/*`, `EagleAdapters/Diagnostics/*`,
  `EagleAdapters/Gallery/*`, `EagleAdapters/EagleRemoteMedia*.swift`.
* `config/` (`EagleFeaturePolicy`, `EagleAppDiagnostics`, `LaraLanguage`),
  `classes/` (`EagleDynamicIslandCompatibility`, `EagleStoredThemeValues`,
  `EagleSupportSnapshot`), `funcs/isunsupported.swift` (rewritten for lara-f2's
  profile gate).
* Assets: `PhotoAura*` photo-style imagesets and `EagleBrandMark` in
  `lara/other/media.xcassets`.

Adaptations inside the copied code:

* iOS version checks in `EagleAuraStudioRequestAdmission` and
  `IslandGalleryView` now accept iOS 17+ (text updated).
* Aura Studio's hard safety deadline was widened from 60 s to 240 s (soft
  progress message at 20 s) because lara-f2's Terminus-over-F2 transport is
  slower per remote message than Eagle's DarkSword transport. Each individual
  remote call still has its own 10 s transport timeout.
* The **Icons** tab (Home Icon Neon) was removed from the surface picker; only
  **Island** and **Dock** surfaces are offered, so `HomeIconNeonView` is not
  part of this port.
* `EagleIslandGalleryPackage` uses lara-f2's existing `ZipArchive(data:)` /
  `extract(_:)` (`classes/zipmgr.swift`) instead of Eagle's archive helper.
* User-facing text that named *Eagle* now says *lara*; cache paths
  (`EagleGallery/Island`) and the public gallery URLs
  (`leonardob8777-bit/Eagle-Gallery`) are unchanged so both apps share the same
  signed catalogs and packages.
* The app calls `EagleArrival.shared.arrive()` at launch so the shared backdrop
  renders at full strength on first frame.

### Wiring

* `lara/views/tweaks/TweaksView.swift` — new **Dynamic Island** section with
  *Aura Studio* and *Island Gallery*.

## Feature channel

Aura Studio keeps Eagle's `EagleReleaseChannel` policy (stored under
`eagle.release.channel`). The segmented picker in the footer of
**Tweaks → Dynamic Island** selects it:

* **Stable** (default) — Glow, Rainbow (Island only) and Island Gallery.
* **Advanced / Laboratory** — additionally allows Pulse (Island and Dock).

## Safety model and current limits

* Eagle verified the live SpringBoard routes on iOS 17/18. This port allows the
  same routes to attempt iOS 27 hosts, **but they have not been validated on an
  iOS 27 device**. Every mutation is read back in SpringBoard; a mismatch rolls
  the surface back and never marks it active. An unverified result, timeout,
  SpringBoard PID change or unhealthy transport safety-locks the channel for the
  rest of the app run.
* Aura overlays live inside SpringBoard and disappear after a respring or
  reboot; apply again afterwards.
* `SBSuppressDynamicIslandCompletely` (hide Island) and the Dock background
  recipes from Eagle's *Hide Dock + Island* screen were **not** ported; lara-f2
  already exposes the system Island preference in MobileGestalt.
* Eagle's Dock Gallery, Styles, Wallpapers, Cards, Passcode, Icon Studio, Scenes
  and Diagnostics center are outside this port.

## Testing checklist (physical Dynamic Island device with an offsets profile)

1. `Run Exploit` → offsets loaded (or tap **Prepare** inside a Dynamic Island
   screen and let it run exploit → offsets → sandbox escape).
2. **Aura Studio → Island → Glow**: pick a preset color, **Apply**. Expect
   "Applied and verified: Dynamic Island · Glow"; then **Restore** and verify
   the original black Island.
3. **Aura Studio → Island → Rainbow** and (Advanced channel) **Pulse**; expand
   the Island with music/a timer and confirm the compact geometry message.
4. **Aura Studio → Dock → Glow/Rainbow**: verify the Dock halo and Restore.
5. **Island Gallery**: apply a bundled style (Starlight/Inferno/Horizon/Vortex/
   Bubblegum/Traffic), adjust shadow and position, then a Live theme from the
   online catalog; use the heart (favorite) and Remove.
6. Diagnostics: `Documents/lara.log` lines tagged `(eagle.island.native)`,
   `(eagle.island.apply)` and `(eagle.aura` show stage/result codes.
