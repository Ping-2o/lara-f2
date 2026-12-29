//
//  ContentView.swift
//  lara
//
//  Created by ruter on 23.03.26.
//

import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var mgr: laramgr
    @ObservedObject private var locKeepAlive = LaraLocationKeepAlive.shared
    @AppStorage("selectedMethod") private var selectedmethod: method = .hybrid
    @AppStorage("logsdisplaymode") private var selectedlogsdisplaymode: logsdisplaymode = .toolbar
    
    @State private var showSettings: Bool = false
    @State private var dlingkcache: Bool = false
    @State private var fetchingProfile: Bool = false

    @State private var debID: String = "com.larapizdaios.tweak.demo"
    @State private var debName: String = "My Tweak"
    @State private var debVersion: String = "1.0.0"
    @State private var debAuthor: String = "larapizdaios"
    @State private var debSummary: String = "Simple Sileo-lite JavaScript tweak"
    @State private var debJS: String = "(() => {\n  log(\"Hello from larapizdaiosHotfix2 tweak!\");\n})();\n"
    @State private var debStatus: String = ""
    @State private var builtDebURL: URL? = nil
    @State private var showDebShare: Bool = false
    @State private var showDebImporter: Bool = false
    @State private var selectedTemplate: String = DebTweakBuilder.templates.first?.id ?? "anitime"
    @State private var exportedDebs: [URL] = []
    @State private var importedDebs: [URL] = []
    @AppStorage("enabledDebs") private var enabledDebsRaw: String = ""
    @State private var showIPAImporter: Bool = false
    @State private var importedIPAs: [URL] = []
    @State private var ipaStatus: String = ""
    
    init() {
        globallogger.capture()
    }
    
    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                List {
                    AlertsSection
                    KeepAliveSection
                    KRWSection
                    RCSection
                    ActionsSection
                    TrollStoreLiteSection
                    DebugSection
                    InlineLogsView()
                    DebBuilderSection
                    Color.clear.frame(height: 90).listRowBackground(Color.clear)
                }
                .navigationTitle("laraiosSemiJail")

                VStack(spacing: 10) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("laraiosSemiJail")
                                .font(.headline)
                            Text(locKeepAlive.running || kaenabled ? "Фон: работает" : "Фон: остановлен")
                                .font(.caption2)
                                .foregroundColor(locKeepAlive.running || kaenabled ? .green : .secondary)
                        }
                        Spacer()
                        Button {
                            showSettings.toggle()
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .frame(width: 44, height: 44)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button(role: .destructive) {
                            mgr.safeExit()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "power")
                                Text("Закрыть")
                                    .fontWeight(.semibold)
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .frame(height: 44)
                            .background(Color.red.opacity(0.88), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
                }
            }
            .toolbar {
                if selectedlogsdisplaymode == .toolbar {
                    Button(action: {
                        mgr.showLogs.toggle()
                    }) {
                        Image(systemName: "terminal")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
        }
        .onAppear {
            if !mgr.profileReady && !fetchingProfile {
                fetchSignedProfile()
            }
        }
    }

    private func fetchSignedProfile() {
        guard !fetchingProfile else { return }
        fetchingProfile = true
        RemoteProfileUpdater.shared.refreshProfile { ok, status in
            DispatchQueue.main.async {
                offsets_init()
                mgr.profileReady = lara_profile_ready()
                fetchingProfile = false
                print("[profileui] fetch result=\(ok ? 1 : 0) status=\(status) ready=\(mgr.profileReady ? 1 : 0)")
                fflush(stdout)
            }
        }
    }
    
    private var AlertsSection: some View {
        Section {
            if !mgr.hasOffsets {
                PlainAlert(title: "No offsets found!", icon: "exclamationmark.triangle.fill", text: "Kernelcache offsets are missing. Click \"Run Exploit\" and then fetch the offsets.")
            }
        }
    }
    
    private var KeepAliveSection: some View {
        Section {
            LabeledContent("Фон") {
                Text(locKeepAlive.running ? "Работает" : "Остановлен")
                    .foregroundColor(locKeepAlive.running ? .green : .secondary)
            }
            if let msg = locKeepAlive.lastMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            if locKeepAlive.running || kaenabled {
                Button(role: .destructive) {
                    locKeepAlive.stopAll()
                } label: {
                    Label("Стоп (остановить работу в фоне)", systemImage: "stop.circle.fill")
                }
            } else {
                Button {
                    locKeepAlive.startAll()
                } label: {
                    Label("Запустить работу в фоне (геолокация)", systemImage: "location.fill")
                }
            }
            Button(role: .destructive) {
                mgr.safeExit()
            } label: {
                Label("Безопасно закрыть lara (без свайпа)", systemImage: "power")
            }
        } header: {
            HeaderLabel(text: "Фон / Keep Alive", icon: "location.fill")
        } footer: {
            Text("Для работы в фоне включи Keep Alive. Когда нужно закрыть приложение — нажми «Безопасно закрыть lara» (это выключит фон и корректно закроет процесс). Не закрывай свайпом из многозадачности во время активного Keep Alive: iOS убивает процесс мгновенно (SIGKILL), и это может вызвать ребут.")
        }
    }

    private var KRWSection: some View {
        Section {
            LabeledContent(content: {
                if mgr.dsready {
                    Image(systemName: "checkmark.circle")
                } else if mgr.dsrunning {
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack {
                            Text("\(Int(mgr.dsprogress * 100))%")
                            ProgressView()
                        }
                        if !mgr.dsstatus.isEmpty {
                            Text(mgr.dsstatus)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                } else if mgr.dsattempted && mgr.dsfailed {
                    Image(systemName: "xmark.circle")
                }
            }) {
                Button((mgr.dsattempted && mgr.dsfailed) ? "Retry Exploit" : "Run Exploit", action: {
                    offsets_init()
                    mgr.profileReady = lara_profile_ready()
                    mgr.run()
                })
                .disabled(mgr.dsready || mgr.dsrunning || isdebugged() || !mgr.profileReady)
            }
            if mgr.dsrunning {
                Button("Cancel Exploit", role: .destructive) {
                    mgr.cancelRun()
                }
            }
            if !mgr.profileReady && !mgr.dsrunning && !mgr.dsready {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Unsupported device or iOS build: no signed profile available"))
                        .font(.footnote)
                        .foregroundColor(.red)
                    Text(String(format: "%@ / %@", String(cString: lara_profile_current_machine()), String(cString: lara_profile_current_build())))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .monospaced()
                    Text(L("This exploit supports iOS 27.0–27.2.1 with a signed profile. Refresh the profile cache or use a supported build."))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Button(action: { fetchSignedProfile() }) {
                        if fetchingProfile {
                            HStack { Text(L("Fetching Signed Profile...")); ProgressView() }
                        } else {
                            Text(L("Fetch Signed Profile"))
                        }
                    }
                    .disabled(fetchingProfile)
                }
            } else if !mgr.dsstatus.isEmpty && !mgr.dsready && !mgr.dsrunning {
                Text(mgr.dsstatus)
                    .font(.footnote)
                    .foregroundColor(mgr.dsfailed ? .red : .secondary)
            }
            
            if mgr.mteSafeMode && mgr.dsready {
                Text(L("MTE hardware detected: socket-carrier-only mode; ANE DMA disabled."))
                    .font(.caption2)
                    .foregroundColor(.orange)
            } else if mgr.mteDegradedMode && mgr.dsready {
                Text(L("MTE hardware: socket carrier unavailable; ANE fallback active (may be unstable)."))
                    .font(.caption2)
                    .foregroundColor(.orange)
            }
            if !mgr.hasOffsets {
                Button {
                    guard !dlingkcache else { return }
                    dlingkcache = true

                    DispatchQueue.global(qos: .userInitiated).async {
                        let fetched = fetchkcache()

                        if fetched {
                            let dlkc = dlkcache()
                            DispatchQueue.main.async {
                                mgr.hasOffsets = dlkc
                                dlingkcache = false
                            }
                            return
                        }

                        DispatchQueue.main.async {
                            mgr.hasOffsets = false
                            dlingkcache = false
                        }
                    }
                } label: {
                    if dlingkcache {
                        HStack {
                            Text("Fetching Kernelcache...")
                            Spacer()
                            ProgressView()
                        }
                    } else {
                        Text("Fetch Kernelcache")
                    }
                }
                .disabled(dlingkcache || !mgr.dsready)
            } else {
                if selectedmethod == .hybrid {
                    LabeledContent(content: {
                        if mgr.vfsready && mgr.sbxready {
                            Image(systemName: "checkmark.circle")
                        } else if mgr.vfsrunning || mgr.sbxrunning {
                            HStack {
                                Text("Running...")
                                ProgressView()
                            }
                        } else if (mgr.vfsattempted && mgr.vfsfailed) || (mgr.sbxattempted && mgr.sbxfailed) {
                            Image(systemName: "xmark.circle")
                        }
                    }) {
                        Button("Initialize System", action: {
                            mgr.vfsinit { _ in
                                mgr.sbxescape()
                            }
                        })
                        .disabled(!mgr.hasOffsets || !mgr.dsready || mgr.vfsrunning || mgr.sbxrunning || (mgr.vfsready && mgr.sbxready))
                    }
                    // VFS-only path for A19 MTE devices / Font Overwrite:
                    // separate row so the two buttons never render as one
                    // combined "Initialize System Font Overwrite" label.
                    LabeledContent(content: {
                        if mgr.vfsready {
                            Image(systemName: "checkmark.circle")
                        } else if mgr.vfsrunning {
                            HStack {
                                Text("Running...")
                                ProgressView()
                            }
                        } else if mgr.vfsattempted && mgr.vfsfailed {
                            Image(systemName: "xmark.circle")
                        }
                    }) {
                        VStack(alignment: .leading, spacing: 2) {
                            Button(L("Font Overwrite")) {
                                mgr.vfsinit()
                            }
                            .disabled(!mgr.hasOffsets || !mgr.dsready || mgr.vfsrunning || mgr.sbxrunning || mgr.vfsready)
                            Text(L("VFS only (skips sandbox escape)"))
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                // initalize vfs
                if selectedmethod == .vfs {
                    LabeledContent(content: {
                        if mgr.vfsready {
                            Image(systemName: "checkmark.circle")
                        } else if mgr.vfsrunning {
                            HStack {
                                Text("\(Int(mgr.dsprogress * 100))%")
                                ProgressView()
                            }
                        } else if mgr.vfsattempted && mgr.vfsfailed {
                            Image(systemName: "xmark.circle")
                        }
                    }) {
                        Button("Initialize VFS", action: {
                            mgr.vfsinit()
                        })
                        .disabled(!mgr.dsready || mgr.vfsready || mgr.vfsrunning || isdebugged())
                    }
                }
                
                // escape sandbox
                if selectedmethod == .sbx {
                    LabeledContent(content: {
                        if mgr.sbxready {
                            Image(systemName: "checkmark.circle")
                        } else if mgr.sbxrunning {
                            HStack {
                                Text("Running...")
                                ProgressView()
                            }
                        } else if mgr.sbxattempted && mgr.sbxfailed {
                            Image(systemName: "xmark.circle")
                        }
                    }) {
                        Button("Escape Sandbox", action: {
                            mgr.sbxescape()
                        })
                        .disabled(!mgr.dsready || mgr.sbxready || mgr.sbxrunning || isdebugged())
                    }
                }
            }
        } header: {
            HeaderLabel(text: "Kernel Read Write", icon: "externaldrive")
        } footer: {
            if isdebugged() {
                Text("Not available while a debugger is attached.")
            }
        }
    }
    
    private var RCSection: some View {
        Group {
            #if !DISABLE_REMOTECALL
            Section {
                // init remotecall
                LabeledContent(content: {
                    if mgr.rcready {
                        if mgr.sbProc?.isBroken == true {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                        } else {
                            Image(systemName: "checkmark.circle")
                        }
                    } else if mgr.sceneTransitioning || mgr.rcrunning {
                        HStack {
                            Text(mgr.sceneTransitioning ? "Resuming…" : "Running...")
                            ProgressView()
                        }
                    } else if mgr.rcfailed {
                        Image(systemName: "xmark.circle")
                    }
                }) {
                    Button("Initialize RemoteCall", action: {
                        mgr.rcinit(process: "SpringBoard", migbypass: false) { success in
                            if success {
                                mgr.logmsg("rc init succeeded!")
                                let pid = mgr.rccall(name: "getpid")
                                mgr.logmsg("remote getpid() returned: \(pid)")
                            } else {
                                mgr.logmsg("rc init failed")
                                mgr.rcfailed = true
                            }
                        }
                    })
                    .disabled(!mgr.dsready || mgr.sceneTransitioning || isdebugged() || mgr.rcrunning || mgr.rcready)
                }
                
                // destroy remotecall
                if mgr.rcready {
                    Button("Destroy Remotecall", action: {
                        mgr.rcdestroy()
                    })
                }
            } header: {
                HeaderLabel(text: "RemoteCall", icon: "syringe")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if let error = mgr.rcLastError ?? mgr.sbProc?.lastError {
                        Text(LF("Error: %@", String(describing: error)))
                            .foregroundColor(.red)
                    }
                    if mgr.sbProc?.isBroken == true {
                        Text("This RemoteCall session is faulted and cannot be reused. Tap Respring, then Initialize RemoteCall again.")
                            .foregroundColor(.orange)
                            .fontWeight(.semibold)
                    }
                    if RemoteCall.isLiveContainerRuntime() && !RemoteCall.isLiveProcessRuntime() {
                        Text("RemoteCall needs a PAC-enabled LiveContainer launch context. The main exploit may still work when RemoteCall is unavailable.")
                    }
                    if isdebugged() {
                        Text("Not available when a debugger is attached.")
                    }
                    Text("RemoteCall is relatively unstable and may not work properly.")
                    if isIOS16() {
                        Text("iOS 16 tip: Open Control Center after tapping Initialize RemoteCall. This significantly improves the success rate and speed.")
                            .fontWeight(.semibold)
                            .foregroundColor(.orange)
                        Text("If initialization fails after about 2 minutes, respring, relaunch Lara, and try again.")
                            .fontWeight(.semibold)
                            .foregroundColor(.red)
                    }
                }
                .font(.footnote)
            }
            #endif
        }
    }
    
    private var ActionsSection: some View {
        Section(header: HeaderLabel(text: "Actions", icon: "wrench.and.screwdriver")) {
            Button {
                NotificationCenter.default.post(name: .laraAutoStartRequested, object: nil)
            } label: {
                Label("Auto Start (Exploit → System → RemoteCall)", systemImage: "bolt.fill")
            }

            Button("Respring", action: {
                mgr.respring()
            })
            
            Button("Panic!", action: {
                mgr.panic()
            })
            
            if isdebugged() {
                Button("Detach Debugger", action: {
                    exit(0)
                })
            }
        }
    }
    
    private func refreshIPAList() {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("ImportedIPAs", isDirectory: true)
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        importedIPAs = files.filter { ["ipa","tipa"].contains($0.pathExtension.lowercased()) }.sorted { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }
    }

    private func importIPA(from src: URL) throws {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("ImportedIPAs", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(src.lastPathComponent)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        #if os(iOS) || os(macOS)
        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }
        #endif
        try fm.copyItem(at: src, to: dest)
    }

    private var TrollStoreLiteSection: some View {
        Section {
            Text("TrollStore Lite (эксперимент): менеджер IPA/TIPA файлов. Импортируй IPA, храни, делись/экспортируй. Полная установка как в оригинальном TrollStore требует отдельной системной уязвимости/инсталлятора — здесь безопасный менеджер и подготовка файлов.")
                .font(.caption)
                .foregroundColor(.secondary)

            Button {
                showIPAImporter = true
            } label: {
                Label("Импортировать IPA/TIPA", systemImage: "square.and.arrow.down")
            }
            .fileImporter(isPresented: $showIPAImporter, allowedContentTypes: [UTType(filenameExtension: "ipa") ?? .data, UTType(filenameExtension: "tipa") ?? .data], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    var n = 0
                    for u in urls {
                        do { try importIPA(from: u); n += 1 } catch { ipaStatus = "Ошибка: \(error.localizedDescription)" }
                    }
                    refreshIPAList()
                    ipaStatus = "Импортировано IPA: \(n)"
                case .failure(let err):
                    ipaStatus = "Ошибка: \(err.localizedDescription)"
                }
            }

            if importedIPAs.isEmpty {
                Text("Пока нет импортированных IPA").font(.caption).foregroundColor(.secondary)
            } else {
                ForEach(importedIPAs, id: \.self) { url in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(url.lastPathComponent).font(.footnote)
                        HStack {
                            ShareLink(item: url) { Label("Поделиться", systemImage: "square.and.arrow.up") }
                            Spacer()
                            Button(role: .destructive) {
                                try? FileManager.default.removeItem(at: url)
                                refreshIPAList()
                            } label: {
                                Label("Удалить", systemImage: "trash")
                            }
                        }
                        .font(.caption)
                    }
                }
            }

            Button("Обновить список IPA") { refreshIPAList() }
                .font(.caption)

            if !ipaStatus.isEmpty {
                Text(ipaStatus).font(.caption).foregroundColor(.secondary).textSelection(.enabled)
            }
        } header: {
            HeaderLabel(text: "TrollStore Lite", icon: "shippingbox.circle")
        }
        .onAppear { refreshIPAList() }
    }

    private func isDebEnabled(_ url: URL) -> Bool {
        enabledDebsRaw.split(separator: "|").map(String.init).contains(url.lastPathComponent)
    }
    private func setDebEnabled(_ url: URL, enabled: Bool) {
        var items = enabledDebsRaw.split(separator: "|").map(String.init).filter { !$0.isEmpty }
        let name = url.lastPathComponent
        items.removeAll { $0 == name }
        if enabled { items.append(name) }
        enabledDebsRaw = items.joined(separator: "|")
    }
    private func refreshDebLists() {
        exportedDebs = DebTweakBuilder.exportedDebs()
        importedDebs = DebTweakBuilder.importedDebs()
    }

    private var DebBuilderSection: some View {
        Section {
            Text("DEB-твики (Sileo-lite формат, iOS 26+). Можно импортировать готовый .deb, собрать из шаблона, включать/выключать в списке и делиться файлом. Применение JS-твиков внутри lara ограничено — .deb можно использовать в Sileo-lite/совместимом загрузчике.")
                .font(.caption)
                .foregroundColor(.secondary)
            DisclosureGroup("Как создать свой твик (инструкция)") {
                Text("1) Выбери шаблон и нажми «Загрузить шаблон в редактор».\n2) Измени Package ID (уникальный, например com.yourname.tweak), название, версию, описание.\n3) В поле JavaScript напиши код твика (main.js). Для Sileo-lite bridge используй функции вида sileo_*_enable/disable (см. шаблоны).\n4) Нажми «Создать .deb твик» — файл попадёт в ExportedDebs (Files → On My iPhone → larapizdaiosHotfix2 → ExportedDebs).\n5) Можно нажать «Поделиться» или «Импортировать .deb».\n6) Переключатель рядом с твиком включает/выключает его в списке (для твоего управления/автозапуска).\n\nВажно: системные твики iOS (Настройки/анимации/иконки) реально применяются только через совместимый runtime (Sileo-lite/bridge) на поддерживаемом устройстве.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Picker("Шаблон", selection: $selectedTemplate) {
                ForEach(DebTweakBuilder.templates) { t in
                    Text(t.name).tag(t.id)
                }
            }
            Button {
                if let t = DebTweakBuilder.templates.first(where: { $0.id == selectedTemplate }) {
                    debID = t.draft.packageID; debName = t.draft.name; debVersion = t.draft.version
                    debAuthor = t.draft.author; debSummary = t.draft.summary; debJS = t.draft.jsCode
                    debStatus = "Шаблон загружен: \(t.name)"
                }
            } label: {
                Label("Загрузить шаблон в редактор", systemImage: "wand.and.stars")
            }

            DisclosureGroup("Редактор .deb") {
                TextField("Package ID (com.author.tweak)", text: $debID)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Название", text: $debName)
                TextField("Версия (1.0.0)", text: $debVersion)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Автор", text: $debAuthor)
                TextField("Описание", text: $debSummary)
                VStack(alignment: .leading, spacing: 6) {
                    Text("JavaScript (main.js)").font(.caption).foregroundColor(.secondary)
                    TextEditor(text: $debJS)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(minHeight: 140)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.25)))
                }
                Button {
                    let draft = LaraDebTweakDraft(packageID: debID, name: debName, version: debVersion, author: debAuthor, summary: debSummary, section: "Tweaks", activation: "persistent", background: "persist", jsCode: debJS)
                    do {
                        let url = try DebTweakBuilder.build(draft)
                        builtDebURL = url
                        refreshDebLists()
                        debStatus = "Готово: \(url.lastPathComponent)"
                        showDebShare = true
                    } catch {
                        builtDebURL = nil
                        debStatus = "Ошибка: \(error.localizedDescription)"
                    }
                } label: {
                    Label("Создать .deb твик", systemImage: "shippingbox.fill")
                }
            }

            Button {
                showDebImporter = true
            } label: {
                Label("Импортировать .deb", systemImage: "square.and.arrow.down")
            }
            .fileImporter(isPresented: $showDebImporter, allowedContentTypes: [UTType(filenameExtension: "deb") ?? .data], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    for u in urls {
                        do { _ = try DebTweakBuilder.importDeb(from: u) } catch { debStatus = "Ошибка импорта: \(error.localizedDescription)" }
                    }
                    refreshDebLists()
                    debStatus = "Импортировано: \(urls.count)"
                case .failure(let err):
                    debStatus = "Ошибка импорта: \(err.localizedDescription)"
                }
            }

            if let builtDebURL {
                ShareLink(item: builtDebURL) {
                    Label("Поделиться последним .deb", systemImage: "square.and.arrow.up")
                }
            }

            if !importedDebs.isEmpty {
                Text("Импортированные").font(.caption).foregroundColor(.secondary)
                ForEach(importedDebs, id: \.self) { url in
                    HStack {
                        Toggle(isOn: Binding(get: { isDebEnabled(url) }, set: { setDebEnabled(url, enabled: $0) })) {
                            VStack(alignment: .leading) {
                                Text(url.lastPathComponent).font(.footnote)
                                Text(isDebEnabled(url) ? "Включён (для автозапуска/списка)" : "Выключен").font(.caption2).foregroundColor(.secondary)
                            }
                        }
                    }
                    .contextMenu {
                        ShareLink(item: url) { Label("Поделиться", systemImage: "square.and.arrow.up") }
                        Button(role: .destructive) { DebTweakBuilder.deleteDeb(url); setDebEnabled(url, enabled: false); refreshDebLists() } label: { Label("Удалить", systemImage: "trash") }
                    }
                }
            }

            if !exportedDebs.isEmpty {
                Text("Созданные").font(.caption).foregroundColor(.secondary)
                ForEach(exportedDebs, id: \.self) { url in
                    HStack {
                        Toggle(isOn: Binding(get: { isDebEnabled(url) }, set: { setDebEnabled(url, enabled: $0) })) {
                            VStack(alignment: .leading) {
                                Text(url.lastPathComponent).font(.footnote)
                                Text(isDebEnabled(url) ? "Включён (для автозапуска/списка)" : "Выключен").font(.caption2).foregroundColor(.secondary)
                            }
                        }
                    }
                    .contextMenu {
                        ShareLink(item: url) { Label("Поделиться", systemImage: "square.and.arrow.up") }
                        Button(role: .destructive) { DebTweakBuilder.deleteDeb(url); setDebEnabled(url, enabled: false); refreshDebLists() } label: { Label("Удалить", systemImage: "trash") }
                    }
                }
            }

            Button("Обновить список") { refreshDebLists() }
                .font(.caption)

            if !debStatus.isEmpty {
                Text(debStatus)
                    .font(.caption)
                    .foregroundColor(debStatus.hasPrefix("Ошибка") ? .red : .secondary)
                    .textSelection(.enabled)
            }
        } header: {
            HeaderLabel(text: "Tweaks / DEB (Sileo-lite)", icon: "shippingbox")
        }
        .onAppear { refreshDebLists() }
    }

    private var DebugSection: some View {
        Group {
            if weonadebugbuild_pjbweouttahereexclamationmark {
                if mgr.dsready {
                    Section(header: HeaderLabel(text: "Debug Only", icon: "ant")) {
                        LabeledContent("kernel_base") {
                            Text(String(format: "0x%llx", mgr.kernbase))
                                .font(.system(.body, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                        LabeledContent("kernel_slide") {
                            Text(String(format: "0x%llx", mgr.kernslide))
                                .font(.system(.body, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
    }

}

// Separate observer so a new stdout line invalidates only the log section,
// not the whole Applying screen (and the other tab's retained views).
private struct InlineLogsView: View {
    @ObservedObject private var logger = globallogger
    @AppStorage("logsdisplaymode") private var selectedlogsdisplaymode: logsdisplaymode = .toolbar
    @AppStorage("loggerNoBS") private var loggernobs: Bool = true

    var body: some View {
        if selectedlogsdisplaymode == .content {
            Section {
                ScrollView {
                    if loggernobs {
                        let combined = logger.logs.joined(separator: "\n")
                        Text(combined)
                            .font(.system(size: 13, design: .monospaced))
                            .lineSpacing(1)
                            .textSelection(.enabled)
                            .onTapGesture {
                                UIPasteboard.general.string = combined
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                    } else {
                        ForEach(Array(logger.logs.enumerated()), id: \.offset) { _, log in
                            Text(log)
                                .font(.system(size: 13, design: .monospaced))
                                .lineSpacing(1)
                                .textSelection(.enabled)
                                .onTapGesture {
                                    UIPasteboard.general.string = log
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                }
                        }
                    }
                }
                .frame(height: 250)

                Button("Copy All") {
                    UIPasteboard.general.string = logger.logs.joined(separator: "\n\n")
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }

                Button("Clear") {
                    logger.clear()
                }
                .foregroundColor(.red)
            } header: {
                HeaderLabel(text: "Logs", icon: "terminal")
            }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(laramgr())
}
