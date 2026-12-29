//
//  DebTweakBuilder.swift
//  lara
//
//  Simple local .deb builder/import manager for Sileo-lite compatible tweaks.
//

import Foundation

struct LaraDebTweakDraft {
    var packageID: String = "com.larapizdaios.tweak.demo"
    var name: String = "My Tweak"
    var version: String = "1.0.0"
    var author: String = "larapizdaios"
    var summary: String = "Simple Sileo-lite JavaScript tweak"
    var section: String = "Tweaks"
    var activation: String = "action" // action or persistent
    var background: String = "restore" // restore or persist
    var jsCode: String = """
(() => {
  log("Hello from larapizdaiosHotfix2 tweak!");
})();
"""
}

struct LaraDebTemplate: Identifiable {
    let id: String
    let name: String
    let summary: String
    let draft: LaraDebTweakDraft
}

enum DebTweakBuilder {
    enum BuildError: LocalizedError {
        case invalid(String)
        var errorDescription: String? { if case .invalid(let m) = self { return m }; return "error" }
    }

    static let templates: [LaraDebTemplate] = [
        .init(id: "anitime", name: "AniTime", summary: "Анимированные часы/виджет времени (Sileo-lite bridge)", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.anitime", name: "AniTime", version: "1.0.0", author: "larapizdaios",
            summary: "AniTime-style lock/status time effect (Sileo-lite native bridge)",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  const on = (globalThis.sileo_anitime_enable || globalThis.sileo_status_clock_enable);
  const off = (globalThis.sileo_anitime_disable || globalThis.sileo_status_clock_disable);
  if (typeof on === 'function') on({ style: 'anitime', enabled: true });
  log('AniTime tweak applied');
  globalThis.on_cleanup = () => { try { if (typeof off === 'function') off(); } catch(e) {} };
})();
"""
        )),
        .init(id: "cylinder", name: "Cylinder", summary: "Эффект прокрутки иконок (Cylinder-style)", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.cylinder", name: "Cylinder", version: "1.0.0", author: "larapizdaios",
            summary: "Cylinder-style icon scroll effect",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_icon_shapes_enable === 'function') { try { sileo_icon_shapes_enable({ effect: 'cylinder' }); } catch(e) {} }
  log('Cylinder-style effect requested');
  globalThis.on_cleanup = () => { try { if (typeof sileo_icon_shapes_disable === 'function') sileo_icon_shapes_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "ios15animations", name: "iOS 15 Animations", summary: "Анимации открытия/закрытия приложений как iOS 15", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.ios15animations", name: "iOS 15 App Animations", version: "1.0.0", author: "larapizdaios",
            summary: "iOS 15 style app open/close animations (Sileo-lite bridge template)",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  const fn = globalThis.sileo_app_animations_enable || globalThis.sileo_springboard_animations_enable;
  if (typeof fn === 'function') fn({ style: 'ios15', open: true, close: true, speed: 1.0 });
  else log('Animation bridge not available on this runtime');
  globalThis.on_cleanup = () => { try { const off = globalThis.sileo_app_animations_disable || globalThis.sileo_springboard_animations_disable; if (typeof off==='function') off(); } catch(e) {} };
})();
"""
        )),
        .init(id: "snow", name: "Snow", summary: "Снег на экране (SpringBoard)", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.snow", name: "Snow", version: "1.0.0", author: "larapizdaios",
            summary: "Snow overlay effect",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_snow_enable === 'function') sileo_snow_enable({ density: 1.0 });
  else log('sileo_snow_enable not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_snow_disable === 'function') sileo_snow_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "gravity", name: "Gravity", summary: "Иконки падают с физикой", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.gravity", name: "Gravity", version: "1.0.0", author: "larapizdaios",
            summary: "Gravity icons effect",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_gravity_enable === 'function') sileo_gravity_enable({ mode: 'tilt', strength: 1.0, bounce: 0.35 });
  else log('sileo_gravity_enable not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_gravity_disable === 'function') sileo_gravity_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "gravity_shake", name: "Gravity Shake Toggle", summary: "Встряхнул — вкл/выкл Gravity (шаблон)", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.gravityshake", name: "Gravity Shake Toggle", version: "1.0.0", author: "larapizdaios",
            summary: "Shake phone to toggle gravity effect (runtime dependent)",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  let on = false;
  function enable(){ if (typeof sileo_gravity_enable==='function') sileo_gravity_enable({mode:'shake',strength:1.0,bounce:0.35}); on=true; log('Gravity ON'); }
  function disable(){ if (typeof sileo_gravity_disable==='function') sileo_gravity_disable(); on=false; log('Gravity OFF'); }
  globalThis.on_shake = () => { if (on) disable(); else enable(); };
  enable();
  globalThis.on_cleanup = () => { try { disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "iconorbit", name: "Floating Icon", summary: "Плавающая иконка/орбита", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.iconorbit", name: "Floating Icon", version: "1.0.0", author: "larapizdaios",
            summary: "Floating/orbit icon effect",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_icon_orbit_enable === 'function') sileo_icon_orbit_enable({ enabled: true });
  else log('sileo_icon_orbit_enable not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_icon_orbit_disable === 'function') sileo_icon_orbit_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "iconshape", name: "Icon Shapes", summary: "Смена формы иконок", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.iconshapes", name: "Icon Shapes", version: "1.0.0", author: "larapizdaios",
            summary: "Custom icon shapes",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_icon_shapes_enable === 'function') sileo_icon_shapes_enable({ shape: 'circle' });
  else log('sileo_icon_shapes_enable not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_icon_shapes_disable === 'function') sileo_icon_shapes_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "iconshape_square", name: "Square Icons", summary: "Квадратные иконки (форма)", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.iconsquare", name: "Square Icons", version: "1.0.0", author: "larapizdaios",
            summary: "Square icon shape preset",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_icon_shapes_enable === 'function') sileo_icon_shapes_enable({ shape: 'square' });
  else log('sileo_icon_shapes_enable not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_icon_shapes_disable === 'function') sileo_icon_shapes_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "statusclock", name: "Status Bar Clock", summary: "Формат часов в статус-баре", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.statusclock", name: "Status Bar Clock", version: "1.0.0", author: "larapizdaios",
            summary: "Custom status bar clock format",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_status_clock_enable === 'function') sileo_status_clock_enable({ format: 'HH:mm:ss', enabled: true });
  else log('sileo_status_clock_enable not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_status_clock_disable === 'function') sileo_status_clock_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "statuscolor", name: "Status Bar Colors", summary: "Цвета статус-бара", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.statusbarcolors", name: "Status Bar Colors", version: "1.0.0", author: "larapizdaios",
            summary: "Status bar color customization",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_statusbar_colors_enable === 'function') sileo_statusbar_colors_enable({ enabled: true });
  else log('sileo_statusbar_colors_enable not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_statusbar_colors_disable === 'function') sileo_statusbar_colors_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "islandglow", name: "Dynamic Island Glow", summary: "Свечение Dynamic Island", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.islandglow", name: "Dynamic Island Glow", version: "1.0.0", author: "larapizdaios",
            summary: "Dynamic Island glow effect",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_island_glow_enable === 'function') sileo_island_glow_enable({ enabled: true, color: '#7A5CFF' });
  else log('sileo_island_glow_enable not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_island_glow_disable === 'function') sileo_island_glow_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "dockclear", name: "Clear Dock", summary: "Прозрачный док", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.cleardock", name: "Clear Dock", version: "1.0.0", author: "larapizdaios",
            summary: "Clear/transparent dock style",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_dock_enable === 'function') sileo_dock_enable({ style: 'clear' });
  else log('dock bridge not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_dock_disable === 'function') sileo_dock_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "oldsettings", name: "Old Settings (iOS 18 style)", summary: "Шаблон твика для старого стиля Настроек", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.oldsettings", name: "Old Settings iOS 18", version: "1.0.0", author: "larapizdaios",
            summary: "Old Settings style template (Sileo-lite/runtime dependent)",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_settings_style_enable === 'function') sileo_settings_style_enable({ style: 'ios18' });
  else log('Settings style bridge not available on this runtime');
  globalThis.on_cleanup = () => { try { if (typeof sileo_settings_style_disable === 'function') sileo_settings_style_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "settings_tweaks", name: "Settings Tweaks Panel", summary: "Шаблон панели твиков в Настройках", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.settingstweakspanel", name: "Settings Tweaks Panel", version: "1.0.0", author: "larapizdaios",
            summary: "Adds tweaks panel concept (requires compatible runtime/bridge)",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_settings_tweaks_enable === 'function') sileo_settings_tweaks_enable({ enabled: true });
  else log('Settings tweaks panel bridge not available on this runtime');
  globalThis.on_cleanup = () => { try { if (typeof sileo_settings_tweaks_disable === 'function') sileo_settings_tweaks_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "hide_labels", name: "Hide Icon Labels", summary: "Скрыть подписи иконок", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.hidelabels", name: "Hide Icon Labels", version: "1.0.0", author: "larapizdaios",
            summary: "Hide icon labels (bridge/runtime dependent)",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_icon_labels_enable === 'function') sileo_icon_labels_enable({ hidden: true });
  else log('Icon labels bridge not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_icon_labels_disable === 'function') sileo_icon_labels_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "nobadge", name: "No Badges", summary: "Скрыть бейджи уведомлений", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.nobadges", name: "No Badges", version: "1.0.0", author: "larapizdaios",
            summary: "Hide notification badges (bridge/runtime dependent)",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_badges_enable === 'function') sileo_badges_enable({ hidden: true });
  else log('Badges bridge not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_badges_disable === 'function') sileo_badges_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "speed_anim", name: "Fast Animations", summary: "Быстрые анимации интерфейса", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.fastanimations", name: "Fast Animations", version: "1.0.0", author: "larapizdaios",
            summary: "Speed up UI animations",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_animation_speed_enable === 'function') sileo_animation_speed_enable({ speed: 0.6 });
  else log('Animation speed bridge not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_animation_speed_disable === 'function') sileo_animation_speed_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "slowmo_anim", name: "Slow Motion Animations", summary: "Медленные анимации (для красоты)", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.slowanimations", name: "Slow Motion Animations", version: "1.0.0", author: "larapizdaios",
            summary: "Slow down UI animations",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_animation_speed_enable === 'function') sileo_animation_speed_enable({ speed: 1.6 });
  else log('Animation speed bridge not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_animation_speed_disable === 'function') sileo_animation_speed_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "controlcenter_blur", name: "Control Center Blur", summary: "Эффект blur для Control Center", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.ccblur", name: "Control Center Blur", version: "1.0.0", author: "larapizdaios",
            summary: "Control Center blur effect",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_blur_enable === 'function') sileo_blur_enable({ target: 'controlcenter', enabled: true });
  else log('Blur bridge not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_blur_disable === 'function') sileo_blur_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "custom_wallpaper_anim", name: "Wallpaper Animation", summary: "Анимация обоев (шаблон)", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.wallpaperanim", name: "Wallpaper Animation", version: "1.0.0", author: "larapizdaios",
            summary: "Wallpaper animation template",
            activation: "persistent", background: "persist",
            jsCode: """
(() => {
  if (typeof sileo_wallpaper_anim_enable === 'function') sileo_wallpaper_anim_enable({ enabled: true });
  else log('Wallpaper animation bridge not available');
  globalThis.on_cleanup = () => { try { if (typeof sileo_wallpaper_anim_disable === 'function') sileo_wallpaper_anim_disable(); } catch(e) {} };
})();
"""
        )),
        .init(id: "hello", name: "Hello / Test", summary: "Тестовый твик (проверка логов)", draft: LaraDebTweakDraft(
            packageID: "com.larapizdaios.tweak.hello", name: "Hello Test", version: "1.0.0", author: "larapizdaios",
            summary: "Simple test tweak",
            activation: "action", background: "restore",
            jsCode: """
(() => {
  log("Hello from larapizdaiosHotfix2! tweak is alive");
  alert("Tweak works");
})();
"""
        )),
    ]

    static func sanitizeID(_ raw: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789+-.")
        let lower = raw.lowercased()
        let scalars = lower.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        var out = String(scalars)
        while out.contains("--") { out = out.replacingOccurrences(of: "--", with: "-") }
        out = out.trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        return out.isEmpty ? "com.larapizdaios.tweak" : out
    }

    static func build(_ draft: LaraDebTweakDraft) throws -> URL {
        let id = singleLine(sanitizeID(draft.packageID), "Package ID")
        let version = singleLine(draft.version.isEmpty ? "1.0.0" : draft.version, "Version")
        let name = singleLine(draft.name.isEmpty ? id : draft.name, "Name")
        let author = singleLine(draft.author.isEmpty ? "larapizdaios" : draft.author, "Author")
        let summary = singleLine(draft.summary.isEmpty ? name : draft.summary, "Description")
        let section = singleLine(draft.section.isEmpty ? "Tweaks" : draft.section, "Section")
        let activation = draft.activation == "persistent" ? "persistent" : "action"
        let background = draft.background == "persist" ? "persist" : "restore"
        guard !id.isEmpty else { throw BuildError.invalid("Package ID пустой") }

        let manifest: [String: Any] = [
            "schemaVersion": 1,
            "id": id,
            "name": name,
            "version": version,
            "author": author,
            "summary": summary,
            "runtime": "javascript",
            "activation": activation,
            "background": background,
            "entryPoint": "SileoLite/main.js",
            "minIOS": "26.0",
            "architectures": ["iphoneos-arm64", "all"],
            "permissions": ["remote-call", "configuration"],
            "config": []
        ]
        let manifestData = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        let jsData = Data((draft.jsCode.isEmpty ? "(() => { log(\"empty tweak\"); })();\n" : draft.jsCode).utf8)

        let control = [
            "Package: \(id)",
            "Version: \(version)",
            "Architecture: iphoneos-arm64",
            "Name: \(name)",
            "Author: \(author)",
            "Maintainer: \(author)",
            "Description: \(summary)",
            "Section: \(section)",
            ""
        ].joined(separator: "\n")
        let controlData = Data(control.utf8)

        let controlTar = try tar(files: [("control", controlData)])
        let dataTar = try tar(files: [
            ("SileoLite/manifest.json", manifestData),
            ("SileoLite/main.js", jsData)
        ])
        let deb = ar(members: [
            ("debian-binary", Data("2.0\n".utf8)),
            ("control.tar", controlTar),
            ("data.tar", dataTar)
        ])

        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let outDir = docs.appendingPathComponent("ExportedDebs", isDirectory: true)
        try fm.createDirectory(at: outDir, withIntermediateDirectories: true)
        let safeName = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let file = outDir.appendingPathComponent("\(safeName)-\(version).deb")
        try deb.write(to: file, options: .atomic)
        return file
    }

    static func exportedDebs() -> [URL] {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("ExportedDebs", isDirectory: true)
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        return files.filter { $0.pathExtension.lowercased() == "deb" }.sorted { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }
    }

    static func importDeb(from src: URL) throws -> URL {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("ImportedDebs", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(src.lastPathComponent)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        #if os(iOS) || os(macOS)
        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }
        #endif
        try fm.copyItem(at: src, to: dest)
        return dest
    }

    static func importedDebs() -> [URL] {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("ImportedDebs", isDirectory: true)
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        return files.filter { $0.pathExtension.lowercased() == "deb" }.sorted { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }
    }

    static func deleteDeb(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    private static func singleLine(_ value: String, _ label: String) -> String {
        return value.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - TAR (ustar)
    private static func tar(files: [(String, Data)]) throws -> Data {
        var out = Data()
        for (name, data) in files {
            out.append(try tarHeader(name: name, size: data.count, type: "0"))
            out.append(data)
            out.append(Data(count: pad512(data.count)))
        }
        out.append(Data(count: 1024)) // end of archive
        return out
    }

    private static func pad512(_ n: Int) -> Int {
        let r = n % 512
        return r == 0 ? 0 : (512 - r)
    }

    private static func tarHeader(name: String, size: Int, type: Character) throws -> Data {
        var block = [UInt8](repeating: 0, count: 512)
        func write(_ str: String, at: Int, len: Int) {
            let bytes = Array(str.utf8.prefix(len))
            for i in 0..<bytes.count { block[at + i] = bytes[i] }
        }
        func writeOct(_ value: Int, at: Int, len: Int) {
            let s = String(value, radix: 8)
            let padded = String(repeating: "0", count: max(0, len - 1 - s.count)) + s
            write(padded, at: at, len: len - 1)
            block[at + len - 1] = 0
        }
        let nameBytes = Array(name.utf8)
        guard nameBytes.count <= 100 else { throw BuildError.invalid("Имя файла слишком длинное: \(name)") }
        for i in 0..<nameBytes.count { block[i] = nameBytes[i] }
        writeOct(0o644, at: 100, len: 8)
        writeOct(0, at: 108, len: 8)
        writeOct(0, at: 116, len: 8)
        writeOct(size, at: 124, len: 12)
        writeOct(0, at: 136, len: 12)
        for i in 148..<156 { block[i] = 32 }
        block[156] = type.asciiValue ?? 48
        write("ustar", at: 257, len: 5)
        block[262] = 0
        write("00", at: 263, len: 2)
        write("root", at: 265, len: 32)
        write("wheel", at: 297, len: 32)
        var sum = 0
        for b in block { sum += Int(b) }
        let c = String(sum, radix: 8)
        let padded = String(repeating: "0", count: max(0, 6 - c.count)) + c + "\0 "
        let cbytes = Array(padded.utf8)
        for i in 0..<min(cbytes.count, 8) { block[148 + i] = cbytes[i] }
        return Data(block)
    }

    // MARK: - AR
    private static func ar(members: [(String, Data)]) -> Data {
        var out = Data("!<arch>\n".utf8)
        for (name, data) in members {
            var header = ""
            header += name.padding(toLength: 16, withPad: " ", startingAt: 0)
            header += "0".padding(toLength: 12, withPad: " ", startingAt: 0)
            header += "0".padding(toLength: 6, withPad: " ", startingAt: 0)
            header += "0".padding(toLength: 6, withPad: " ", startingAt: 0)
            header += "100644".padding(toLength: 8, withPad: " ", startingAt: 0)
            header += String(data.count).padding(toLength: 10, withPad: " ", startingAt: 0)
            header += "`\n"
            out.append(Data(header.utf8))
            out.append(data)
            if data.count % 2 == 1 { out.append(0x0A) }
        }
        return out
    }
}
