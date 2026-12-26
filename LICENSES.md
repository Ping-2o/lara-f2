# License notices

The top-level [LICENSE](LICENSE) contains the GNU Affero General Public License
version 3 (AGPLv3) used for the project's AGPLv3 portions. Some code adapts
[Terminus](https://github.com/Revealer-team/Terminus), which is licensed under
the GNU General Public License version 3 (GPLv3). Copyright in the original
Terminus code remains with the Terminus contributors.

The Terminus-derived portions include:

| lara-f2 source | Terminus source and adaptation |
| --- | --- |
| `lara/kexploit/libkrw.m` | The socket message layout and stable socket carrier adapt Terminus [`sources/krw/krw.m`](https://github.com/Revealer-team/Terminus/blob/main/sources/krw/krw.m). The memory squeeze adapts [`sources/kaslr/kaslr_slide.c`](https://github.com/Revealer-team/Terminus/blob/main/sources/kaslr/kaslr_slide.c). These parts were adapted for the F2 backend on 2026-12-26. |
| `lara/kexploit/TaskRop/RemoteCall.m` | Parts of the exception-reply session adapt Terminus [`demo/app/remotecall.m`](https://github.com/Revealer-team/Terminus/blob/main/demo/app/remotecall.m). These parts were adapted for lara on 2026-12-26. |

The Terminus-derived portions remain under GPLv3. GPLv3 section 13 and AGPLv3
section 13 permit combining them with AGPLv3 code. The combination does not
change the license of either part. The complete GPLv3 text is in
[`lara/GPL3_Terminus.txt`](lara/GPL3_Terminus.txt). The AGPLv3 text is also in
[`lara/AGPL3_lara.txt`](lara/AGPL3_lara.txt). The built app includes both texts
and [`lara/NOTICE_Terminus.txt`](lara/NOTICE_Terminus.txt) in its Licenses screen.

Other third-party components keep their own notices in [`lara/licenses/`](lara/licenses/).
The nightly release notes identify the exact source commit. Other app releases
must identify their source commit so recipients can get the matching source
and build files.
