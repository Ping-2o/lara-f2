# lara-f2 v2.1.1

Full release on `main` (not a pre-release). Version 2.1.1, build 54.

## What changed

### jinsb credit
- Added **jinsb (34306)** to app Credits (`CreditsView.swift`) with a link to
  https://github.com/34306, credited for the **jinsb 2.1.1 runtime ported to
  the Tweaks tab (PR #310)**.
- Added `lara/jinsb/NOTICE_jinsb.txt`, credited 34306 in `lara/jinsb/README.md`
  and the README Credits & licenses section, and updated the in-app license
  notice text. All existing credits/licenses (Cyanide, Fluidity,
  Cylinder-Reborn/Cylinder, Terminus, Lua, Ping-2o, etc.) are preserved.

### RemoteCall fix on non-MTE 39-bit devices (iPhone 16e / 24A435)
- Root cause: the v2.1.0 Cyanide beta-13 port treated two valid zero-valued
  signed-profile offsets as "missing": `remote_call.ipc_entry_object = 0`
  (`ipc_entry.ie_object` is the first field on XNU) and
  `remote_call.thread_ro_owner = 0` (`thread_ro.owner` is offset 0). On
  iPhone17,5/24A435 this made `rc_task_get_ipc_port_object` return 0 during
  RemoteCall init (dummy/self thread port resolution failed), and would also
  fail-closed the live layout resolver.
- Fixed both profile checks to accept zero where zero is a valid field offset
  while still requiring non-zero container/stride offsets. No hardcoded
  offsets were added; the fix is profile-driven and keeps the 42-bit/MTE path
  intact (`entryObjectOff == 0` is now accepted for all profiles, MTE pointer/
  SMR tag preservation remains gated by signed `va_layout.preserve_tag` +
  `tag_mask`).

## On-device verification (iPhone17,5, iOS 27.0 RC 24A435, 39-bit non-MTE)

Signed development build with the fix, launched via `devicectl`:
- `-rctest -rctarget SpringBoard`:
  - `[rctest] RemoteCall init OK lastInitError=none`
  - `[rctest] remote getpid ret=0x25 (37) target_pid=37 match=1`
  - remote `mmap` + `remote_write64`/`remoteRead64` round-trip match=1
  - synthetic worker parked, original SpringBoard thread restored
  - `[rctest] result=0`; `SOCKET_CARRIER DEINIT PASS reads=13686 writes=70
    queue_restored=1`; exit 0; no panic/hang.
- `-lifetest -lifetestnsbar`:
  - sealed template catalog verified; `SOCKET_CARRIER ACTIVE`; Terminus
    runtime retained; full `[selftest] ... PASS` / `[selftest] done`;
    `libkrw selftest rc=0`.
  - `[lifetest] rcinit=1`, `[lifetest] remote getpid=37` (SpringBoard pid 37).
  - `nsbar apply=1 update=1 stop=1`; `SOCKET_CARRIER DEINIT PASS reads=38926
    writes=1037 queue_restored=1`; exit 0; no panic/hang.

## Verification

- Release `iphoneos` build (unsigned, `lara.xcodeproj`/scheme `lara`):
  **BUILD SUCCEEDED**, version 2.1.1 (54).
- Built binary markers: removed legacy tweak marker = 0, literal `\n` = 0, no
  kernelcache download/fetch/fetchkcache strings, 18 sealed Terminus template
  families, credits/licenses/notices intact including jinsb.
- `git diff --check` clean.

## Caveats

- 42-bit/MTE hardware (A19/A20/iPhone18,x/19,x) is still unavailable locally;
  the 42-bit/MTE KRW + RemoteCall path remains compile/static verified only.
  The device test above covers the owner's 39-bit non-MTE iPhone 16e 24A435.

## SHA-256

`f17924978090ddc7fd6103ad1bcb25c3b1e6e5d30f17ba1e85ece6661f68a061  lara-f2.ipa`
