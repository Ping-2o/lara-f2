import Foundation

/// Owns the two progress jobs, not the native operation. Work creation and timing are injected.
@MainActor
struct EagleAuraStudioProgressSchedule<Work> {
    private let softProgressWork: Work
    private let hardDeadlineWork: Work
    private let cancel: (Work) -> Void

    static func start(
        progress: EagleAuraStudioStepProgress,
        makeWork: (@escaping @MainActor () -> Void) -> Work,
        scheduleAfter: (Int, Work) -> Void,
        cancel: @escaping (Work) -> Void
    ) -> Self {
        let softProgressWork = makeWork {
            progress.reportProgress()
        }
        scheduleAfter(20, softProgressWork)

        // Eagle's hard deadline was 60 seconds on its DarkSword RemoteCall
        // transport (device evidence: a healthy Island call could take ~17s).
        // lara-f2's Terminus-style session over ANE F2 kernel R/W does more
        // work per remote message, so the circuit breaker is wider here.
        // Each individual remote call is still bounded by its own 10-second
        // transport timeout, and the in-flight result is always consumed.
        let hardDeadlineWork = makeWork {
            progress.deadlineReached()
        }
        scheduleAfter(240, hardDeadlineWork)
        return Self(
            softProgressWork: softProgressWork,
            hardDeadlineWork: hardDeadlineWork,
            cancel: cancel
        )
    }

    func cancelSoftProgress() {
        cancel(softProgressWork)
    }

    func cancelHardDeadline() {
        cancel(hardDeadlineWork)
    }
}
