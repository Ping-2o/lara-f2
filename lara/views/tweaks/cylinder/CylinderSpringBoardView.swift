//
//  CylinderSpringBoardView.swift
//  lara-f2 — Cylinder port (MIT, ryannair05/Cylinder-Reborn)
//
//  Cylinder Live (apply the selected effects to the real home screen as
//  baked Core Animation animations that SpringBoard's own scroll view
//  scrubs), plus the RemoteCall probe of Cylinder's SpringBoard hook points,
//  the legacy visibility hook and the SpringBoard prefs plist export.
//

import SwiftUI

struct CylinderSpringBoardView: View {
    @ObservedObject var mgr: laramgr
    @ObservedObject var prefs: CylinderPrefs
    @ObservedObject var catalog: CylinderCatalogModel

    @State private var probes: [CylinderHookProbe] = []
    @State private var status = ""
    @State private var log = ""
    @State private var running = false
    @State private var hookInstalled = false
    @State private var liveInstalled = false
    @State private var probeSummary = ""

    private var selectedEffects: [CylinderEffect] {
        prefs.selected.compactMap { ref in
            guard let name = ref["effect"], let folder = ref["effectFolder"] else { return nil }
            return catalog.effects.first { $0.name == name && $0.folder == folder }
        }
    }

    private let prefsTarget = "/var/mobile/Library/Preferences/com.ryannair05.cylinder.plist"

    var body: some View {
        List {
            Section(header: HeaderLabel(text: "SpringBoard RemoteCall", icon: "terminal")) {
                HStack {
                    Text(L("SpringBoard RemoteCall"))
                    Spacer()
                    if mgr.rcready {
                        Image(systemName: "checkmark.circle").foregroundColor(.green)
                    } else if mgr.rcrunning {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(L("Not initialized")).foregroundColor(.secondary)
                    }
                }
                if !mgr.rcready {
                    Button(L("Initialize RemoteCall")) {
                        mgr.rcinit(process: "SpringBoard", migbypass: false)
                    }
                    .disabled(!mgr.dsready || mgr.rcrunning || isdebugged())
                }
            }

            Section(header: HeaderLabel(text: "Live Home Screen", icon: "sparkles"),
                    footer: Text("Apply runs the selected effects here against your real home screen layout and hands SpringBoard the result as ordinary animations, which its own page scroll then drives. Apply again after moving icons, adding or removing pages, rotating the device, or a respring. On an iPhone Duo one Apply covers both the outer and the inner home screen. With Randomize on, each Apply picks one of the selected effects. Home screen pages only: folders, the Dock, Today View and App Library are left alone.")) {
                Button {
                    applyLive()
                } label: {
                    HStack {
                        Label("Apply to Home Screen", systemImage: "play.circle")
                        Spacer()
                        if running { ProgressView().controlSize(.small) }
                    }
                }
                .disabled(running || !mgr.rcready || !prefs.enabled || selectedEffects.isEmpty)

                Button(role: .destructive) {
                    removeLive()
                } label: {
                    Label("Remove from Home Screen", systemImage: "stop.circle")
                }
                .disabled(running || !mgr.rcready || !liveInstalled)

                HStack {
                    Text(L("Live Effects"))
                    Spacer()
                    Text(liveInstalled ? L("Installed") : L("Not installed"))
                        .foregroundColor(liveInstalled ? .green : .secondary)
                }
                if selectedEffects.isEmpty {
                    Text(L("Select at least one effect in the Effects Library first."))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                } else {
                    Text(selectedEffects.map { $0.name }.joined(separator: ", "))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                if !prefs.enabled {
                    Text(L("Cylinder is switched off on the previous screen."))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }

            Section(header: HeaderLabel(text: "RemoteCall Actions", icon: "wrench.and.screwdriver"),
                    footer: Text("Probe inspects the Objective-C runtime in SpringBoard via lara's RemoteCall. The visibility hook substitutes SBFolderView.iconVisibilityHandling with NSObject.isProxy's IMP (returns 0 / SBIconVisibilityHandlingNone) and is journaled per SpringBoard session for restore. It is a supporting Cylinder hook only and does not animate icons by itself; on iOS 27 that value hides the pages that are off screen, so Apply to Home Screen removes it and uses SpringBoard's own setting instead. The prefs export writes the classic com.ryannair05.cylinder.plist via lara's file-write primitives for an in-SpringBoard Cylinder runtime.")) {
                Button {
                    probeHooks()
                } label: {
                    HStack {
                        Label("Probe Cylinder Hook Points", systemImage: "magnifyingglass")
                        Spacer()
                        if running { ProgressView().controlSize(.small) }
                    }
                }
                .disabled(running || !mgr.rcready)

                Button {
                    installVisibilityHook()
                } label: {
                    Label("Install Visibility Hook", systemImage: "eye.slash")
                }
                .disabled(running || !mgr.rcready || hookInstalled)

                Button {
                    restoreVisibilityHook()
                } label: {
                    Label("Restore Visibility Hook", systemImage: "arrow.uturn.backward")
                }
                .disabled(running || !mgr.rcready || !hookInstalled)

                HStack {
                    Text(L("Visibility Hook"))
                    Spacer()
                    Text(hookInstalled ? L("Installed") : L("Not installed"))
                        .foregroundColor(hookInstalled ? .green : .secondary)
                }

                Button {
                    exportPrefsPlist()
                } label: {
                    Label("Write Prefs Plist to SpringBoard Domain", systemImage: "doc.badge.gearshape")
                }
                .disabled(running || (!mgr.vfsready && !mgr.sbxready))

                if !mgr.vfsready && !mgr.sbxready {
                    Text(L("VFS or sandbox escape must be initialized to write the prefs plist."))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }

            if !status.isEmpty {
                Section {
                    Text(status)
                        .font(.footnote)
                        .textSelection(.enabled)
                }
            }

            if !probes.isEmpty {
                Section(header: HeaderLabel(text: "Hook Point Probe", icon: "list.bullet.rectangle"),
                        footer: Text(probeSummary)) {
                    ForEach(probes) { probe in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: probe.methodFound ? "checkmark.circle.fill" :
                                    (probe.classFound ? "minus.circle" : "xmark.circle"))
                                .foregroundColor(probe.methodFound ? .green : (probe.classFound ? .orange : .red))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(probe.label)
                                    .font(.system(.caption, design: .monospaced))
                                Text(probe.methodFound ? "IMP \(probe.imp)" :
                                        (probe.classFound ? "method not found" : "class not found"))
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }

            Section(header: HeaderLabel(text: "How Live Works", icon: "info.circle"),
                    footer: Text("Checked with all bundled effects in the iOS 27.2 simulator, and on an iPhone Duo with iOS 27.2.1. Effects that depend on how fast you swipe, or that keep state between frames, play back as recorded for a steady swipe.")) {
                Text("Cylinder's tweak runs Lua inside SpringBoard on every scroll frame, which needs injected code. lara has no way to load code into SpringBoard, so the scripts run here instead: once per sampled swipe position, for every page and icon of your layout. The results become keyframe animations, which SpringBoard unarchives like any other. A timer made only of existing SpringBoard objects then sets each page's animation time from the scroll position, so the animation follows your finger and stops when the page settles.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            if !log.isEmpty {
                Section(header: HeaderLabel(text: "Log", icon: "doc.text.magnifyingglass")) {
                    Text(log)
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle("SpringBoard Apply & Hooks")
        .onAppear {
            hookInstalled = mgr.rcready ? CylinderSpringBoardBridge.visibilityInstalled : false
            refreshLiveState()
        }
    }

    /// Asks SpringBoard whether Cylinder Live is installed (a few remote calls).
    private func refreshLiveState() {
        guard mgr.rcready, !mgr.sceneTransitioning, let proc = mgr.sbProc, !running else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            guard let installed = Self.withSession(proc, { CylinderSpringBoardBridge.liveInstalled }) else { return }
            DispatchQueue.main.async { liveInstalled = installed }
        }
    }

    private func applyLive() {
        let paths = selectedEffects.map { $0.path }
        let randomize = prefs.randomized
        var steps = ""
        var applied = false
        runInSession(name: "Apply to Home Screen") {
            let result = CylinderSpringBoardBridge.applyLive(paths: paths, randomize: randomize)
            steps = result.log
            applied = result.ok
            return (result.ok, result.message)
        } completion: { _, _ in
            // A failed apply has already removed whatever was installed before it.
            liveInstalled = applied
            hookInstalled = CylinderSpringBoardBridge.visibilityInstalled
            for line in steps.split(separator: "\n").reversed() {
                appendLog("  \(line)")
            }
        }
    }

    private func removeLive() {
        runInSession(name: "Remove from Home Screen") {
            let (code, msg) = CylinderSpringBoardBridge.removeLive()
            return (code == 1 || code == 2, msg)
        } completion: { ok, _ in
            if ok { liveInstalled = false }
        }
    }

    private func appendLog(_ line: String) {
        let stamp = Self.formatter.string(from: Date())
        log = "[\(stamp)] \(line)\n" + log
        if log.count > 16000 { log = String(log.prefix(16000)) }
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    /// Holds the RemoteCall session open for the whole of `work`, so leaving
    /// the app waits for it instead of cutting it off part-way.
    private static func withSession<T>(_ proc: RemoteCall, _ work: () -> T) -> T? {
        guard ch_remote_begin_operation() else { return nil }
        defer { ch_remote_end_operation() }
        guard !proc.isBroken else { return nil }
        ch_remote_set_session(proc)
        return work()
    }

    private func runInSession(name: String,
                              work: @escaping () -> (Bool, String),
                              completion: @escaping (Bool, String) -> Void) {
        guard mgr.rcready, !mgr.sceneTransitioning, let proc = mgr.sbProc, !proc.isBroken else {
            Alertinator.shared.alert(title: L("RemoteCall Not Ready"),
                                     body: L("Initialize RemoteCall on SpringBoard first (Applying tab)."))
            return
        }
        running = true
        status = "\(name)…"
        mgr.logmsg("(cyl) \(name)...")
        DispatchQueue.global(qos: .userInitiated).async {
            // Keeps every RemoteCall line if SpringBoard or the phone goes down.
            globallogger.setcrashsafe(true)
            let (ok, msg) = Self.withSession(proc, work) ?? (false, "RemoteCall is shutting down or broken; try again.")
            globallogger.setcrashsafe(false)
            DispatchQueue.main.async {
                running = false
                status = msg
                appendLog("\(name): \(ok ? "OK" : "FAIL") — \(msg)")
                mgr.logmsg("(cyl) \(name) -> \(ok ? "ok" : "failed"): \(msg)")
                completion(ok, msg)
            }
        }
    }

    private func probeHooks() {
        var result: [CylinderHookProbe] = []
        runInSession(name: "Probe Hook Points") {
            result = CylinderSpringBoardBridge.probe()
            if result.isEmpty { return (false, "Probe failed or returned no rows.") }
            let found = result.filter { $0.methodFound }.count
            return (true, "Probe complete: \(found)/\(result.count) hook points resolved.")
        } completion: { ok, msg in
            probes = result
            let found = result.filter { $0.methodFound }.count
            let missing = result.count - found
            probeSummary = ok ? "\(found) methods found, \(missing) missing on this SpringBoard." : msg
        }
    }

    private func installVisibilityHook() {
        runInSession(name: "Install Visibility Hook") {
            let (code, msg) = CylinderSpringBoardBridge.installVisibilityHook()
            return (code == 1 || code == 2, msg)
        } completion: { _, _ in
            hookInstalled = CylinderSpringBoardBridge.visibilityInstalled
        }
    }

    private func restoreVisibilityHook() {
        runInSession(name: "Restore Visibility Hook") {
            let (code, msg) = CylinderSpringBoardBridge.restoreVisibilityHook()
            return (code == 1 || code == 2, msg)
        } completion: { _, _ in
            hookInstalled = CylinderSpringBoardBridge.visibilityInstalled
        }
    }

    private func exportPrefsPlist() {
        guard let data = prefs.springBoardPlistData() else {
            status = "Could not serialize Cylinder prefs plist."
            return
        }
        running = true
        status = "Writing \(prefsTarget)…"
        let target = prefsTarget
        DispatchQueue.global(qos: .userInitiated).async {
            let result = mgr.lara_overwritefile(target: target, data: data)
            DispatchQueue.main.async {
                running = false
                status = result.ok ? "Wrote \(target) (\(data.count) bytes)."
                                   : "Write failed: \(result.message)"
                appendLog("Write prefs plist: \(result.ok ? "OK" : "FAIL") — \(result.message)")
                mgr.logmsg("(cyl) Write prefs plist -> \(result.ok ? "ok" : "failed")")
            }
        }
    }
}
