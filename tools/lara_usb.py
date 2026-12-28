#!/usr/bin/env python3
"""Host-side client for lara-f2's USBDebugServer (two-step confirmation enforced).

First forward the device's localhost port over USB:
    iproxy 4712 4712

Then get the token from lara-f2 -> Settings -> USB / Remote Debug:
    export LARA_USB_TOKEN=<token>
    export LARA_USB_ACK=DANGER        # only when you intend to actually mutate

Safe by default:
    python3 tools/lara_usb.py status
    python3 tools/lara_usb.py danger
    python3 tools/lara_usb.py plist <path>

Mutations are PREVIEW-ONLY unless BOTH --confirm AND --ack DANGER are given:
    python3 tools/lara_usb.py plist-set <path> <key> bool true       # preview (no changes)
    python3 tools/lara_usb.py --confirm --ack DANGER plist-set ...   # executes two-step

Stdlib only; works on Linux, macOS, and Windows.
"""

import argparse
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request


class PreviewOnly(Exception):
    pass


class Client:
    def __init__(self, host="127.0.0.1", port=4712, token=None, timeout=60):
        self.base = f"http://{host}:{port}"
        self.token = token or os.environ.get("LARA_USB_TOKEN", "")
        self.timeout = timeout

    def request(self, method, path, *, params=None, data=None, content_type=None,
                confirm_token=None):
        url = self.base + path
        p = dict(params or {})
        if confirm_token:
            p["confirm"] = "1"
        if p:
            # quote_via=quote encodes space as %20 (server does not decode '+' as space)
            url += "?" + urllib.parse.urlencode(p, quote_via=urllib.parse.quote)
        headers = {"X-Lara-Token": self.token}
        if content_type:
            headers["Content-Type"] = content_type
        if confirm_token:
            headers["X-Lara-Confirm-Token"] = confirm_token
        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=self.timeout) as resp:
                return resp.status, resp.read(), dict(resp.headers)
        except urllib.error.HTTPError as e:
            return e.code, e.read(), dict(e.headers)
        except urllib.error.URLError as e:
            raise RuntimeError(
                f"cannot reach {url}: {e.reason}\n"
                "  Start the server in lara-f2 (Settings -> USB / Remote Debug) and run "
                "`iproxy 4712 4712` in another terminal."
            ) from e

    def call(self, method, path, **kwargs):
        status, body, headers = self.request(method, path, **kwargs)
        warn(headers)
        if status >= 400:
            raise RuntimeError(f"HTTP {status}: {body.decode('utf-8', 'replace').strip()}")
        return body

    def mutate(self, method, path, *, params=None, data=None, content_type=None,
               confirm=False, ack=None):
        """Phase 1 always previews; phase 2 only with --confirm AND --ack DANGER."""
        status, body, headers = self.request(method, path, params=params,
                                             data=data, content_type=content_type)
        warn(headers)
        if status == 403:
            raise RuntimeError(f"HTTP 403 (blocked): {body.decode('utf-8', 'replace').strip()}")
        if status != 409:
            raise RuntimeError(f"unexpected preview status {status}: {body.decode('utf-8', 'replace').strip()}")
        try:
            preview = json.loads(body)
        except Exception as exc:
            raise RuntimeError(f"invalid preview response: {body.decode('utf-8', 'replace')}") from exc

        print("\n" + "=" * 72, file=sys.stderr)
        print(f"  DANGER / {preview.get('danger', 'UNKNOWN')} — PREVIEW ONLY, NO CHANGES MADE",
              file=sys.stderr)
        print("=" * 72, file=sys.stderr)
        print(f"  Request : {method} {path} {params or ''}", file=sys.stderr)
        print(f"  Digest  : {preview.get('digest')}", file=sys.stderr)
        print(f"  Expires : {preview.get('expiresInSeconds')}s", file=sys.stderr)
        print(f"  Warning : {preview.get('warning')}", file=sys.stderr)
        print("=" * 72 + "\n", file=sys.stderr)

        if not confirm:
            print("PREVIEW ONLY — nothing was written. Inspect the target, then re-run with "
                  "--confirm --ack DANGER to execute.", file=sys.stderr)
            raise PreviewOnly()

        if ack != "DANGER":
            raise RuntimeError("refusing to execute: --confirm requires --ack DANGER "
                               "(or LARA_USB_ACK=DANGER)")

        if sys.stdin.isatty():
            typed = input("Type DANGER to execute this exact operation: ").strip()
            if typed != "DANGER":
                print("aborted — nothing was written.", file=sys.stderr)
                raise PreviewOnly()

        status2, body2, headers2 = self.request(
            method, path, params=params, data=data, content_type=content_type,
            confirm_token=preview["confirmToken"])
        warn(headers2)
        if status2 >= 400:
            raise RuntimeError(f"CONFIRMATION FAILED HTTP {status2}: "
                               f"{body2.decode('utf-8', 'replace').strip()}")
        return body2


def warn(headers):
    msg = headers.get("X-Lara-Danger") or headers.get("x-lara-danger")
    if msg:
        print(f"[DANGER] {msg}", file=sys.stderr)


def print_json(raw):
    try:
        print(json.dumps(json.loads(raw), indent=2))
    except Exception:
        sys.stdout.buffer.write(raw)
        if not raw.endswith(b"\n"):
            sys.stdout.buffer.write(b"\n")


def add_confirm_flags(p, *, subparser=False):
    d = argparse.SUPPRESS if subparser else False
    a = argparse.SUPPRESS if subparser else os.environ.get("LARA_USB_ACK")
    p.add_argument("--confirm", action="store_true", default=d,
                   help="actually execute after preview (requires --ack DANGER)")
    p.add_argument("--ack", default=a,
                   help="must be exactly DANGER to authorize --confirm")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=4712)
    ap.add_argument("--token", default=None, help="auth token (or LARA_USB_TOKEN env var)")
    # Global confirm flags so they can precede or follow the subcommand.
    add_confirm_flags(ap)
    sub = ap.add_subparsers(dest="cmd", required=True)

    sub.add_parser("status", help="device/server state")
    sub.add_parser("danger", help="show all danger warnings and required flow")
    p = sub.add_parser("logs", help="tail app logs")
    p.add_argument("lines", nargs="?", type=int, default=200)

    p = sub.add_parser("cat", help="read a file")
    p.add_argument("path")
    p.add_argument("--out", help="write bytes to this local file instead of stdout")

    p = sub.add_parser("listdir", aliases=["ls"],
                       help="list a directory via kernel namecache (no open; read-only)")
    p.add_argument("path")
    p.add_argument("--limit", type=int, default=1000)
    p.add_argument("--json", action="store_true", help="print raw JSON")

    p = sub.add_parser("stat", help="stat + kernel APFS uid/gid/mode (no open; read-only)")
    p.add_argument("path")

    p = sub.add_parser("put", help="write a file (PREVIEW by default; dangerous)")
    p.add_argument("path")
    p.add_argument("file", nargs="?", help="local file to upload")
    p.add_argument("--data", help="literal string to write")
    p.add_argument("--stdin", action="store_true", help="read bytes from stdin")
    add_confirm_flags(p, subparser=True)

    p = sub.add_parser("plist", help="read a plist as JSON")
    p.add_argument("path")

    p = sub.add_parser("plist-set", help="set a dot-separated key (PREVIEW by default; dangerous)")
    p.add_argument("path")
    p.add_argument("key")
    p.add_argument("type", choices=["bool", "int", "string"])
    p.add_argument("value")
    add_confirm_flags(p, subparser=True)

    p = sub.add_parser("plist-remove", help="remove a key (PREVIEW by default; dangerous)")
    p.add_argument("path")
    p.add_argument("key")
    add_confirm_flags(p, subparser=True)

    p = sub.add_parser("cmd", help="allowlisted action (PREVIEW by default; dangerous)")
    p.add_argument("action", choices=["run", "vfsinit", "sbxescape", "screentime_disable",
                                      "screentime_enable", "respring"])
    add_confirm_flags(p, subparser=True)

    sub.add_parser("repl", help="interactive command loop")

    args = ap.parse_args()
    confirm = args.confirm
    ack = args.ack
    c = Client(args.host, args.port, args.token)
    if not c.token and args.cmd != "repl":
        print("warning: no token supplied (--token or LARA_USB_TOKEN)", file=sys.stderr)

    def execute(tokens, *, allow_confirm=True):
        if not tokens:
            return
        cmd, *rest = tokens
        conf = confirm if allow_confirm else False
        try:
            if cmd == "status":
                print_json(c.call("GET", "/status"))
            elif cmd == "danger":
                print_json(c.call("GET", "/danger"))
            elif cmd == "logs":
                print(c.call("GET", "/logs", params={"lines": str(int(rest[0]) if rest else 200)}).decode(), end="")
            elif cmd == "cat":
                if not rest:
                    raise ValueError("cat needs a path")
                data = c.call("GET", "/file", params={"path": rest[0]})
                if len(rest) > 1 and rest[1] == "--out":
                    if len(rest) < 3:
                        raise ValueError("--out needs a local filename")
                    with open(rest[2], "wb") as f:
                        f.write(data)
                    print(f"wrote {len(data)} bytes -> {rest[2]}")
                else:
                    sys.stdout.buffer.write(data)
            elif cmd in ("listdir", "ls"):
                if not rest:
                    raise ValueError("listdir needs a path")
                raw = c.call("GET", "/listdir", params={"path": rest[0]})
                if "--json" in rest:
                    print_json(raw)
                else:
                    for entry in json.loads(raw).get("entries", []):
                        suffix = "/" if entry.get("isDir") else ""
                        print(f"{entry.get('name','')}{suffix}  [{entry.get('kind','?')}]")
            elif cmd == "stat":
                if not rest:
                    raise ValueError("stat needs a path")
                print_json(c.call("GET", "/stat", params={"path": rest[0]}))
            elif cmd == "put":
                if not rest:
                    raise ValueError("put needs a path")
                target = rest[0]
                if "--data" in rest:
                    data = rest[rest.index("--data") + 1].encode()
                elif "--stdin" in rest:
                    data = sys.stdin.buffer.read()
                elif len(rest) > 1:
                    with open(rest[1], "rb") as f:
                        data = f.read()
                else:
                    raise ValueError("put needs a local file, --data, or --stdin")
                out = c.mutate("PUT", "/file", params={"path": target}, data=data,
                               confirm=conf, ack=ack)
                print(out.decode(), end="")
            elif cmd == "plist":
                if not rest:
                    raise ValueError("plist needs a path")
                print_json(c.call("GET", "/plist", params={"path": rest[0]}))
            elif cmd == "plist-set":
                if len(rest) != 4:
                    raise ValueError("usage: plist-set PATH KEY bool|int|string VALUE")
                out = c.mutate("POST", "/plist", params={
                    "path": rest[0], "op": "set", "key": rest[1],
                    "type": rest[2], "value": rest[3],
                }, confirm=conf, ack=ack)
                print(out.decode(), end="")
            elif cmd == "plist-remove":
                if len(rest) != 2:
                    raise ValueError("usage: plist-remove PATH KEY")
                out = c.mutate("POST", "/plist", params={
                    "path": rest[0], "op": "remove", "key": rest[1],
                }, confirm=conf, ack=ack)
                print(out.decode(), end="")
            elif cmd == "cmd":
                if not rest:
                    raise ValueError("cmd needs an action")
                body = json.dumps({"action": rest[0]}).encode()
                out = c.mutate("POST", "/cmd", data=body, content_type="application/json",
                               confirm=conf, ack=ack)
                print_json(out)
            else:
                raise ValueError(f"unknown command: {cmd}")
        except PreviewOnly:
            if allow_confirm:
                sys.exit(2)
        except (RuntimeError, ValueError, OSError) as e:
            print(f"error: {e}", file=sys.stderr)
            if allow_confirm:
                sys.exit(1)

    if args.cmd == "repl":
        print("lara-f2 usb repl — mutations are ALWAYS preview-only here; use the CLI with --confirm --ack DANGER to execute.")
        while True:
            try:
                line = input("lara> ").strip()
            except (EOFError, KeyboardInterrupt):
                break
            if not line:
                continue
            if line in ("exit", "quit"):
                break
            if line == "help":
                print("status | danger | logs [N] | cat PATH [--out FILE] | plist PATH")
                print("listdir PATH [--json] | stat PATH  (read-only, kernel namecache)")
                print("put|plist-set|plist-remove|cmd ...  (preview-only; execute via CLI --confirm --ack DANGER)")
                continue
            import shlex
            try:
                execute(shlex.split(line), allow_confirm=False)
            except ValueError as e:
                print(f"error: {e}", file=sys.stderr)
        return

    try:
        if args.cmd == "status":
            print_json(c.call("GET", "/status"))
        elif args.cmd == "danger":
            print_json(c.call("GET", "/danger"))
        elif args.cmd == "logs":
            print(c.call("GET", "/logs", params={"lines": str(args.lines)}).decode(), end="")
        elif args.cmd == "cat":
            data = c.call("GET", "/file", params={"path": args.path})
            if args.out:
                with open(args.out, "wb") as f:
                    f.write(data)
                print(f"wrote {len(data)} bytes -> {args.out}")
            else:
                sys.stdout.buffer.write(data)
        elif args.cmd in ("listdir", "ls"):
            raw = c.call("GET", "/listdir", params={"path": args.path, "limit": str(args.limit)})
            if args.json:
                print_json(raw)
            else:
                for entry in json.loads(raw).get("entries", []):
                    suffix = "/" if entry.get("isDir") else ""
                    print(f"{entry.get('name','')}{suffix}  [{entry.get('kind','?')}]")
        elif args.cmd == "stat":
            print_json(c.call("GET", "/stat", params={"path": args.path}))
        elif args.cmd == "put":
            if args.data is not None:
                data = args.data.encode()
            elif args.stdin:
                data = sys.stdin.buffer.read()
            elif args.file:
                with open(args.file, "rb") as f:
                    data = f.read()
            else:
                raise ValueError("put needs a local file, --data, or --stdin")
            print(c.mutate("PUT", "/file", params={"path": args.path}, data=data,
                           confirm=confirm, ack=ack).decode(), end="")
        elif args.cmd == "plist":
            print_json(c.call("GET", "/plist", params={"path": args.path}))
        elif args.cmd == "plist-set":
            print(c.mutate("POST", "/plist", params={
                "path": args.path, "op": "set", "key": args.key,
                "type": args.type, "value": args.value,
            }, confirm=confirm, ack=ack).decode(), end="")
        elif args.cmd == "plist-remove":
            print(c.mutate("POST", "/plist", params={
                "path": args.path, "op": "remove", "key": args.key,
            }, confirm=confirm, ack=ack).decode(), end="")
        elif args.cmd == "cmd":
            body = json.dumps({"action": args.action}).encode()
            print_json(c.mutate("POST", "/cmd", data=body, content_type="application/json",
                                confirm=confirm, ack=ack))
    except PreviewOnly:
        sys.exit(2)
    except (RuntimeError, ValueError, OSError) as e:
        print(f"error: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
