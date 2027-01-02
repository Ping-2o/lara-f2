//
//  JinsbAppTweaks.swift
//  lara
//
//  Runs installed jinsb "app" tweaks inside their target app with the
//  upstream jinsb 2.7.0 AppEngine (AppInject.m + AppEngine/AE1..AE10).
//  lara keeps itself alive with the audio keep-alive while an app engine is
//  active; the kernel carrier/RemoteCall can suspend normally on background.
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

    private var enteredApps: Set<String> = []
    private var keepAliveStarted = false

    private init() {}

    func isActive(_ identifier: String) -> Bool { activeIDs.contains(identifier) }
    func isBusy(_ identifier: String) -> Bool { busyIDs.contains(identifier) }

    func forget(_ identifier: String) {
        activeIDs.remove(identifier)
        status.removeValue(forKey: identifier)
        refreshState()
    }

    func refreshState() {
        var running = Set<String>()
        var entered = Set<String>()
        for package in jinsb_sources_installed() {
            let app = jinsbString(package["app"])
            guard !app.isEmpty else { continue }
            let identifier = jinsbString(package["id"])
            if jinsb_script_is_running(identifier) { running.insert(identifier) }
            if jinsb_app_is_running(app) { entered.insert(app) }
        }
        if running != activeIDs { activeIDs = running }
        enteredApps = entered
        updateKeepAlive()
    }

    private func updateKeepAlive() {
        let need = !enteredApps.isEmpty || !activeIDs.isEmpty || jinsb_app_is_entering()
        if need {
            if !kaenabled {
                toggleka()
                keepAliveStarted = kaenabled
            }
        } else if keepAliveStarted && kaenabled {
            toggleka()
            keepAliveStarted = false
        }
    }

    func inject(identifier: String, package: [String: Any], mgr: laramgr, completion: ((String?) -> Void)? = nil) {
        guard !busyIDs.contains(identifier) else { return }
        let app = jinsbString(package["app"])
        guard !app.isEmpty else {
            completion?("The package has no app target.")
            return
        }
        guard mgr.dsready, jinsb_bridge_ready() else {
            let message = "Inject into SpringBoard first."
            status[identifier] = message
            completion?(message)
            return
        }
        busyIDs.insert(identifier)
        status[identifier] = "Preparing…"
        jinsb_tweak_set(identifier, true)
        DispatchQueue.main.async {
            self.updateKeepAlive()
            jinsb_app_inject(app) { [weak self] error in
                guard let self else { return }
                if let error, !error.isEmpty {
                    self.busyIDs.remove(identifier)
                    self.status[identifier] = error
                    self.refreshState()
                    completion?(error)
                    return
                }
                jinsb_script_set_active(identifier, true)
                self.busyIDs.remove(identifier)
                self.enteredApps.insert(app)
                self.activeIDs.insert(identifier)
                self.status[identifier] = "Injected into \(app)"
                self.updateKeepAlive()
                completion?(nil)
            }
        }
    }

    func stop(identifier: String, package: [String: Any], mgr: laramgr, completion: ((String?) -> Void)? = nil) {
        guard !busyIDs.contains(identifier) else {
            completion?(nil)
            return
        }
        jinsb_tweak_set(identifier, false)
        jinsb_script_set_active(identifier, false)
        activeIDs.remove(identifier)
        status[identifier] = "Stopped"
        refreshState()
        completion?(nil)
    }

    func prefsChanged(_ identifier: String) {
        // AppEngine scripts read jinsb's shared preferences through Prefs.m;
        // toggling the tweak off/on applies them if a script cached values.
    }
}
