//
//  AutoInitView.swift
//  lara
//
//  Automatic startup flow: profile -> Run Exploit -> Initialize System
//  (VFS + sandbox escape) -> Initialize RemoteCall, then jump to Tweaks.
//

import SwiftUI
import Combine
import AppIntents
import CoreLocation

extension Notification.Name {
    static let laraAutoStartRequested = Notification.Name("laraAutoStartRequested")
}

@MainActor
final class AutoInitModel: ObservableObject {
    enum Step: Int, CaseIterable {
        case profile, exploit, system, remoteCall

        var title: String {
            switch self {
            case .profile: return "Профиль устройства"
            case .exploit: return "Run Exploit"
            case .system: return "Initialize System"
            case .remoteCall: return "Initialize RemoteCall"
            }
        }

        var icon: String {
            switch self {
            case .profile: return "person.badge.key"
            case .exploit: return "bolt.fill"
            case .system: return "externaldrive.fill"
            case .remoteCall: return "syringe.fill"
            }
        }
    }

    @Published var step: Step = .profile
    @Published var detail: String = "Подготовка…"
    @Published var progress: Double = 0.0
    @Published var error: String?
    @Published var running: Bool = false
    @Published var finished: Bool = false

    private var profileRefreshResult: Bool?
    private var didStart = false
    private var task: Task<Void, Never>?

    func cancel() {
        task?.cancel()
        task = nil
        running = false
    }

    func startIfNeeded(mgr: laramgr, onFinish: @escaping (Bool) -> Void) {
        guard !didStart else { return }
        didStart = true
        start(mgr: mgr, onFinish: onFinish)
    }

    func start(mgr: laramgr, onFinish: @escaping (Bool) -> Void) {
        guard !running else { return }
        error = nil
        finished = false
        running = true
        profileRefreshResult = nil
        step = .profile
        detail = "Подготовка…"
        progress = 0.02
        task?.cancel()
        task = Task { @MainActor in
            await runFlow(mgr: mgr, onFinish: onFinish)
        }
    }

    private func sleep(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
    }

    private func fail(_ message: String) {
        error = message
        detail = message
        running = false
    }

    private func runFlow(mgr: laramgr, onFinish: @escaping (Bool) -> Void) async {
        guard !Task.isCancelled else { return }
        guard !isdebugged() else {
            fail("Отладчик подключён — эксплойт недоступен.")
            return
        }

        // 0. On first launch the location keep-alive prompt is on screen.
        // Wait until the user answers it before starting the exploit so the
        // system alert's scene .inactive transition cannot race ds_run().
        if UserDefaults.standard.bool(forKey: "locationKeepAlive") {
            let loc = LaraLocationKeepAlive.shared
            if loc.authorizationStatus == .notDetermined {
                detail = "Разреши геолокацию для работы в фоне…"
                var waited = 0
                while loc.authorizationStatus == .notDetermined && waited < 300 && !Task.isCancelled {
                    await sleep(0.1)
                    waited += 1
                }
                guard !Task.isCancelled else { return }
            }
        }

        // 1. Signed profile
        step = .profile
        detail = "Проверка подписанного профиля…"
        progress = 0.05
        offsets_init()
        mgr.profileReady = lara_profile_ready()
        if !mgr.profileReady {
            detail = "Загрузка профиля из сети…"
            profileRefreshResult = nil
            RemoteProfileUpdater.shared.refreshProfile { [weak self] ok, status in
                DispatchQueue.main.async {
                    self?.profileRefreshResult = ok
                    print("[autoboot] profile refresh ok=\(ok ? 1 : 0) status=\(status)")
                    fflush(stdout)
                }
            }
            var waited = 0
            while profileRefreshResult == nil && waited < 60 && !Task.isCancelled {
                await sleep(0.15)
                waited += 1
            }
            guard !Task.isCancelled else { return }
            offsets_init()
            mgr.profileReady = lara_profile_ready()
        }
        guard mgr.profileReady else {
            fail("Нет подписанного профиля для этой сборки iOS. Проверь интернет и нажми «Повторить».")
            return
        }
        progress = 0.15

        // 2. Run Exploit
        step = .exploit
        if !mgr.dsready {
            if !mgr.dsrunning {
                offsets_init()
                mgr.profileReady = lara_profile_ready()
                mgr.run()
                await sleep(0.15)
            }
            let deadline = Date().addingTimeInterval(240)
            while !mgr.dsready && mgr.dsrunning && Date() < deadline && !Task.isCancelled {
                let pct = Int(max(0, min(1, mgr.dsprogress)) * 100)
                let status = mgr.dsstatus.isEmpty ? "Запуск эксплойта…" : mgr.dsstatus
                detail = "\(status) (\(pct)%)"
                progress = 0.15 + 0.4 * max(0, min(1, mgr.dsprogress))
                await sleep(0.15)
            }
            guard !Task.isCancelled else { return }
            if !mgr.dsready && mgr.dsrunning {
                mgr.cancelRun()
                fail("Run Exploit не завершился за 4 минуты.")
                return
            }
            guard mgr.dsready else {
                fail(mgr.dsstatus.isEmpty ? "Run Exploit не удался." : mgr.dsstatus)
                return
            }
        }
        detail = "Эксплойт работает."
        progress = 0.55

        // 3. Initialize System (VFS + sandbox escape)
        step = .system
        if !mgr.vfsready {
            detail = "Initialize System: VFS…"
            if !mgr.vfsrunning { mgr.vfsinit() }
            await sleep(0.1)
            var waited = 0
            while mgr.vfsrunning && waited < 300 && !Task.isCancelled {
                await sleep(0.15)
                waited += 1
            }
            guard !Task.isCancelled else { return }
            guard mgr.vfsready else {
                fail(mgr.vfsrunning ? "VFS завис." : "Initialize System (VFS) не удался.")
                return
            }
        }
        progress = 0.7
        if !mgr.sbxready {
            detail = "Initialize System: Sandbox escape…"
            if !mgr.sbxrunning { mgr.sbxescape() }
            await sleep(0.1)
            var waited = 0
            while mgr.sbxrunning && waited < 240 && !Task.isCancelled {
                await sleep(0.15)
                waited += 1
            }
            guard !Task.isCancelled else { return }
            guard mgr.sbxready else {
                fail(mgr.sbxrunning ? "Sandbox escape завис." : "Initialize System (Sandbox escape) не удался.")
                return
            }
        }
        detail = "Система инициализирована."
        progress = 0.8

        // 4. Initialize RemoteCall
        step = .remoteCall
        if !mgr.rcready {
            var lastError = "Initialize RemoteCall не удался."
            for attempt in 1...2 {
                if mgr.rcready { break }
                detail = attempt == 1 ? "Initialize RemoteCall…" : "Initialize RemoteCall (повтор)…"
                mgr.rcinit(process: "SpringBoard", migbypass: false) { success in
                    if !success {
                        DispatchQueue.main.async {
                            print("[autoboot] rcinit attempt failed: \(RemoteCall.lastInitError() ?? "none")")
                            fflush(stdout)
                        }
                    }
                }
                await sleep(0.15)
                var waited = 0
                while mgr.rcrunning && !mgr.rcready && waited < 300 && !Task.isCancelled {
                    await sleep(0.15)
                    waited += 1
                }
                guard !Task.isCancelled else { return }
                if mgr.rcready { break }
                if mgr.rcready == false, let e = mgr.rcLastError, !e.isEmpty {
                    lastError = e
                } else if mgr.rcrunning {
                    lastError = "RemoteCall завис."
                }
                if mgr.rcrunning { break }
                if attempt == 1 { await sleep(0.5) }
            }
            guard mgr.rcready else {
                fail(lastError)
                return
            }
        }
        detail = "RemoteCall подключён."
        progress = 1.0
        guard !Task.isCancelled else { return }
        finished = true
        running = false
        detail = "Готово"
        onFinish(true)
    }
}

struct AutoInitView: View {
    @EnvironmentObject private var mgr: laramgr
    @StateObject private var model = AutoInitModel()
    let onFinish: (Bool) -> Void

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.black, Color(red: 0.06, green: 0.05, blue: 0.12)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer(minLength: 12)

                VStack(spacing: 6) {
                    Image(systemName: "bolt.shield.fill")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("larapizdaiosHotfix2")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)
                    Text("автозапуск v1.1.0 · build patch")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.65))
                }

                VStack(spacing: 12) {
                    ForEach(AutoInitModel.Step.allCases, id: \.rawValue) { item in
                        HStack(spacing: 12) {
                            Group {
                                if item.rawValue < model.step.rawValue || model.finished {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                } else if item == model.step && model.running {
                                    ProgressView()
                                        .tint(.white)
                                } else if item == model.step && model.error != nil {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.red)
                                } else {
                                    Image(systemName: item.icon)
                                        .foregroundStyle(.white.opacity(0.45))
                                }
                            }
                            .frame(width: 26, height: 26)
                            Text(item.title)
                                .font(.body.weight(item == model.step ? .semibold : .regular))
                                .foregroundStyle(.white.opacity(item == model.step || model.finished ? 1 : 0.6))
                            Spacer()
                        }
                    }
                }
                .padding(18)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 24)

                VStack(spacing: 10) {
                    ProgressView(value: model.progress)
                        .tint(.white)
                    Text(model.detail)
                        .font(.footnote)
                        .foregroundStyle(model.error == nil ? .white.opacity(0.75) : Color.red.opacity(0.95))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .top)
                }
                .padding(.horizontal, 28)

                if let error = model.error {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }

                HStack(spacing: 12) {
                    if model.error != nil {
                        Button {
                            model.start(mgr: mgr, onFinish: onFinish)
                        } label: {
                            Label("Повторить", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                    }
                    Button {
                        model.cancel()
                        onFinish(false)
                    } label: {
                        Text(model.error == nil ? "Пропустить" : "Вручную")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 24)

                Spacer(minLength: 8)
            }
        }
        .interactiveDismissDisabled(true)
        .onAppear {
            model.startIfNeeded(mgr: mgr, onFinish: onFinish)
        }
    }
}


@available(iOS 16.0, *)
struct LaraAutoStartIntent: AppIntent {
    static var title: LocalizedStringResource = "Auto Start larapizdaiosHotfix2"
    static var description = IntentDescription("Runs Run Exploit, Initialize System and Initialize RemoteCall, then restores saved tweaks.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            gAutoStartRequestedByURL = true
            NotificationCenter.default.post(name: .laraAutoStartRequested, object: nil)
        }
        return .result(dialog: "Автозапуск larapizdaiosHotfix2 запущен.")
    }
}
