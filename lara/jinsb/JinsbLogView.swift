//
//  JinsbLogView.swift
//  lara-f2
//
//  Bridge log and JavaScript console for the vendored jinsb runtime.
//

import SwiftUI

struct JinsbLogView: View {
    @State private var text = ""
    @State private var crashWho = ""
    @State private var crashWhat = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if !crashWho.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Label("SpringBoard ended during a tweak call", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                        Text("\(crashWho) was calling \(crashWhat.isEmpty ? "?" : crashWhat). That tweak may be the cause.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                Text(text.isEmpty ? "No log output yet." : text)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(text.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .padding(12)
        }
        .navigationTitle("Jinsb Log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                ShareLink(item: text) {
                    Image(systemName: "square.and.arrow.up")
                }
                .disabled(text.isEmpty)
                Button(role: .destructive) {
                    jinsb_log_clear()
                    reload()
                } label: {
                    Image(systemName: "trash")
                }
            }
        }
        .onAppear {
            jinsb_prepare_last_call()
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: .JinsbLogDidChange)) { _ in
            reload()
        }
    }

    private func reload() {
        var all = jinsb_log_text()
        if all.count > 60000 {
            all = String(all.suffix(60000))
        }
        text = all
        crashWho = jinsb_last_crash_who() ?? ""
        crashWhat = jinsb_last_crash_what() ?? ""
    }
}

struct JinsbConsoleView: View {
    @State private var code = ""
    @State private var output = ""
    @State private var running = false

    var body: some View {
        List {
            Section {
                TextEditor(text: $code)
                    .font(.system(size: 13, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .frame(minHeight: 190)
            } header: {
                HeaderLabel(text: "JavaScript", icon: "chevron.left.forwardslash.chevron.right")
            } footer: {
                Text("Runs in jinsb's own script context after Inject. The prelude provides cls, hook, always, filter, views, after, every, pref, setPref, onPrefs, onSwitch, whenGone, traffic, post, log and device — the same API as jinsb. Prefix a line with @ to evaluate it in the resident engine inside SpringBoard.")
            }

            Section {
                Button {
                    run()
                } label: {
                    HStack {
                        Label(running ? "Running…" : "Run", systemImage: "play.fill")
                        Spacer()
                        if running { ProgressView() }
                    }
                }
                .disabled(running || code.isEmpty || !jinsb_bridge_ready())
            }

            Section {
                Text(output.isEmpty ? "No result yet." : output)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(output.isEmpty ? .secondary : .primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } header: {
                HeaderLabel(text: "Result", icon: "text.alignleft")
            }
        }
        .navigationTitle("Jinsb Console")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func run() {
        running = true
        let snippet = code
        DispatchQueue.global(qos: .userInitiated).async {
            let result = jinsb_eval(snippet)
            DispatchQueue.main.async {
                output = result
                running = false
            }
        }
    }
}
