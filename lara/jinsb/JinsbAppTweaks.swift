//
//  JinsbAppTweaks.swift
//  lara
//
//  Runs installed jinsb "app" tweaks inside their target app. The script is
//  started in the target process with the resident JavaScriptCore/TouchML
//  engine (CHRemote) through a dedicated RemoteCall session; lara keeps its
//  SpringBoard RemoteCall alive while launching the app.
//

import Foundation
import Combine
import SwiftUI
import UIKit

final class JinsbAppTweaks: ObservableObject {
    static let shared = JinsbAppTweaks()

    @Published private(set) var activeIDs: Set<String> = []
    @Published private(set) var busyIDs: Set<String> = []
    @Published private(set) var status: [String: String] = [:]

    private init() {}

    func isActive(_ identifier: String) -> Bool { activeIDs.contains(identifier) }
    func isBusy(_ identifier: String) -> Bool { busyIDs.contains(identifier) }

    func forget(_ identifier: String) {
        activeIDs.remove(identifier)
        status.removeValue(forKey: identifier)
    }

    private func prefsJSON(_ identifier: String) -> String {
        var dict: [String: Any] = [:]
        for row in jinsb_prefs_schema(identifier) {
            guard let key = row["key"] as? String, !key.isEmpty else { continue }
            let kind = (row["kind"] as? NSNumber)?.intValue ?? 4
            if kind == 4 { continue }
            if let value = jinsb_prefs_get(identifier, key) ?? row["default"] {
                dict[key] = value
            }
        }
        if let data = try? JSONSerialization.data(withJSONObject: dict, options: []),
           let text = String(data: data, encoding: .utf8) {
            return text
        }
        return "{}"
    }

    private func executableName(for app: String) -> String? {
        var buf = [CChar](repeating: 0, count: 256)
        let ok = app.withCString { bundle in
            buf.withUnsafeMutableBufferPointer { ptr in
                ch_app_executable(bundle, ptr.baseAddress, ptr.count)
            }
        }
        guard ok else { return nil }
        let name = String(cString: buf)
        return name.isEmpty ? nil : name
    }

    func inject(identifier: String, package: [String: Any], mgr: laramgr, completion: ((String?) -> Void)? = nil) {
        guard !busyIDs.contains(identifier) else { return }
        let app = jinsbString(package["app"])
        let script = jinsbString(package["script"])
        guard !app.isEmpty, !script.isEmpty else {
            completion?("The package has no app target or script.")
            return
        }
        let prefs = prefsJSON(identifier)
        busyIDs.insert(identifier)
        status[identifier] = "Preparing…"

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let ready = DispatchQueue.main.sync {
                mgr.dsready && mgr.rcready && mgr.sbProc != nil
                    && !mgr.lifecycleTeardownInFlight
                    && !mgr.backgroundSuspendInFlight
                    && !mgr.sceneTransitioning
            }
            guard ready else {
                self.finish(identifier, ok: false, message: "RemoteCall is not ready", mgr: mgr,
                            holdAcquired: false, startedKA: false, bgTask: .invalid, completion: completion)
                return
            }
            guard let exe = self.executableName(for: app) else {
                self.finish(identifier, ok: false, message: "App \(app) is not installed", mgr: mgr,
                            holdAcquired: false, startedKA: false, bgTask: .invalid, completion: completion)
                return
            }

            var startedKA = false
            var bgTask = UIBackgroundTaskIdentifier.invalid
            DispatchQueue.main.sync {
                mgr.beginJitBackgroundHold()
                if !kaenabled {
                    toggleka()
                    startedKA = kaenabled
                }
                bgTask = UIApplication.shared.beginBackgroundTask(withName: "jinsb-app-inject") {}
                self.status[identifier] = "Launching \(app)…"
            }

            let launched = app.withCString { ch_app_launch($0, true) }
            var targetPid: pid_t = 0
            for _ in 0..<60 {
                targetPid = app.withCString { ch_app_pid($0) }
                if targetPid > 0 { break }
                usleep(200000)
            }
            guard targetPid > 0 else {
                self.finish(identifier, ok: false,
                            message: launched ? "\(exe) did not start" : "Could not launch \(app)",
                            mgr: mgr, holdAcquired: true, startedKA: startedKA, bgTask: bgTask,
                            completion: completion)
                return
            }
            usleep(800000)

            var ok = false
            var message = ""
            autoreleasepool {
                if let proc = RemoteCall(process: exe, useMigFilterBypass: false) {
                    let prep = ch_jinsb_prepare_on(proc)
                    if prep == 0 {
                        var result: NSString?
                        let rc = ch_jinsb_start_on(proc, identifier, prefs, script, &result)
                        if rc == 0 {
                            if let log = ch_jinsb_pollLog_on(proc), !log.isEmpty {
                                for line in log.components(separatedBy: "\n") where !line.isEmpty {
                                    laramgr.shared.logmsg("(app js) \(line)")
                                }
                            }
                            let text = result.map { String($0) } ?? ""
                            ok = true
                            message = text == "here already" ? "Already injected into \(app)" : "Injected into \(app)"
                        } else {
                            message = "Start failed: \(result.map { String($0) } ?? "unknown")"
                        }
                    } else {
                        message = "Resident engine prepare failed (\(prep))"
                    }
                    proc.destroy()
                } else {
                    message = "RemoteCall init failed: \(RemoteCall.lastInitError() ?? "unknown")"
                }
            }
            self.finish(identifier, ok: ok, message: message, mgr: mgr,
                        holdAcquired: true, startedKA: startedKA, bgTask: bgTask, completion: completion)
        }
    }

    func stop(identifier: String, package: [String: Any], mgr: laramgr, completion: ((String?) -> Void)? = nil) {
        guard !busyIDs.contains(identifier) else {
            completion?(nil)
            return
        }
        let app = jinsbString(package["app"])
        busyIDs.insert(identifier)
        status[identifier] = "Stopping…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            var message = "Stopped"
            let pid = app.isEmpty ? 0 : app.withCString { ch_app_pid($0) }
            if pid > 0, let exe = self.executableName(for: app),
               let proc = RemoteCall(process: exe, useMigFilterBypass: false) {
                _ = ch_jinsb_stop_on(proc, identifier)
                proc.destroy()
            }
            DispatchQueue.main.async {
                self.activeIDs.remove(identifier)
                jinsb_tweak_set(identifier, false)
                self.busyIDs.remove(identifier)
                self.status[identifier] = message
                completion?(nil)
            }
        }
    }

    func prefsChanged(_ identifier: String) {
        guard activeIDs.contains(identifier),
              let package = jinsb_installed_package(identifier) else { return }
        let app = jinsbString(package["app"])
        guard !app.isEmpty else { return }
        let prefs = prefsJSON(identifier)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let pid = app.withCString { ch_app_pid($0) }
            guard pid > 0, let exe = self.executableName(for: app),
                  let proc = RemoteCall(process: exe, useMigFilterBypass: false) else { return }
            _ = ch_jinsb_setPrefs_on(proc, identifier, prefs)
            proc.destroy()
        }
    }

    private func finish(_ identifier: String, ok: Bool, message: String, mgr: laramgr,
                        holdAcquired: Bool, startedKA: Bool,
                        bgTask: UIBackgroundTaskIdentifier,
                        completion: ((String?) -> Void)?) {
        DispatchQueue.main.async {
            if ok {
                self.activeIDs.insert(identifier)
                jinsb_tweak_set(identifier, true)
            } else {
                self.activeIDs.remove(identifier)
            }
            self.status[identifier] = message
            self.busyIDs.remove(identifier)
            let endHold = {
                if bgTask != .invalid { UIApplication.shared.endBackgroundTask(bgTask) }
                if startedKA && kaenabled { toggleka() }
            }
            if holdAcquired {
                mgr.releaseJitBackgroundHold(completion: endHold)
            } else {
                endHold()
            }
            completion?(ok ? nil : message)
        }
    }
}
