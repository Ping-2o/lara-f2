//
//  LaraLocationKeepAlive.swift
//  lara
//
//  Gold-Nugget-style background keep alive: continuous low-accuracy location
//  updates + silent audio keep the process alive after pressing Home/locking
//  the phone, until the user presses Stop.
//

import Foundation
import CoreLocation
import Combine
import UIKit

final class LaraLocationKeepAlive: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LaraLocationKeepAlive()
    static let enabledKey = "locationKeepAlive"

    @Published var running = false
    @Published var enabled = false
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var lastMessage: String?

    /// True only when location updates are expected to survive backgrounding.
    /// "When In Use" is not enough for background suspension safety.
    var backgroundEffective: Bool {
        running && authorizationStatus == .authorizedAlways
    }

    private let manager: CLLocationManager
    private var wantsRun = false
    private var didRequestAlways = false

    override init() {
        manager = CLLocationManager()
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.activityType = .otherNavigation
        manager.showsBackgroundLocationIndicator = true
        authorizationStatus = manager.authorizationStatus
        wantsRun = UserDefaults.standard.bool(forKey: Self.enabledKey)
        enabled = wantsRun
    }

    private func mainAsync(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }

    private func beginUpdates() {
        guard wantsRun else { return }
        manager.allowsBackgroundLocationUpdates = true
        manager.startUpdatingLocation()
        running = true
        lastMessage = "Работаю в фоне (геолокация + звук). Нажми «Стоп», чтобы остановить."
        print("[loc] background location updates started")
        fflush(stdout)
    }

    private func deniedMessage() -> String {
        return "Геолокация запрещена. Разреши: Настройки → larapizdaios2 hotfix → Геопозиция."
    }

    func start(reason: String = "manual") {
        wantsRun = true
        enabled = true
        UserDefaults.standard.set(true, forKey: Self.enabledKey)
        authorizationStatus = manager.authorizationStatus
        print("[loc] start reason=\(reason) auth=\(manager.authorizationStatus.rawValue)")
        fflush(stdout)
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            beginUpdates()
            if !didRequestAlways {
                didRequestAlways = true
                manager.requestAlwaysAuthorization()
            }
        case .authorizedAlways:
            beginUpdates()
        case .denied, .restricted:
            running = false
            lastMessage = deniedMessage()
        @unknown default:
            break
        }
    }

    func stop() {
        wantsRun = false
        enabled = false
        UserDefaults.standard.set(false, forKey: Self.enabledKey)
        manager.stopUpdatingLocation()
        running = false
        lastMessage = "Фоновое удержание остановлено."
        print("[loc] background location updates stopped")
        fflush(stdout)
    }

    /// Master Stop button: stops both location and silent-audio keep alive and
    /// re-enables normal iOS background suspension.
    func stopAll() {
        stop()
        if kaenabled { toggleka() }
        UserDefaults.standard.set(false, forKey: "keepAlive")
        lastMessage = "Фоновое удержание остановлено. Можно закрывать приложение."
    }

    /// Master Start button: enables both location and silent-audio keep alive.
    func startAll() {
        if !kaenabled { toggleka() }
        UserDefaults.standard.set(true, forKey: "keepAlive")
        start(reason: "manual")
    }

    func handleBecameActive() {
        mainAsync { [weak self] in
            guard let self else { return }
            self.authorizationStatus = self.manager.authorizationStatus
            guard self.wantsRun else { return }
            switch self.manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways:
                if !self.running { self.beginUpdates() }
            case .notDetermined:
                self.manager.requestWhenInUseAuthorization()
            case .denied, .restricted:
                self.running = false
                self.lastMessage = self.deniedMessage()
            @unknown default:
                break
            }
        }
    }

    func refreshState() {
        mainAsync { [weak self] in
            guard let self else { return }
            self.authorizationStatus = self.manager.authorizationStatus
            self.enabled = self.wantsRun
            if !self.wantsRun && self.running {
                self.manager.stopUpdatingLocation()
                self.running = false
            }
        }
    }

    private func handleAuthorizationChange(_ status: CLAuthorizationStatus) {
        authorizationStatus = status
        guard wantsRun else { return }
        switch status {
        case .authorizedWhenInUse, .authorizedAlways:
            beginUpdates()
            if status == .authorizedWhenInUse && !didRequestAlways {
                didRequestAlways = true
                manager.requestAlwaysAuthorization()
            }
        case .denied, .restricted:
            running = false
            lastMessage = deniedMessage()
        case .notDetermined:
            break
        @unknown default:
            break
        }
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        mainAsync { [weak self] in
            self?.handleAuthorizationChange(status)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Updates are intentionally ignored; they only keep the process alive
        // while the app is in the background.
        mainAsync { [weak self] in
            guard let self else { return }
            if self.wantsRun && !self.running {
                self.running = true
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard (error as? CLError)?.code == .denied else { return }
        mainAsync { [weak self] in
            guard let self else { return }
            self.running = false
            self.lastMessage = self.deniedMessage()
        }
    }
}
