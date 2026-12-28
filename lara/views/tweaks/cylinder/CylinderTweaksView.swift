//
//  CylinderTweaksView.swift
//  lara-f2 — Cylinder port hub (MIT, ryannair05/Cylinder-Reborn)
//
//  Cylinder animates Home Screen icons on page swipe using Lua scripts in
//  /Library/Cylinder. This port includes the embedded Lua 5.5 runtime, the
//  bundled script catalog, effect/formula selection and an in-app page
//  preview. Full SpringBoard per-frame hooking is not possible with lara's
//  current RemoteCall-only primitives; see SpringBoard Apply & Hooks.
//

import SwiftUI

struct CylinderTweaksView: View {
    @ObservedObject var mgr: laramgr
    @StateObject private var prefs = CylinderPrefs()
    @StateObject private var catalog = CylinderCatalogModel()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 8) {
                        Image(systemName: "flask.fill")
                            .foregroundColor(.orange)
                        Text(L("EXPERIMENTAL"))
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.12))
                            .clipShape(Capsule())
                        Spacer()
                    }
                    Text(L("Select effects, then open SpringBoard Apply & Hooks and tap Apply to Home Screen. The effects are baked for your current layout and driven by SpringBoard's own page scroll."))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                Section(header: HeaderLabel(text: "Cylinder", icon: "circle.dashed"),
                        footer: Text("Cylinder-Reborn feature port: Lua-driven icon page-swipe effects. Enabled/randomize/effect/formula settings mirror com.ryannair05.cylinder.")) {
                    Toggle(L("Enable Cylinder"), isOn: $prefs.enabled)
                    Toggle(L("Randomize Effects"), isOn: $prefs.randomized)
                        .disabled(!prefs.enabled)
                    HStack {
                        Text(L("Selected Effects"))
                        Spacer()
                        Text("\(prefs.selected.count)")
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }
                    Text(prefs.selectedSummary)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }

                Section(footer: Text(L("Runs the exploit and connects to SpringBoard first if needed. Use it after changing effects or speed, or after a restart."))) {
                    CylinderReapplyRow(mgr: mgr, enabled: prefs.enabled && !prefs.selected.isEmpty)
                }

                Section(header: HeaderLabel(text: "Page Turn Speed", icon: "speedometer"),
                        footer: Text(L("How fast a page settles after you let go. While your finger is down the effect follows it, so that part does not change. Reapply to use a new speed."))) {
                    HStack {
                        Slider(value: $prefs.turnSpeed, in: 0.5...3, step: 0.25)
                        Text(String(format: "%.2f×", prefs.turnSpeed))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }
                    if prefs.turnSpeed != 1 {
                        Button(L("Reset to Normal")) { prefs.turnSpeed = 1 }
                    }
                }

                Section(header: HeaderLabel(text: "Effects", icon: "sparkles")) {
                    NavigationLink("Effects Library", destination: CylinderEffectsView(mgr: mgr, prefs: prefs, catalog: catalog))
                    NavigationLink("Formulas", destination: CylinderFormulasView(prefs: prefs, catalog: catalog))
                    NavigationLink("Lua Preview", destination: CylinderPreviewView(prefs: prefs, catalog: catalog))
                }

                Section(header: HeaderLabel(text: "SpringBoard", icon: "square.stack.3d.up"),
                        footer: Text("Apply to Home Screen lives here. lara cannot inject code into SpringBoard, so effects are run in lara for your layout and handed over as animations that follow the page scroll. Apply again after changing the layout or a respring.")) {
                    NavigationLink("SpringBoard Apply & Hooks", destination: CylinderSpringBoardView(mgr: mgr, prefs: prefs, catalog: catalog))
                }

                Section(header: HeaderLabel(text: "Bundled Scripts", icon: "doc.text")) {
                    HStack {
                        Text(L("Effects"))
                        Spacer()
                        Text("\(catalog.effects.count)")
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }
                    if catalog.loading {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Loading…").foregroundColor(.secondary)
                        }
                    }
                    if !catalog.status.isEmpty {
                        Text(catalog.status)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    if !catalog.broken.isEmpty {
                        Text("\(catalog.broken.count) script(s) reported errors during validation.")
                            .font(.footnote)
                            .foregroundColor(.orange)
                    }
                }

                Section(header: HeaderLabel(text: "Credits & License", icon: "info.circle")) {
                    Text("Cylinder-Reborn by Ryan Nair (ryannair05), originally Cylinder by Reed Weichler (rweichler), with effects by Beta382, JGTweaks, KnifeOfPi, Qaanol, ViktorX11, cylgom, gertab, r_idn, supermamon and contributors. MIT License.")
                        .font(.footnote)
                    Text("Embedded Lua 5.5.1, Copyright © 1994–2026 Lua.org, PUC-Rio, MIT License.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                    Link("Cylinder-Reborn on GitHub", destination: URL(string: "https://github.com/ryannair05/Cylinder-Reborn")!)
                    Link("Lua", destination: URL(string: "https://www.lua.org")!)
                }
            }
            .navigationTitle("Cylinder")
            .onAppear {
                if catalog.effects.isEmpty && !catalog.loading {
                    catalog.reload()
                }
            }
        }
    }
}

#Preview {
    CylinderTweaksView(mgr: laramgr.shared)
}
