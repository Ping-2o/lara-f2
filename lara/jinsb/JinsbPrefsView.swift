//
//  JinsbPrefsView.swift
//  lara-f2
//
//  Settings UI for a jinsb tweak, built from jinsb's own prefs schema.
//  Reading, defaults and writing all go through jinsb's Prefs.m.
//

import SwiftUI

struct JinsbPrefsView: View {
    let identifier: String
    let title: String

    @State private var rows: [[String: Any]] = []
    @State private var refresh = 0

    init(identifier: String, title: String) {
        self.identifier = identifier
        self.title = title
        _rows = State(initialValue: jinsb_prefs_schema(identifier))
    }

    var body: some View {
        List {
            if rows.isEmpty {
                Text("This tweak has no settings.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    rowView(row)
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Defaults") {
                    jinsb_prefs_reset(identifier)
                    refresh += 1
                }
                .disabled(rows.isEmpty)
            }
        }
        .onAppear {
            rows = jinsb_prefs_schema(identifier)
        }
    }

    private func kind(_ row: [String: Any]) -> Int {
        (row["kind"] as? NSNumber)?.intValue ?? 4
    }

    private func key(_ row: [String: Any]) -> String {
        jinsbString(row["key"])
    }

    private func label(_ row: [String: Any]) -> String {
        jinsbString(row["title"])
    }

    private func double(_ value: Any?, fallback: Double) -> Double {
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String, let d = Double(s) { return d }
        return fallback
    }

    private func string(_ value: Any?) -> String {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return ""
    }

    @ViewBuilder private func rowView(_ row: [String: Any]) -> some View {
        let k = kind(row)
        let key = key(row)
        let title = label(row)
        switch k {
        case 0:
            Toggle(title, isOn: Binding(
                get: {
                    _ = refresh
                    return (jinsb_prefs_get(identifier, key) as? NSNumber)?.boolValue ?? false
                },
                set: { on in
                    jinsb_prefs_set(identifier, key, on)
                    JinsbAppTweaks.shared.prefsChanged(identifier)
                    refresh += 1
                }
            ))
        case 1:
            let lo = double(row["min"], fallback: 0)
            let hi = double(row["max"], fallback: 1)
            let step = max(double(row["step"], fallback: (hi - lo) / 100), 0.0001)
            let value = min(hi, max(lo, double(jinsb_prefs_get(identifier, key), fallback: lo)))
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                    Spacer()
                    Text(String(format: "%.%df", step >= 1 ? 0 : step >= 0.1 ? 1 : 2, value))
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: {
                            _ = refresh
                            let now = min(hi, max(lo, double(jinsb_prefs_get(identifier, key), fallback: lo)))
                            return now
                        },
                        set: { newValue in
                            var v = (newValue / step).rounded() * step
                            v = min(hi, max(lo, v))
                            jinsb_prefs_set(identifier, key, v)
                            JinsbAppTweaks.shared.prefsChanged(identifier)
                            refresh += 1
                        }
                    ),
                    in: lo...hi,
                    step: step
                )
            }
            .padding(.vertical, 2)
        case 2:
            JinsbPrefTextRow(
                identifier: identifier,
                key: key,
                title: title,
                placeholder: string(row["default"]),
                refresh: refresh
            )
        case 3:
            let options = (row["options"] as? [String]) ?? []
            let current = string(jinsb_prefs_get(identifier, key))
            HStack {
                Text(title)
                Spacer()
                Menu {
                    ForEach(options, id: \.self) { option in
                        Button {
                            jinsb_prefs_set(identifier, key, option)
                            JinsbAppTweaks.shared.prefsChanged(identifier)
                            refresh += 1
                        } label: {
                            if option == current {
                                Label(option, systemImage: "checkmark")
                            } else {
                                Text(option)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(current.isEmpty ? (options.first ?? "") : current)
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        default:
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

private struct JinsbPrefTextRow: View {
    let identifier: String
    let key: String
    let title: String
    let placeholder: String
    let refresh: Int

    @State private var text: String = ""
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit { commit() }
                .onDisappear { commit() }
        }
        .onAppear {
            if !loaded {
                loaded = true
                if let s = jinsb_prefs_get(identifier, key) as? String {
                    text = s
                } else if let n = jinsb_prefs_get(identifier, key) as? NSNumber {
                    text = n.stringValue
                } else {
                    text = ""
                }
            }
        }
        .onChange(of: refresh) { _ in
            if let s = jinsb_prefs_get(identifier, key) as? String {
                text = s
            } else if let n = jinsb_prefs_get(identifier, key) as? NSNumber {
                text = n.stringValue
            } else {
                text = ""
            }
        }
    }

    private func commit() {
        let current: String
        if let s = jinsb_prefs_get(identifier, key) as? String {
            current = s
        } else if let n = jinsb_prefs_get(identifier, key) as? NSNumber {
            current = n.stringValue
        } else {
            current = ""
        }
        if text == current { return }
        jinsb_prefs_set(identifier, key, text.isEmpty ? nil : text)
        JinsbAppTweaks.shared.prefsChanged(identifier)
    }
}
