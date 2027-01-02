//
//  JinsbView.swift
//  lara-f2
//
//  jinsb integration.  The C/ObjC runtime in this folder is vendored
//  from 34306/jinsb and keeps jinsb's own JavaScript prelude,
//  hook engine, kernel-assisted SpringBoard bootstrap, sources format,
//  stay-in-SpringBoard engine and preferences.
//  These SwiftUI pages only present that runtime inside lara-f2's Tweaks tab.
//

import SwiftUI

extension Notification.Name {
    static let jinsbSourcesChanged = Notification.Name("SourcesChanged")
}

func jinsbString(_ value: Any?) -> String {
    if let s = value as? String { return s }
    if let n = value as? NSNumber { return n.stringValue }
    return ""
}

struct JinsbView: View {
    @ObservedObject var mgr: laramgr

    @State private var ready = jinsb_bridge_ready()
    @State private var starting = false
    @State private var installed: [[String: Any]] = []
    @State private var updates: [[String: Any]] = []
    @State private var waiting: [String] = []
    @State private var searchText = ""
    @State private var updating = false
    @State private var stayOn = jinsb_resident_wanted()
    @State private var reloadToken = 0
    @State private var errorMessage: String?
    @State private var infoMessage: String?

    private var springBoardTweaks: [[String: Any]] {
        let list = installed.filter { jinsbString($0["app"]).isEmpty }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return list }
        return list.filter { package in
            let words = q.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
            let hay = ["name", "id", "author", "section", "description"].map { jinsbString(package[$0]) }.joined(separator: "\n")
            return words.allSatisfy { hay.localizedStandardContains($0) }
        }
    }

    private var appTweaks: [[String: Any]] {
        installed.filter { !jinsbString($0["app"]).isEmpty }
    }

    var body: some View {
        List {
            bridgeSection
            if !updates.isEmpty || !waiting.isEmpty { updatesSection }
            installedSection
            if !appTweaks.isEmpty { appTweaksSection }
            sourcesSection
            runtimeSection
        }
        .navigationTitle("Jinsb")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search installed tweaks")
        .onAppear {
            jinsb_prepare_last_call()
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: .jinsbSourcesChanged)) { _ in
            reload()
        }
        .alert("Jinsb", isPresented: Binding(
            get: { errorMessage != nil || infoMessage != nil },
            set: { if !$0 { errorMessage = nil; infoMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil; infoMessage = nil }
        } message: {
            Text(errorMessage ?? infoMessage ?? "")
        }
    }

    // MARK: - Bridge

    @ViewBuilder private var bridgeSection: some View {
        Section {
            if ready {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SpringBoard bridge active")
                        Text("jinsb hooks and scripts are running in SpringBoard")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
                Button(role: .destructive) {
                    jinsb_remove_hooks()
                    infoMessage = "Hooks removed from SpringBoard. Reopen lara and tap Inject to start them again."
                } label: {
                    Label("Remove Hooks", systemImage: "xmark.octagon")
                }
            } else {
                Button {
                    inject()
                } label: {
                    HStack {
                        Label(starting ? "Injecting…" : "Inject into SpringBoard", systemImage: "bolt.fill")
                        Spacer()
                        if starting { ProgressView() }
                    }
                }
                .disabled(starting || !mgr.dsready || jinsb_bridge_starting())
            }
        } header: {
            HeaderLabel(text: "SpringBoard Bridge", icon: "bolt.fill")
        }
    }

    private func inject() {
        if starting || jinsb_bridge_starting() { return }
        starting = true
        jinsb_bootstrap { error in
            starting = false
            ready = jinsb_bridge_ready()
            if let error = error { errorMessage = error }
            reload()
        }
    }

    // MARK: - Updates

    @ViewBuilder private var updatesSection: some View {
        Section {
            ForEach(updates, id: \.jinsbRowID) { package in
                NavigationLink {
                    JinsbPackageView(package: package)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(jinsbString(package["name"]).isEmpty ? jinsbString(package["id"]) : jinsbString(package["name"]))
                        Text("Update to \(jinsbString(package["version"]))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if updates.count > 1 {
                Button {
                    updateAll()
                } label: {
                    HStack {
                        Label(updating ? "Updating…" : "Update All", systemImage: "arrow.down.circle")
                        Spacer()
                        if updating { ProgressView() }
                    }
                }
                .disabled(updating)
            }
        } header: {
            HeaderLabel(text: "Updates", icon: "arrow.down.circle.fill")
        }
    }

    private func updateAll() {
        if updating { return }
        updating = true
        jinsb_sources_update_all { error in
            updating = false
            reload()
            if let error = error { errorMessage = error }
        }
    }

    // MARK: - Installed tweaks

    @ViewBuilder private var installedSection: some View {
        Section {
            if springBoardTweaks.isEmpty {
                Text(searchText.isEmpty ? "No SpringBoard tweaks installed. Open Jinsb Sources to install one." : "No installed tweak matches this search.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(springBoardTweaks, id: \.jinsbRowID) { package in
                    JinsbTweakRow(package: package, onChanged: reload)
                }
            }
        } header: {
            HeaderLabel(text: "Installed Tweaks", icon: "puzzlepiece.extension.fill")
        }
    }

    @ViewBuilder private var appTweaksSection: some View {
        Section {
            ForEach(appTweaks, id: \.jinsbRowID) { package in
                JinsbAppTweakRow(package: package, mgr: mgr, onChanged: reload)
            }
        } header: {
            HeaderLabel(text: "App Tweaks", icon: "app.badge")
        } footer: {
            Text("Toggle launches the app and injects the tweak.")
        }
    }

    // MARK: - Sources / runtime

    private var sourcesSection: some View {
        Section(header: HeaderLabel(text: "Sources", icon: "shippingbox")) {
            NavigationLink {
                JinsbSourcesView()
            } label: {
                Label("Jinsb Sources", systemImage: "list.bullet.rectangle")
            }
        }
    }

    private var runtimeSection: some View {
        Section {
            Toggle("Stay without lara", isOn: Binding(
                get: { stayOn },
                set: { on in
                    stayOn = on
                    jinsb_resident_set_wanted(on)
                }
            ))
            NavigationLink {
                JinsbLogView()
            } label: {
                Label("Bridge Log", systemImage: "doc.text.magnifyingglass")
            }
            NavigationLink {
                JinsbConsoleView()
            } label: {
                Label("JavaScript Console", systemImage: "chevron.left.forwardslash.chevron.right")
            }
        } header: {
            HeaderLabel(text: "Runtime", icon: "terminal")
        }
    }

    private func reload() {
        installed = jinsb_sources_installed()
        updates = jinsb_sources_updates()
        waiting = jinsb_sources_waiting()
        stayOn = jinsb_resident_wanted()
        ready = jinsb_bridge_ready()
        JinsbAppTweaks.shared.refreshState()
        reloadToken += 1
    }
}

private extension Dictionary where Key == String, Value == Any {
    var jinsbRowID: String {
        var id = jinsbString(self["id"])
        if id.isEmpty { id = UUID().uuidString }
        return id
    }
}

struct JinsbAppTweakRow: View {
    let package: [String: Any]
    @ObservedObject var mgr: laramgr
    let onChanged: () -> Void
    @ObservedObject private var runner = JinsbAppTweaks.shared

    private var identifier: String { jinsbString(package["id"]) }
    private var title: String {
        let n = jinsbString(package["name"])
        return n.isEmpty ? identifier : n
    }
    private var app: String { jinsbString(package["app"]) }
    private var hasSettings: Bool { jinsb_prefs_schema(identifier).isEmpty == false }
    private var subtitle: String {
        let state = runner.status[identifier]
        if let state, !state.isEmpty { return "\(app) · \(state)" }
        return "\(app) · \(jinsbString(package["version"]))"
    }

    var body: some View {
        HStack(spacing: 8) {
            if hasSettings {
                NavigationLink {
                    JinsbPrefsView(identifier: identifier, title: title)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            if runner.isBusy(identifier) {
                ProgressView()
            } else {
                Toggle("", isOn: Binding(
                    get: { runner.isActive(identifier) },
                    set: { on in
                        if on {
                            runner.inject(identifier: identifier, package: package, mgr: mgr) { _ in onChanged() }
                        } else {
                            runner.stop(identifier: identifier, package: package, mgr: mgr) { _ in onChanged() }
                        }
                    }
                ))
                .labelsHidden()
                .disabled(!jinsb_tweak_fits(identifier))
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                runner.stop(identifier: identifier, package: package, mgr: mgr) { _ in
                    jinsb_sources_uninstall(identifier)
                    runner.forget(identifier)
                    onChanged()
                }
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }
}

struct JinsbTweakRow: View {
    let package: [String: Any]
    let onChanged: () -> Void

    @State private var enabled: Bool = false
    @State private var refresh = 0

    private var identifier: String { jinsbString(package["id"]) }
    private var title: String {
        let n = jinsbString(package["name"])
        return n.isEmpty ? identifier : n
    }
    private var hasSettings: Bool {
        jinsb_prefs_schema(identifier).isEmpty == false
    }

    var body: some View {
        HStack(spacing: 8) {
            if hasSettings {
                NavigationLink {
                    JinsbPrefsView(identifier: identifier, title: title)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                        Text("\(jinsbString(package["version"])) · Settings")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(jinsbString(package["version"]))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            Toggle("", isOn: Binding(
                get: { enabled },
                set: { on in
                    enabled = on
                    jinsb_tweak_set(identifier, on)
                    let id = identifier
                    DispatchQueue.global(qos: .userInitiated).async {
                        jinsb_script_set_active(id, on)
                    }
                }
            ))
            .labelsHidden()
            .disabled(!jinsb_tweak_fits(identifier))
        }
        .onAppear {
            enabled = jinsb_tweak_on(identifier)
        }
        .onChange(of: refresh) { _ in enabled = jinsb_tweak_on(identifier) }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                jinsb_sources_uninstall(identifier)
                onChanged()
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }
}
