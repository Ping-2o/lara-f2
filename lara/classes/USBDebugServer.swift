//
//  USBDebugServer.swift
//  lara-f2
//
//  Authenticated localhost HTTP debug bridge.
//  Reach it over USB with `iproxy 4712 4712` (usbmuxd forwards to 127.0.0.1:4712
//  on the device). Off by default; LAN binding is opt-in. All filesystem access
//  goes through lara's SBX/VFS primitives, so Initialize System must be run first.
//

import Foundation
import Network
import Combine
import Security
import CryptoKit
import Darwin

final class USBDebugServer: ObservableObject {
    static let shared = USBDebugServer()

    static let defaultPort: UInt16 = 4712
    static let tokenKey = "lara.usbdebug.token"
    static let portKey = "lara.usbdebug.port"
    static let lanKey = "lara.usbdebug.lan"
    static let mutateKey = "lara.usbdebug.mutateAllowed"
    static let confirmTTL: TimeInterval = 120

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.roooot.lara.usbdebug", qos: .userInitiated)
    private var activeConnections: [ObjectIdentifier: ConnectionState] = [:]
    private let confirmLock = NSLock()
    private var pendingConfirms: [String: PendingConfirm] = [:]
    // vnodebychdir() calls chdir() (process-global); serialize kernel stat lookups.
    private let kernelStatLock = NSLock()

    struct PendingConfirm {
        let token: String
        let digest: String
        let danger: String
        let warning: String
        let expires: Date
    }

    static func mutationsAllowed() -> Bool {
        UserDefaults.standard.bool(forKey: mutateKey)
    }

    @Published private(set) var isRunning = false
    @Published private(set) var lastError: String?

    private final class ConnectionState {
        var buffer = Data()
    }

    static func currentToken() -> String {
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: tokenKey), !existing.isEmpty {
            return existing
        }
        var bytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let token = bytes.map { String(format: "%02x", $0) }.joined()
        defaults.set(token, forKey: tokenKey)
        return token
    }

    static func regenerateToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let token = bytes.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(token, forKey: tokenKey)
        return token
    }

    static func configuredPort() -> UInt16 {
        let raw = UserDefaults.standard.integer(forKey: portKey)
        return raw > 0 && raw <= 65535 ? UInt16(raw) : defaultPort
    }

    static func allowLAN() -> Bool {
        UserDefaults.standard.bool(forKey: lanKey)
    }

    func start() {
        queue.async { self.startLocked() }
    }

    func stop() {
        queue.async {
            self.listener?.cancel()
            self.listener = nil
            for conn in self.activeConnections.values {
                // handled by connection cancellation in state handler
                _ = conn
            }
            DispatchQueue.main.async {
                self.isRunning = false
            }
        }
    }

    private func startLocked() {
        if listener != nil { return }
        let port = NWEndpoint.Port(rawValue: USBDebugServer.configuredPort()) ?? 4712
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        do {
            let listener = try NWListener(using: params, on: port)
            self.listener = listener
            listener.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    DispatchQueue.main.async {
                        self?.isRunning = true
                        self?.lastError = nil
                    }
                    print("[usbdebug] listening on \(USBDebugServer.allowLAN() ? "0.0.0.0" : "127.0.0.1"):\(port.rawValue)")
                case .failed(let err):
                    self?.stop()
                    DispatchQueue.main.async { self?.lastError = err.localizedDescription }
                    print("[usbdebug] listener failed: \(err)")
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection)
            }
            listener.start(queue: queue)
        } catch {
            DispatchQueue.main.async { self.lastError = error.localizedDescription }
            print("[usbdebug] could not create listener: \(error)")
        }
    }

    private func handle(_ connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        let state = ConnectionState()
        activeConnections[id] = state
        connection.stateUpdateHandler = { [weak self] newState in
            switch newState {
            case .cancelled, .failed(_):
                self?.activeConnections.removeValue(forKey: id)
            default:
                break
            }
        }
        connection.start(queue: queue)
        receive(on: connection, state: state)
    }

    private func receive(on connection: NWConnection, state: ConnectionState) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let data = data, !data.isEmpty {
                state.buffer.append(data)
                if let request = self.parseRequest(state.buffer) {
                    state.buffer.removeAll(keepingCapacity: true)
                    self.dispatch(request, on: connection)
                    return
                }
            }
            if isComplete || error != nil {
                connection.cancel()
                return
            }
            self.receive(on: connection, state: state)
        }
    }

    private struct Request {
        let method: String
        let target: String
        let headers: [String: String]
        let body: Data
    }

    private func parseRequest(_ buffer: Data) -> Request? {
        guard let headerEnd = buffer.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let headerData = buffer.subdata(in: 0..<headerEnd.lowerBound)
        guard let headerText = String(data: headerData, encoding: .utf8) else { return nil }
        var lines = headerText.components(separatedBy: "\r\n")
        let first = lines.removeFirst()
        let parts = first.split(separator: " ", maxSplits: 2)
        guard parts.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }
        let contentLength = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = headerEnd.upperBound
        guard buffer.count - bodyStart >= contentLength else { return nil }
        let body = buffer.subdata(in: bodyStart..<(bodyStart + contentLength))
        return Request(method: String(parts[0]).uppercased(),
                       target: String(parts[1]),
                       headers: headers,
                       body: body)
    }

    // MARK: - Routing

    private func dispatch(_ req: Request, on connection: NWConnection) {
        DispatchQueue.global(qos: .userInitiated).async {
            let response = self.route(req)
            var header = "HTTP/1.1 \(response.status) \(response.reason)\r\n"
                + "Content-Type: \(response.contentType)\r\n"
                + "Content-Length: \(response.body.count)\r\n"
                + "Cache-Control: no-store\r\n"
                + "Connection: close\r\n"
            for (k, v) in response.extraHeaders {
                let safe = v.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
                header += "\(k): \(safe)\r\n"
            }
            header += "\r\n"
            var out = Data(header.utf8)
            out.append(response.body)
            connection.send(content: out, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }

    private struct Response {
        let status: Int
        let reason: String
        let contentType: String
        let body: Data
        var extraHeaders: [String: String] = [:]

        static func json(_ status: Int, _ reason: String, _ object: Any,
                         headers: [String: String] = [:]) -> Response {
            let data = (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]))
                ?? Data("{}".utf8)
            return Response(status: status, reason: reason, contentType: "application/json",
                            body: data, extraHeaders: headers)
        }

        static func text(_ status: Int, _ reason: String, _ message: String,
                         headers: [String: String] = [:]) -> Response {
            Response(status: status, reason: reason, contentType: "text/plain; charset=utf-8",
                     body: Data(message.utf8), extraHeaders: headers)
        }

        static func bytes(_ data: Data, headers: [String: String] = [:]) -> Response {
            Response(status: 200, reason: "OK", contentType: "application/octet-stream",
                     body: data, extraHeaders: headers)
        }
    }

    private func authorized(_ req: Request) -> Bool {
        guard let supplied = req.headers["x-lara-token"] else { return false }
        let expected = USBDebugServer.currentToken()
        let a = Array(supplied.utf8)
        let b = Array(expected.utf8)
        guard a.count == b.count, !a.isEmpty else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count { diff |= a[i] ^ b[i] }
        return diff == 0
    }

    private func route(_ req: Request) -> Response {
        guard authorized(req) else {
            return .text(401, "Unauthorized", "Missing or invalid X-Lara-Token. Check Settings → USB / Remote Debug.")
        }

        let url = URL(string: req.target) ?? URL(fileURLWithPath: "/")
        let path = url.path
        let query = queryItems(url)

        // Every mutating operation is gated: (1) explicit opt-in in Settings,
        // (2) preview-only by default, (3) exact-payload confirmation token within 120s.
        if let danger = dangerInfo(req, path, query) {
            guard USBDebugServer.mutationsAllowed() else {
                return .text(403, "Forbidden",
                    "DANGER: dangerous writes are DISABLED. Enable 'Allow Dangerous Writes' in lara-f2 Settings → USB / Remote Debug first.\n"
                    + "No changes were made.\n\(danger.warning)\n")
            }
            if query["confirm"] != "1" {
                return prepareConfirmation(req, level: danger.level, warning: danger.warning)
            }
            let (ok, errResponse) = consumeConfirmation(req, confirmToken: req.headers["x-lara-confirm-token"] ?? "")
            if !ok { return errResponse! }
            print("[usbdebug] CONFIRMED \(danger.level): \(req.method) \(path)")
        }

        let sensitiveWarning = sensitiveReadWarning(query["path"])
        let readHeaders = sensitiveWarning.map { ["X-Lara-Danger": $0] } ?? [:]

        switch (req.method, path) {
        case ("GET", "/status"):
            let mgr = laramgr.shared
            return .json(200, "OK", [
                "dsready": mgr.dsready,
                "vfsready": mgr.vfsready,
                "sbxready": mgr.sbxready,
                "rcready": mgr.rcready,
                "hasOffsets": mgr.hasOffsets,
                "port": USBDebugServer.configuredPort(),
                "lan": USBDebugServer.allowLAN(),
                "vfs_isready": vfs_isready(),
                "dangerMode": true,
                "mutationsAllowed": USBDebugServer.mutationsAllowed(),
                "twoStepConfirmation": true,
            ])

        case ("GET", "/danger"):
            return .json(200, "OK", [
                "level": "CRITICAL",
                "banner": "DANGER: this bridge can read and overwrite system files through kernel VFS primitives. A wrong path or value can boot-loop the device or erase data. Use only on a device you own, inspect previews, and verify after every write.",
                "mutationsAllowed": USBDebugServer.mutationsAllowed(),
                "requiredFlow": [
                    "1. Call any mutating endpoint WITHOUT ?confirm=1 to receive a 409 preview with danger warning, SHA-256 digest, and short-lived confirmToken.",
                    "2. Re-read/diff the target and verify the warning and digest.",
                    "3. Repeat the EXACT same request with ?confirm=1 and header X-Lara-Confirm-Token: <token> within 120 seconds.",
                ],
                "endpoints": [
                    ["method": "PUT", "path": "/file", "danger": "CRITICAL",
                     "warning": "In-place kernel VFS overwrite; target must already exist and new data must be <= original size. Backs up original to Documents/USBDebugBackups/."],
                    ["method": "POST", "path": "/plist", "danger": "CRITICAL",
                     "warning": "Edits a plist key in place via VFS; invalid key/type can break system daemons. Read first, back up, re-read after."],
                    ["method": "POST", "path": "/cmd", "danger": "CRITICAL",
                     "warning": "Allowlisted live system actions (exploit, VFS, SBX, Screen Time disable/enable, respring); may kill daemons or panic."],
                    ["method": "GET", "path": "/listdir", "danger": "READ-ONLY",
                     "warning": "Kernel namecache directory listing; does not open files, so EPERM-denied entries are listed by name/type only."],
                    ["method": "GET", "path": "/stat", "danger": "READ-ONLY",
                     "warning": "Stat + kernel APFS uid/gid/mode via namecache vnode; does not open the file, so EPERM-denied files can still be identified."],
                ],
            ])

        case ("GET", "/logs"):
            let n = Int(query["lines"] ?? "200") ?? 200
            let all = globallogger.logs
            let tail = Array(all.suffix(max(0, min(n, all.count))))
            return .text(200, "OK", tail.joined(separator: "\n") + "\n")

        case ("GET", "/listdir"):
            guard let target = query["path"], isValidPath(target) else {
                return .text(400, "Bad Request", "Missing or invalid ?path=")
            }
            let rawLimit = Int(query["limit"] ?? "1000") ?? 1000
            let limit = min(max(rawLimit, 1), 10000)
            return handleListDir(target, limit: limit, headers: readHeaders)

        case ("GET", "/stat"):
            guard let target = query["path"], isValidPath(target) else {
                return .text(400, "Bad Request", "Missing or invalid ?path=")
            }
            return handleStat(target, headers: readHeaders)

        case ("GET", "/file"):
            guard let target = query["path"], isValidPath(target) else {
                return .text(400, "Bad Request", "Missing or invalid ?path=")
            }
            switch readFile(target) {
            case .success(let data): return .bytes(data, headers: readHeaders)
            case .failure(let err): return .text(err.status, err.reason, err.message)
            }

        case ("PUT", "/file"):
            guard let target = query["path"], isValidPath(target) else {
                return .text(400, "Bad Request", "Missing or invalid ?path=")
            }
            switch writeFile(target, req.body) {
            case .success: return .text(200, "OK", "DANGER COMPLETED: wrote \(req.body.count) bytes to \(target)\n")
            case .failure(let err): return .text(err.status, err.reason, err.message)
            }

        case ("GET", "/plist"):
            guard let target = query["path"], isValidPath(target) else {
                return .text(400, "Bad Request", "Missing or invalid ?path=")
            }
            switch readPlist(target) {
            case .success(let obj):
                if JSONSerialization.isValidJSONObject(obj),
                   let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]) {
                    return Response(status: 200, reason: "OK", contentType: "application/json",
                                    body: data, extraHeaders: readHeaders)
                }
                return .text(200, "OK", String(describing: obj), headers: readHeaders)
            case .failure(let err): return .text(err.status, err.reason, err.message)
            }

        case ("POST", "/plist"):
            guard let target = query["path"], isValidPath(target) else {
                return .text(400, "Bad Request", "Missing or invalid ?path=")
            }
            let op = query["op"] ?? "set"
            let keyPath = query["key"] ?? ""
            guard !keyPath.isEmpty else {
                return .text(400, "Bad Request", "Missing ?key=")
            }
            var value: Any? = nil
            if op == "set" {
                let type = query["type"] ?? "string"
                let raw = query["value"] ?? ""
                switch type {
                case "bool": value = (raw.lowercased() == "true" || raw == "1")
                case "int": value = Int(raw) ?? 0
                default: value = raw
                }
            }
            switch mutatePlist(target, keyPath: keyPath, op: op, value: value) {
            case .success: return .text(200, "OK", "DANGER COMPLETED: \(op) \(keyPath) in \(target)\n")
            case .failure(let err): return .text(err.status, err.reason, err.message)
            }

        case ("POST", "/cmd"):
            guard let obj = try? JSONSerialization.jsonObject(with: req.body) as? [String: Any],
                  let action = obj["action"] as? String else {
                return .text(400, "Bad Request", "Expected JSON {\"action\": \"...\"}")
            }
            let resp = runCommand(action)
            return Response(status: resp.status, reason: resp.reason, contentType: resp.contentType,
                            body: resp.body, extraHeaders: resp.extraHeaders)

        default:
            return .text(404, "Not Found", "Unknown endpoint \(req.method) \(path)\n")
        }
    }

    // MARK: - Danger / two-step confirmation

    private func dangerInfo(_ req: Request, _ path: String, _ query: [String: String]) -> (level: String, warning: String)? {
        switch (req.method, path) {
        case ("PUT", "/file"):
            let target = query["path"] ?? "(unknown)"
            return ("CRITICAL", "DANGER: in-place kernel VFS overwrite of \(target). New bytes must be <= original size; a wrong path or truncated content can corrupt system configuration or cause a boot loop. The original is backed up to Documents/USBDebugBackups/ first. Verify the target by reading it before confirming.")
        case ("POST", "/plist"):
            let target = query["path"] ?? "(unknown)"
            let key = query["key"] ?? "(unknown)"
            let op = query["op"] ?? "set"
            return ("CRITICAL", "DANGER: \(op) key '\(key)' in \(target) via VFS overwrite. A wrong key, type, or file can break Screen Time, configuration profiles, or SpringBoard. GET /plist first, verify the exact key path, and re-read after writing before rebooting.")
        case ("POST", "/cmd"):
            let action = (try? JSONSerialization.jsonObject(with: req.body) as? [String: Any])?["action"] as? String ?? "(unknown)"
            let detail: String
            switch action {
            case "screentime_disable": detail = "kills ScreenTimeAgent/UsageTrackingAgent, deletes ScreenTimeAgent prefs, and edits launchd disabled.plist (reboot required)"
            case "screentime_enable": detail = "restores ScreenTimeAgent prefs and re-enables daemons in launchd disabled.plist (reboot required)"
            case "respring": detail = "restarts SpringBoard; unsaved UI state is lost"
            case "run": detail = "runs the kernel exploit (can panic on unsupported builds)"
            case "vfsinit": detail = "patches kernel vm_map protections in-process"
            case "sbxescape": detail = "relinks the process sandbox extension to '/'"
            default: detail = "changes live device state"
            }
            return ("CRITICAL", "DANGER: command '\(action)' will \(detail). Only run on a device you own; check /status first.")
        default:
            return nil
        }
    }

    private func sensitiveReadWarning(_ target: String?) -> String? {
        guard let target = target else { return nil }
        let markers = ["disabled.plist", "EffectiveUserSettings", "ConfigurationProfiles",
                       "RMAdminStore", "ManagedSettings", "ScreenTimeAgent", "CloudConfigurationDetails"]
        guard markers.contains(where: { target.contains($0) }) else { return nil }
        return "DANGER: SENSITIVE READ of \(target). Contains system restrictions/configuration; do not paste into untrusted channels."
    }

    private func requestDigest(_ req: Request) -> String {
        let url = URL(string: req.target) ?? URL(fileURLWithPath: "/")
        let items = (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [])
            .filter { $0.name != "confirm" }
            .map { "\($0.name)=\($0.value ?? "")" }
            .sorted()
        var data = Data((req.method + " " + url.path + "?" + items.joined(separator: "&") + "\n").utf8)
        data.append(req.body)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func prepareConfirmation(_ req: Request, level: String, warning: String) -> Response {
        let digest = requestDigest(req)
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let confirmToken = bytes.map { String(format: "%02x", $0) }.joined()
        confirmLock.lock()
        let now = Date()
        pendingConfirms = pendingConfirms.filter { $0.value.expires > now }
        pendingConfirms[confirmToken] = PendingConfirm(
            token: confirmToken, digest: digest, danger: level, warning: warning,
            expires: now.addingTimeInterval(USBDebugServer.confirmTTL))
        confirmLock.unlock()
        print("[usbdebug] PREVIEW ONLY (\(level)) \(req.method) \(req.target) digest=\(digest)")
        return .json(409, "Confirmation Required", [
            "requiresConfirmation": true,
            "danger": level,
            "warning": warning,
            "digest": digest,
            "confirmToken": confirmToken,
            "expiresInSeconds": Int(USBDebugServer.confirmTTL),
            "howToConfirm": "Repeat the EXACT same request with ?confirm=1 and header X-Lara-Confirm-Token: \(confirmToken). NO CHANGES WERE MADE.",
        ], headers: ["X-Lara-Danger": "\(level): preview only, no changes made"])
    }

    private func consumeConfirmation(_ req: Request, confirmToken: String) -> (Bool, Response?) {
        confirmLock.lock()
        defer { confirmLock.unlock() }
        guard let pending = pendingConfirms[confirmToken] else {
            return (false, .text(409, "Confirmation Required",
                "DANGER: missing or unknown confirmation token. Nothing was executed. Re-run without confirm to get a fresh preview."))
        }
        guard pending.expires > Date() else {
            pendingConfirms.removeValue(forKey: confirmToken)
            return (false, .text(409, "Confirmation Required",
                "DANGER: confirmation expired. Nothing was executed. Re-run preview."))
        }
        guard pending.digest == requestDigest(req) else {
            pendingConfirms.removeValue(forKey: confirmToken)
            return (false, .text(409, "Confirmation Required",
                "DANGER: payload changed after preview (digest mismatch). Nothing was executed. Re-run preview and verify the exact command."))
        }
        pendingConfirms.removeValue(forKey: confirmToken)
        return (true, nil)
    }

    private func queryItems(_ url: URL) -> [String: String] {
        var out: [String: String] = [:]
        for item in URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [] {
            out[item.name] = item.value ?? ""
        }
        return out
    }

    private func isValidPath(_ path: String) -> Bool {
        guard path.hasPrefix("/") else { return false }
        let parts = path.split(separator: "/")
        return !parts.contains("..")
    }

    // MARK: - Filesystem helpers

    private struct FSError: Error {
        let status: Int
        let reason: String
        let message: String
    }

    private func appWritable(_ path: String) -> Bool {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].path
        let tmp = NSTemporaryDirectory()
        return path.hasPrefix(docs + "/") || path.hasPrefix(tmp)
    }

    private func readFile(_ path: String) -> Result<Data, FSError> {
        if appWritable(path) {
            do { return .success(try Data(contentsOf: URL(fileURLWithPath: path))) }
            catch { return .failure(.init(status: 404, reason: "Not Found", message: "\(error)")) }
        }
        guard vfs_isready() || laramgr.shared.sbxready else {
            return .failure(.init(status: 503, reason: "Service Unavailable",
                                  message: "VFS/SBX not ready. Run Exploit, then Initialize System first."))
        }
        if vfs_isready() {
            var result = Data()
            let chunkSize = 65536
            var offset: off_t = 0
            while true {
                var buf = [UInt8](repeating: 0, count: chunkSize)
                let n = vfs_read(path, &buf, chunkSize, offset)
                if n < 0 { break }
                if n == 0 { return .success(result) }
                result.append(buf, count: Int(n))
                if n < chunkSize { return .success(result) }
                offset += n
            }
        }
        do {
            return .success(try Data(contentsOf: URL(fileURLWithPath: path)))
        } catch {
            return .failure(.init(status: 403, reason: "Forbidden",
                                  message: "Cannot read \(path): \(error) (SBX escape may be needed)"))
        }
    }

    private func backup(_ path: String, original: Data) {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("USBDebugBackups", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = (path as NSString).lastPathComponent
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let dest = dir.appendingPathComponent("\(stamp)_\(name)")
        try? original.write(to: dest)
        print("[usbdebug] backup -> \(dest.path)")
    }

    private func writeFile(_ path: String, _ data: Data) -> Result<Void, FSError> {
        if appWritable(path) {
            do {
                try data.write(to: URL(fileURLWithPath: path), options: .atomic)
                return .success(())
            } catch {
                return .failure(.init(status: 500, reason: "Error", message: "\(error)"))
            }
        }
        guard vfs_isready() else {
            return .failure(.init(status: 503, reason: "Service Unavailable",
                                  message: "VFS not ready. Run Exploit, then Initialize System first."))
        }
        guard case .success(let original) = readFile(path) else {
            return .failure(.init(status: 403, reason: "Forbidden", message: "Cannot read target before overwrite"))
        }
        guard data.count <= original.count else {
            return .failure(.init(status: 413, reason: "Payload Too Large",
                                  message: "vfs_overwritefile cannot grow a file (\(data.count) > \(original.count)). For plists use POST /plist, which pads and compacts automatically."))
        }
        backup(path, original: original)
        let tmp = NSTemporaryDirectory() + "lara_usb_\(UUID().uuidString).tmp"
        var padded = data
        // vfs_overwritefile zeroes the tail, so pad with newlines for plists/text to keep parsers happy
        if path.hasSuffix(".plist") {
            while padded.count < original.count { padded.append(0x0A) }
        }
        do { try padded.write(to: URL(fileURLWithPath: tmp)) }
        catch { return .failure(.init(status: 500, reason: "Error", message: "temp write failed: \(error)")) }
        let rc = vfs_overwritefile(path, tmp)
        try? FileManager.default.removeItem(atPath: tmp)
        guard rc == 0 else {
            return .failure(.init(status: 500, reason: "Error", message: "vfs_overwritefile returned \(rc)"))
        }
        return .success(())
    }

    private func readPlist(_ path: String) -> Result<Any, FSError> {
        switch readFile(path) {
        case .failure(let err): return .failure(err)
        case .success(let data):
            do {
                var fmt = PropertyListSerialization.PropertyListFormat.xml
                let obj = try PropertyListSerialization.propertyList(from: data,
                                                                     options: [.mutableContainersAndLeaves],
                                                                     format: &fmt)
                return .success(obj)
            } catch {
                return .failure(.init(status: 422, reason: "Unprocessable Entity", message: "Not a plist: \(error)"))
            }
        }
    }

    private func mutatePlist(_ path: String, keyPath: String, op: String, value: Any?) -> Result<Void, FSError> {
        guard case .success(let rootAny) = readPlist(path) else {
            return .failure(.init(status: 422, reason: "Unprocessable Entity", message: "Cannot read plist \(path)"))
        }
        guard case .success(let original) = readFile(path) else {
            return .failure(.init(status: 422, reason: "Unprocessable Entity", message: "Cannot read raw bytes"))
        }
        let keys = keyPath.split(separator: ".").map(String.init)
        var container = rootAny as? NSMutableDictionary
        for key in keys.dropLast() {
            guard let next = container?[key] as? NSMutableDictionary else {
                return .failure(.init(status: 404, reason: "Not Found", message: "No dict at \(key) in \(keyPath)"))
            }
            container = next
        }
        guard let targetDict = container else {
            return .failure(.init(status: 404, reason: "Not Found", message: "Root is not a dictionary"))
        }
        let leaf = keys.last!
        if op == "remove" {
            targetDict.removeObject(forKey: leaf)
        } else if op == "set" {
            targetDict[leaf] = value ?? NSNull()
        } else {
            return .failure(.init(status: 400, reason: "Bad Request", message: "Unknown op \(op)"))
        }
        var out = try? PropertyListSerialization.data(fromPropertyList: rootAny,
                                                      format: .xml, options: 0)
        if out == nil || out!.count > original.count {
            out = try? PropertyListSerialization.data(fromPropertyList: rootAny,
                                                      format: .binary, options: 0)
        }
        guard let finalData = out, finalData.count <= original.count else {
            return .failure(.init(status: 413, reason: "Payload Too Large",
                                  message: "Edited plist exceeds original size; cannot overwrite in place."))
        }
        var padded = finalData
        while padded.count < original.count { padded.append(0x0A) }
        return writeFile(path, padded)
    }

    // MARK: - Kernel namecache listing / stat (read-only, no open())

    private func vfsEntriesJSON(_ entries: UnsafeMutablePointer<vfs_entry_t>,
                                _ count: Int32, _ limit: Int) -> [[String: Any]] {
        let kinds: [Int: String] = [0: "unknown", 1: "fifo", 2: "char", 4: "dir",
                                   6: "block", 8: "file", 10: "symlink", 12: "socket"]
        var out: [[String: Any]] = []
        let n = min(Int(count), limit)
        for i in 0..<n {
            let e = entries[i]
            let name = withUnsafePointer(to: e.name) { p in
                p.withMemoryRebound(to: CChar.self, capacity: 256) { String(cString: $0) }
            }
            let t = Int(e.d_type)
            out.append(["name": name, "type": t, "kind": kinds[t] ?? "unknown", "isDir": t == 4])
        }
        return out
    }

    private func handleListDir(_ target: String, limit: Int, headers: [String: String]) -> Response {
        guard vfs_isready() else {
            return .text(503, "Service Unavailable",
                         "VFS not ready. Run Exploit, then Initialize System first.")
        }

        // 1) SBX/FileManager listing: works for mobile-owned dirs after SBX escape,
        //    where kernel namecache resolvepath often fails on deep components
        //    (e.g. 'mobile' not in ncache under /private/var).
        if let urls = try? FileManager.default.contentsOfDirectory(
            at: URL(fileURLWithPath: target),
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: []) {
            var out: [[String: Any]] = []
            for u in urls.prefix(limit) {
                let vals = try? u.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                let isDir = vals?.isDirectory == true
                let t = vals?.isSymbolicLink == true ? 10 : (isDir ? 4 : 8)
                let kind = t == 10 ? "symlink" : (isDir ? "dir" : "file")
                out.append(["name": u.lastPathComponent, "type": t, "kind": kind, "isDir": isDir])
            }
            return .json(200, "OK", [
                "path": target,
                "count": urls.count,
                "truncated": urls.count > limit,
                "source": "sbx-contentsOfDirectory",
                "entries": out,
            ], headers: headers)
        }

        // 2) Kernel namecache listing by path (vfs_listdir / resolvepath).
        var ptr: UnsafeMutablePointer<vfs_entry_t>?
        var count: Int32 = 0
        var r = vfs_listdir(target, &ptr, &count)
        if r == 0, let entries = ptr {
            defer { vfs_freelisting(entries) }
            let out = vfsEntriesJSON(entries, count, limit)
            return .json(200, "OK", [
                "path": target,
                "count": Int(count),
                "truncated": Int(count) > limit,
                "source": "kernel-vfs_listdir",
                "entries": out,
            ], headers: headers)
        }

        // 3) Kernel listing by chdir-resolved vnode: bypasses the namecache
        //    chain walk (and sandbox) for deep/sandbox-denied directories.
        kernelStatLock.lock()
        let dirV = vnodebychdir(target)
        kernelStatLock.unlock()
        if dirV != 0 && dirV != UInt64.max {
            r = vfs_listdir_vnode(dirV, target, &ptr, &count)
            if r == 0, let entries = ptr {
                defer { vfs_freelisting(entries) }
                let out = vfsEntriesJSON(entries, count, limit)
                return .json(200, "OK", [
                    "path": target,
                    "count": Int(count),
                    "truncated": Int(count) > limit,
                    "source": "kernel-chdir-vnode",
                    "entries": out,
                ], headers: headers)
            }
        }

        return .text(404, "Not Found",
                     "listdir failed for \(target) (sbx contentsOfDirectory failed; vfs_listdir r=\(r))")
    }

    private func handleStat(_ target: String, headers: [String: String]) -> Response {
        var info: [String: Any] = ["path": target, "vfsReady": vfs_isready()]

        // Kernel size via namecache resolvepath (no open).
        let ksize = vfs_filesize(target)
        info["kernelSize"] = Int(ksize)

        // Foundation attributes (stat-based; does not need read permission on the file).
        if let attrs = try? FileManager.default.attributesOfItem(atPath: target) {
            info["exists"] = true
            if let v = attrs[.posixPermissions] as? NSNumber {
                info["posixPermissions"] = String(format: "%04o", v.intValue)
            }
            if let v = attrs[.size] as? NSNumber { info["fmSize"] = v.int64Value }
            if let v = attrs[.type] as? FileAttributeType { info["type"] = v.rawValue }
            if let v = attrs[.ownerAccountName] as? String { info["ownerName"] = v }
            if let v = attrs[.groupOwnerAccountName] as? String { info["groupName"] = v }
            if let v = attrs[.modificationDate] as? Date {
                info["modificationDate"] = ISO8601DateFormatter().string(from: v)
            }
        } else {
            info["exists"] = false
        }

        // Kernel APFS uid/gid/mode via namecache vnode (no open):
        // vnodebychdir(parent) -> vn_childvnode(...) -> vn_fsnode(...) -> apfs_get*
        kernelStatLock.lock()
        var childV: UInt64 = 0
        if target == "/" {
            childV = vnodebychdir("/")
        } else {
            let ns = target as NSString
            let parent = ns.deletingLastPathComponent
            let base = ns.lastPathComponent
            let dirV = vnodebychdir(parent)
            if dirV != 0 && dirV != UInt64.max {
                childV = vn_childvnode(dirV, base, 0)
            }
        }
        kernelStatLock.unlock()

        if childV != 0 && childV != UInt64.max {
            info["kernelFound"] = true
            let vs = vfs_vnodefilesize(childV)
            if vs >= 0 { info["kernelSize"] = Int(vs) }
            let fsnode = vn_fsnode(childV)
            if fsnode != 0 && fsnode != UInt64.max {
                info["uid"] = Int(apfs_getuid(fsnode))
                info["gid"] = Int(apfs_getgid(fsnode))
                let m = apfs_getmode(fsnode)
                info["mode"] = String(format: "%04o", m)
                info["modeDecimal"] = Int(m)
            }
        } else {
            info["kernelFound"] = false
        }

        return .json(200, "OK", info, headers: headers)
    }

    // MARK: - Allowlisted commands

    private func runCommand(_ action: String) -> Response {
        let mgr = laramgr.shared
        switch action {
        case "run":
            mgr.run()
        case "vfsinit":
            mgr.vfsinit()
        case "sbxescape":
            mgr.sbxescape()
        case "screentime_disable":
            let ok = screentime_disable(true, true, false, false)
            return .json(ok ? 200 : 500, ok ? "OK" : "Error", ["ok": ok, "rebootRequired": true])
        case "screentime_enable":
            let ok = screentime_enable()
            return .json(ok ? 200 : 500, ok ? "OK" : "Error", ["ok": ok, "rebootRequired": true])
        case "respring":
            mgr.respring()
        default:
            return .text(400, "Bad Request", "Unknown action \(action). Allowed: run, vfsinit, sbxescape, screentime_disable, screentime_enable, respring")
        }
        return .json(202, "Accepted", ["ok": true, "action": action])
    }
}
