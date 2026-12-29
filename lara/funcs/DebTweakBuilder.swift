//
//  DebTweakBuilder.swift
//  lara
//
//  Simple local .deb builder for Sileo-lite compatible JavaScript tweaks.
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

enum DebTweakBuilder {
    enum BuildError: LocalizedError {
        case invalid(String)
        var errorDescription: String? {
            switch self { case .invalid(let m): return m }
        }
    }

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
        guard !version.contains("\n") else { throw BuildError.invalid("Version неверный") }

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
            "minIOS": "27.0",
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
        // split long names into prefix/name (simple case: put in name)
        let nameBytes = Array(name.utf8)
        guard nameBytes.count <= 100 else { throw BuildError.invalid("Имя файла слишком длинное: \(name)") }
        for i in 0..<nameBytes.count { block[i] = nameBytes[i] }
        writeOct(0o644, at: 100, len: 8) // mode
        writeOct(0, at: 108, len: 8)     // uid
        writeOct(0, at: 116, len: 8)     // gid
        writeOct(size, at: 124, len: 12) // size
        writeOct(0, at: 136, len: 12)    // mtime
        for i in 148..<156 { block[i] = 32 } // checksum field spaces
        block[156] = UInt8(ascii: String(type).first ?? "0")
        write("ustar", at: 257, len: 5)
        block[262] = 0
        write("00", at: 263, len: 2)
        write("root", at: 265, len: 32)
        write("wheel", at: 297, len: 32)
        // checksum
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
            header += "0".padding(toLength: 12, withPad: " ", startingAt: 0) // mtime
            header += "0".padding(toLength: 6, withPad: " ", startingAt: 0)  // uid
            header += "0".padding(toLength: 6, withPad: " ", startingAt: 0)  // gid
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
