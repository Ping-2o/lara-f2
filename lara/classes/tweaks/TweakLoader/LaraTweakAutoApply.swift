import Combine
import Foundation
import TweakCore

/// Keeps the Tweak Loader's saved device configuration alive across respring
/// and reboot as far as a data-only (non-persistent) toolbox can.
///
/// Preference-backed tweaks survive because they are written to plists and
/// cfprefsd is flushed/killed after every write. Runtime visual effects
/// (Home scale/columns/labels, Snow, IconBounce, Cylinder, Gravity, themes)
/// live inside SpringBoard's process memory and are necessarily lost when
/// SpringBoard restarts. Once the user re-runs the exploit and reconnects
/// SpringBoard RemoteCall, this coordinator detects the new SpringBoard PID
/// and re-applies the saved configuration automatically, without touching
/// the user's toggles or drafts.
@MainActor
final class LaraTweakAutoApply {
    static let shared = LaraTweakAutoApply()

    private let mgr = laramgr.shared
    private var bag = Set<AnyCancellable>()
    private var session: TweakCore.LoaderSession?
    private var lastAppliedPID: pid_t?
    private var reapplyInFlight = false
    private var started = false

    private var directory: URL {
        URL.applicationSupportDirectory.appendingPathComponent("TweakLoader", isDirectory: true)
    }

    func start() {
        guard !started else { return }
        started = true
        mgr.$rcready
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] ready in
                guard ready else { return }
                // Let RemoteCall settle and avoid racing the first UI update.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    self?.autoReapplyIfNeeded()
                }
            }
            .store(in: &bag)
    }

    /// Shared with LaraLoaderScreen so the UI and the automatic restore use
    /// the same host/session and cannot clobber each other's state.
    func sharedSession() throws -> TweakCore.LoaderSession {
        if let session { return session }
        let created = try TweakCore.LoaderSession(
            host: LaraTweakHost(runner: LaraSpringBoard(mgr: mgr)),
            directory: directory
        )
        session = created
        return created
    }

    private func autoReapplyIfNeeded(attempt: Int = 0) {
        guard !reapplyInFlight,
              mgr.rcready,
              let proc = mgr.sbProc,
              !proc.isBroken,
              proc.isTargetAlive else { return }
        let pid = proc.pid
        // Same SpringBoard process: effects from a previous apply are still
        // in memory (for example after the app was backgrounded and resumed).
        if let lastAppliedPID, lastAppliedPID == pid { return }

        do {
            let session = try sharedSession()
            guard let host = session.host as? LaraTweakHost, host.hasManagedTweaks else {
                lastAppliedPID = pid
                return
            }
            reapplyInFlight = true
            Task { @MainActor [weak self] in
                defer { self?.reapplyInFlight = false }
                do {
                    try await session.reapply()
                    guard let self, self.mgr.rcready, self.mgr.sbProc?.pid == pid else { return }
                    self.lastAppliedPID = pid
                    self.mgr.logmsg("[TweakLoader] auto-reapplied saved tweaks for SpringBoard pid \(pid)")
                } catch {
                    guard let self else { return }
                    self.mgr.logmsg("[TweakLoader] auto-reapply failed: \(error.localizedDescription)")
                    if attempt < 2 {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                            self?.autoReapplyIfNeeded(attempt: attempt + 1)
                        }
                    }
                }
            }
        } catch {
            mgr.logmsg("[TweakLoader] auto-reapply session unavailable: \(error.localizedDescription)")
        }
    }
}
