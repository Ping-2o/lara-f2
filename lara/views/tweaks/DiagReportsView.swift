import SwiftUI

struct DiagReportsView: View {
    @ObservedObject private var mgr = laramgr.shared
    @State private var working = false
    @State private var status: String?

    var body: some View {
        List {
            Section("Status") {
                Text(mgr.sbxready
                     ? "Ready. Diagnostic Reports cleanup uses the active sandbox escape."
                     : "Run the exploit and escape the sandbox first.")
                    .foregroundColor(.secondary)
                if let status, !status.isEmpty {
                    Text(status)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }

            Section {
                Button {
                    clear()
                } label: {
                    if working {
                        HStack {
                            Text("Clearing…")
                            Spacer()
                            ProgressView()
                        }
                    } else {
                        Text("Clear Diagnostic Reports")
                    }
                }
                .disabled(working || !mgr.sbxready)
            } footer: {
                Text("Empties the system DiagnosticReports folders used by Settings → Privacy & Security → Analytics & Improvements → Analytics Logs. The folders themselves are kept and their ownership and modes are restored.")
            }
        }
        .navigationTitle("Diagnostic Reports")
    }

    private func clear() {
        guard !working else { return }
        working = true
        status = nil
        DispatchQueue.global(qos: .userInitiated).async {
            var removed: UInt64 = 0
            var failed: UInt64 = 0
            let ok = diagnostic_reports_clear(&removed, &failed)
            DispatchQueue.main.async {
                working = false
                if ok {
                    status = "Removed \(removed) item\(removed == 1 ? "" : "s")."
                } else {
                    status = "Cleanup failed (removed \(removed), failed \(failed)). Check logs."
                }
            }
        }
    }
}
