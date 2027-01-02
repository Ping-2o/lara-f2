//
//  JinsbSourcesView.swift
//  lara-f2
//
//  jinsb sources browser: repo.json sources, packages, search, updates,
//  install/remove, and per-package settings. All network, parsing, checksum and
//  storage work is done by the vendored jinsb Sources.m.
//

import SwiftUI

struct JinsbSourcesView: View {
    @State private var sources: [[String: Any]] = []
    @State private var updates: [[String: Any]] = []
    @State private var waiting: [String] = []
    @State private var updating = false
    @State private var searchText = ""
    @State private var showingAdd = false
    @State private var newURL = ""
    @State private var alertMessage: String?

    private var searchResults: [[String: Any]] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return q.isEmpty ? [] : jinsb_sources_search(q, nil)
    }

    var body: some View {
        List {
            if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section {
                    let results = searchResults
                    if results.isEmpty {
                        Text("Nothing found.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(results, id: \.jinsbPackageRowID) { package in
                            NavigationLink {
                                JinsbPackageView(package: package)
                            } label: {
                                JinsbPackageRow(package: package)
                            }
                        }
                    }
                } header: {
                    HeaderLabel(text: "Search Results", icon: "magnifyingglass")
                }
            }
            if !updates.isEmpty || !waiting.isEmpty {
                Section {
                    ForEach(updates, id: \.jinsbPackageRowID) { package in
                        NavigationLink {
                            JinsbPackageView(package: package)
                        } label: {
                            JinsbPackageRow(package: package)
                        }
                    }
                    if updates.count > 1 {
                        Button {
                            updateAll()
                        } label: {
                            HStack {
                                Text(updating ? "Updating…" : "Update All")
                                Spacer()
                                if updating { ProgressView() }
                            }
                        }
                        .disabled(updating)
                    }
                } header: {
                    HeaderLabel(text: "Updates", icon: "arrow.down.circle.fill")
                } footer: {
                    if waiting.isEmpty {
                        Text("Newer versions of installed tweaks from their sources.")
                    } else {
                        Text("Updated, but the old version is still running: \(waiting.joined(separator: ", ")). Close lara, open it again and tap Inject.")
                    }
                }
            }
            Section {
                ForEach(sources, id: \.jinsbSourceID) { source in
                    NavigationLink {
                        JinsbSourcePackagesView(url: jinsbString(source["url"]))
                    } label: {
                        JinsbSourceRow(source: source)
                    }
                    .contextMenu {
                        if jinsbString(source["url"]).hasPrefix("http") {
                            Button {
                                UIPasteboard.general.string = jinsbString(source["url"])
                            } label: {
                                Label("Copy Source Address", systemImage: "doc.on.doc")
                            }
                            ShareLink(item: jinsbString(source["url"])) {
                                Label("Share…", systemImage: "square.and.arrow.up")
                            }
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if jinsbString(source["url"]) != "jinsb://default" {
                            Button(role: .destructive) {
                                jinsb_sources_remove(jinsbString(source["url"]))
                                reload()
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }
                }
            } footer: {
                Text("A source is a folder on a web server with a repo.json (jinsb format). Cydia and Sileo repos do not work. Pull down to check sources again. Swipe a source to remove it; its installed tweaks stay. Touch and hold a source to copy or share its address.")
            }
        }
        .navigationTitle("Jinsb Sources")
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search all sources")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    newURL = ""
                    showingAdd = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .refreshable {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                jinsb_sources_refresh {
                    continuation.resume()
                }
            }
            reload()
        }
        .onAppear {
            jinsb_prepare_last_call()
            reload()
            jinsb_sources_refresh(nil)
        }
        .onReceive(NotificationCenter.default.publisher(for: .jinsbSourcesChanged)) { _ in
            reload()
        }
        .alert("Add a source", isPresented: $showingAdd) {
            TextField("https://example.com/repo", text: $newURL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Add") {
                if let error = jinsb_sources_add(newURL) {
                    alertMessage = error
                }
                reload()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The address of a jinsb source. Tweaks from a source work on SpringBoard like the built-in ones: add only sources you trust.")
        }
        .alert("Jinsb", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private func reload() {
        sources = jinsb_sources_all()
        updates = jinsb_sources_updates()
        waiting = jinsb_sources_waiting()
    }

    private func updateAll() {
        if updating { return }
        updating = true
        jinsb_sources_update_all { error in
            updating = false
            reload()
            if let error = error { alertMessage = error }
        }
    }
}

private extension Dictionary where Key == String, Value == Any {
    var jinsbSourceID: String {
        let url = jinsbString(self["url"])
        return url.isEmpty ? UUID().uuidString : url
    }
}

struct JinsbSourceRow: View {
    let source: [String: Any]

    private var url: String { jinsbString(source["url"]) }
    private var isDefault: Bool { url == "jinsb://default" }
    private var packages: [[String: Any]] { (source["packages"] as? [[String: Any]]) ?? [] }
    private var name: String {
        let n = jinsbString(source["name"])
        return n.isEmpty ? url : n
    }
    private var subtitle: String {
        let error = jinsbString(source["error"])
        if !error.isEmpty && packages.isEmpty { return "Not usable: \(error)" }
        let base = packages.count == 1 ? "1 tweak" : "\(packages.count) tweaks"
        return error.isEmpty ? base : "\(base) · not refreshed: \(error)"
    }

    var body: some View {
        HStack(spacing: 12) {
            JinsbIconView(item: source, symbol: "shippingbox")
                .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline)
                Text(isDefault ? "Built in" : url)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct JinsbIconView: View {
    let item: [String: Any]
    let symbol: String

    @State private var image: UIImage?
    @State private var token = ""

    private var itemToken: String {
        "\(jinsbString(item["url"]))|\(jinsbString(item["source"]))|\(jinsbString(item["id"]))|\(jinsbString(item["version"]))|\(jinsbString(item["icon"]))|\(jinsbString(item["iconData"]).count)"
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(uiColor: .tertiarySystemFill))
                    Image(systemName: symbol)
                        .font(.system(size: 20))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onAppear { loadIfNeeded() }
        .onChange(of: itemToken) { _ in loadIfNeeded() }
    }

    private func loadIfNeeded() {
        let current = itemToken
        if token == current { return }
        token = current
        image = nil
        jinsb_sources_icon(item) { loaded in
            guard token == current else { return }
            image = loaded
        }
    }
}

// MARK: - Source packages

struct JinsbSourcePackagesView: View {
    let url: String

    @State private var source: [String: Any]?
    @State private var searchText = ""

    private var filteredGroups: [Group] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return groups }
        let matched = jinsb_sources_search(q, url)
        var bySection: [String: [[String: Any]]] = [:]
        for package in matched {
            let raw = jinsbString(package["section"])
            bySection[raw.isEmpty ? "Tweaks" : raw, default: []].append(package)
        }
        return bySection.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.map { key in
            Group(name: key, packages: bySection[key] ?? [])
        }
    }

    private struct Group: Identifiable {
        let name: String
        let packages: [[String: Any]]
        var id: String { name }
    }

    private var groups: [Group] {
        let packages = (source?["packages"] as? [[String: Any]]) ?? []
        var bySection: [String: [[String: Any]]] = [:]
        for package in packages {
            let raw = jinsbString(package["section"])
            let section = raw.isEmpty ? "Tweaks" : raw
            bySection[section, default: []].append(package)
        }
        return bySection.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.map { key in
            let sorted = (bySection[key] ?? []).sorted {
                jinsbString($0["name"]).localizedCaseInsensitiveCompare(jinsbString($1["name"])) == .orderedAscending
            }
            return Group(name: key, packages: sorted)
        }
    }

    var body: some View {
        List {
            if let source {
                let description = jinsbString(source["description"])
                if !description.isEmpty {
                    Section {
                        Text(description)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if filteredGroups.isEmpty {
                Section {
                    let error = jinsbString(source?["error"])
                    if !error.isEmpty {
                        Text("This source could not be read: \(error).")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("This source has no tweaks.")
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                ForEach(filteredGroups) { group in
                    Section(group.name) {
                        ForEach(group.packages, id: \.jinsbPackageRowID) { package in
                            NavigationLink {
                                JinsbPackageView(package: package)
                            } label: {
                                JinsbPackageRow(package: package)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(jinsbString(source?["name"]).isEmpty ? "Packages" : jinsbString(source?["name"]))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search this source")
        .refreshable {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                jinsb_sources_refresh {
                    continuation.resume()
                }
            }
            reload()
        }
        .onAppear { reload() }
        .onReceive(NotificationCenter.default.publisher(for: .jinsbSourcesChanged)) { _ in
            reload()
        }
    }

    private func reload() {
        let all = jinsb_sources_all()
        source = all.first { jinsbString($0["url"]) == url }
    }
}

private extension Dictionary where Key == String, Value == Any {
    var jinsbPackageRowID: String {
        "\(jinsbString(self["id"]))|\(jinsbString(self["version"]))"
    }
}

struct JinsbPackageRow: View {
    let package: [String: Any]

    private var identifier: String { jinsbString(package["id"]) }
    private var app: String { jinsbString(package["app"]) }
    private var installed: [String: Any]? { jinsb_installed_package(identifier) }

    private var badge: String {
        if !app.isEmpty { return "App tweak" }
        if !jinsb_device_fits(jinsbString(package["only"]).isEmpty ? nil : jinsbString(package["only"])) { return "Other device" }
        guard let installed else { return "GET" }
        let mine = jinsbString(installed["version"])
        let theirs = jinsbString(package["version"])
        return jinsb_compare_versions(theirs, mine) == .orderedDescending ? "UPDATE" : "INSTALLED"
    }

    var body: some View {
        HStack(spacing: 12) {
            JinsbIconView(item: package, symbol: "puzzlepiece.extension")
                .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(jinsbString(package["name"]).isEmpty ? identifier : jinsbString(package["name"]))
                    .font(.headline)
                Text("\(jinsbString(package["author"]).isEmpty ? identifier : jinsbString(package["author"])) · \(jinsbString(package["version"]))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                let description = jinsbString(package["description"])
                if !description.isEmpty {
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            Text(badge)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(badge == "INSTALLED" ? Color.secondary : Color.accentColor)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Package detail

struct JinsbPackageView: View {
    let package: [String: Any]

    @State private var busy = false
    @State private var refresh = 0
    @State private var alertMessage: String?

    private var identifier: String { jinsbString(package["id"]) }
    private var app: String { jinsbString(package["app"]) }
    private var installed: [String: Any]? { jinsb_installed_package(identifier) }
    private var hasSettings: Bool { jinsb_prefs_schema(identifier).isEmpty == false }

    private var actionTitle: String {
        if app.isEmpty == false { return "APP TWEAK" }
        let only = jinsbString(package["only"])
        if !jinsb_device_fits(only.isEmpty ? nil : only) { return "OTHER DEVICE" }
        guard let installed else { return "GET" }
        let mine = jinsbString(installed["version"])
        let theirs = jinsbString(package["version"])
        return jinsb_compare_versions(theirs, mine) == .orderedDescending ? "UPDATE" : "INSTALLED"
    }

    private var canInstall: Bool {
        !busy && actionTitle != "INSTALLED" && actionTitle != "OTHER DEVICE" && actionTitle != "APP TWEAK"
    }

    private var facts: [(String, String)] {
        var rows: [(String, String)] = []
        rows.append(("Version", jinsbString(package["version"])))
        if let installed, jinsbString(installed["version"]) != jinsbString(package["version"]) {
            rows.append(("Installed", jinsbString(installed["version"])))
        }
        let author = jinsbString(package["author"])
        if !author.isEmpty { rows.append(("Author", author)) }
        let section = jinsbString(package["section"])
        if !section.isEmpty { rows.append(("Section", section)) }
        let only = jinsbString(package["only"])
        if only == "duo" { rows.append(("Made for", "iPhone Duo")) }
        else if only == "bar" { rows.append(("Made for", "every device except iPhone Duo")) }
        if !app.isEmpty { rows.append(("App", app)) }
        rows.append(("Identifier", identifier))
        let sourceURL = jinsbString(package["source"])
        if let source = jinsb_sources_all().first(where: { jinsbString($0["url"]) == sourceURL }) {
            rows.append(("Source", jinsbString(source["name"])))
        }
        return rows
    }

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 14) {
                    JinsbIconView(item: package, symbol: "puzzlepiece.extension")
                        .frame(width: 60, height: 60)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(jinsbString(package["name"]).isEmpty ? identifier : jinsbString(package["name"]))
                            .font(.title3.weight(.bold))
                        Text(jinsbString(package["author"]).isEmpty ? identifier : jinsbString(package["author"]))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                if actionTitle != "APP TWEAK" {
                    Button {
                        install()
                    } label: {
                        HStack {
                            Text(busy ? "Installing…" : (actionTitle == "GET" ? "Install" : actionTitle == "UPDATE" ? "Update" : actionTitle == "INSTALLED" ? "Installed" : "Not for this device"))
                                .fontWeight(.semibold)
                            Spacer()
                            if busy { ProgressView() }
                        }
                    }
                    .disabled(!canInstall)
                }
            } footer: {
                if !app.isEmpty {
                    Text("This is a jinsb tweak for another app (\(app)). jinsb's per-app injection is not part of this lara port, so it can be installed from a source but will stay idle.")
                }
            }

            Section {
                let description = jinsbString(package["description"])
                Text(description.isEmpty ? "No description." : description)
                    .font(.body)
            }

            Section("Details") {
                ForEach(facts, id: \.0) { fact in
                    HStack {
                        Text(fact.0)
                        Spacer()
                        Text(fact.1)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
            }

            if installed != nil {
                Section {
                    if hasSettings {
                        NavigationLink {
                            JinsbPrefsView(identifier: identifier, title: jinsbString(package["name"]).isEmpty ? identifier : jinsbString(package["name"]))
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                    }
                    Button(role: .destructive) {
                        jinsb_sources_uninstall(identifier)
                        refresh += 1
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                } footer: {
                    if jinsb_sources_waiting().contains(identifier) {
                        Text("The old version is still running. To start the new one, close lara, open it again and tap Inject.")
                    } else if app.isEmpty {
                        Text(jinsb_bridge_ready() ? "The tweak is running. Its switch is also on the Jinsb page in Tweaks." : "The tweak starts with the next Inject. Its switch is also on the Jinsb page in Tweaks.")
                    }
                }
            }
        }
        .navigationTitle(jinsbString(package["name"]).isEmpty ? identifier : jinsbString(package["name"]))
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(NotificationCenter.default.publisher(for: .jinsbSourcesChanged)) { _ in
            refresh += 1
        }
        .alert("Not installed", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private func install() {
        guard canInstall else { return }
        busy = true
        jinsb_sources_install(package) { error in
            busy = false
            if let error = error { alertMessage = error }
            refresh += 1
        }
    }
}
