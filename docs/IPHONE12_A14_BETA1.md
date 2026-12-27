# iPhone 12 (iPhone13,2) / iOS 27.0 beta 1 (24A5355q) — A14 notes

This document records what is specific to the A14 / subtype 4 path on the 27.0
beta 1 build (`24A5355q`) and the two code changes that do not depend on new
profile data.

## Profile state (`iPhone13,2` / `24A5355q`)

The signed profile served for this device/build is complete (`lara 68/68`,
`ane_hwx_cpu_subtype = 4`, native `h13` carrier templates) but has these
differences from the 27.0.1 (`24A446`) profile that matters at runtime:

* `carrier_offsets.ptov_enabled`, `ptov_count_pointer`, `ptov_table_pointer`
  are **absent**. `krw_socket_setup()` therefore fails early
  (`SOCKET_CARRIER setup failed: ptov init`) and every `kread64`/`kwrite64`
  falls back to the ANE model path. Correctness is unaffected; every kernel
  access costs one model load/unload, so init and RemoteCall are much slower
  than on 27.0.1. Fixing this needs a regenerated + re-signed profile in
  `ios-offsets-db`; the app cannot derive these globals.
* `slide_pin` lists three candidates (`ane_sel0_lr0`, `lr1`, `lr3`) with
  `min_distinct = 3` and `require_all = true`.
* `ane_template.read.resource_offset = 0xe0`, `read_sink_low_plane = 235`,
  `read.delta28 = 0xffffe1d0`, `store.offset = 0x1f10` — consistent with the
  beta 1 kext 10.13.20 read path (same family of changes as the A16/subtype 6
  fix in v1.0.23).

## Change 1 — calibration-verified partial slide pin (`libkrw.m`)

The beta 1 stack leak typically exposes only one candidate LR slot per page.
With `require_all = true` the pin vote can never satisfy `ok_accept`, so init
either waited the full 35 s pin budget or fell through the strict timeout
fallback (`min_hits * 8`, `16x` second-place ratio), which rejected the real
slide on the beta 1 builds reported in #56/#60.

`krw_pin_slide()` now also accepts a **dominant partial candidate**:

* it must satisfy `slide_min_hits` and `slide_min_ratio` against the runner-up
  (profile values, not build constants);
* before accepting, the candidate is verified against the kernel Mach-O header:
  calibrate `C` from `static_kernel_base + slide`, then read
  `(static_kernel_base - 0x8000) + slide` and require `KRW_HEADER_MAGIC`;
* a rejected candidate has its vote bucket cleared and is added to a small
  refuted list (8 entries) so the scan moves on instead of re-testing it;
* the calibration read is read-only, so a wrong candidate cannot panic.

Expected log on success:

```
[libkrw] slide pinned (partial mask calibrated) 0x... C=0x... loops=... hits=... mask=0x2 second=...
[libkrw] cal out80=... C=...
[libkrw] SLIDE_CACHE STORED slide=0x... C=0x...
```

Expected log when a candidate is wrong:

```
[libkrw] slide candidate 0x... rejected by calibration (mask=0x... hits=...); continuing
```

## Change 2 — RemoteCall target-thread selection on A14 (`RemoteCall.m`)

Issue #51 shows the A14 target task exposing `thread->machine.kstackptr` as
unreadable/zero for nearly every SpringBoard thread and the hardcoded
`thread + 0x1f0` state slot returning `0x8` for all of them. The Terminus
selection rejected all threads and `RemoteCall` init ended with
`no usable target thread`.

`initRemoteCallTerminusForProcess:` now:

* keeps the preferred order (active-on-CPU + valid kstack → runnable + valid
  kstack → any valid kstack → suspended-looking thread → **any thread of the
  target task with a valid TRO** as a last resort);
* logs `kstack=0x...(kok=0/1)` so failures are visible;
* re-checks `tro->tro_task == target task` after choosing and aborts before
  any TRO write if the chain does not verify.

## What still needs device verification

1. `Run Exploit` on iPhone13,2 / 24A5355q: expect the calibrated partial pin
   line above instead of a 35 s `slide pin timeout`.
2. `Initialize System`: `(vfs)` + `(sbx)` lines should both report success. If
   VFS reports `ncache verification failed`, attach `lara.log` (rootvnode /
   namecache offsets in the beta 1 profile).
3. RemoteCall: expect `chosen thread=... fallbackN=...` and `rcinit=1`. If a
   panic still occurs after `Initialize RemoteCall`, capture the panic string
   (PC / FAR) — it will point at the thread picked by the last-resort bucket.
4. Socket carrier absence on this build is expected until the profile carries
   the `ptov_*` globals; do not treat the `SOCKET_CARRIER setup failed: ptov
   init` log line as a fatal error.
