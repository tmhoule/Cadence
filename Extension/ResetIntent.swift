import AppIntents
import WidgetKit
import Foundation

/// Resets a countdown to the current moment. Exposed to the system (Siri,
/// Shortcuts, the Action button) and guarded by a confirmation dialog so it
/// can never fire by accident.
struct ResetCountdownIntent: AppIntent {
    static var title: LocalizedStringResource = "Reset Countdown"
    static var description = IntentDescription("Resets a countdown to the current time.")

    @Parameter(title: "Countdown")
    var countdown: CountdownEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Reset \(\.$countdown)")
    }

    init() {}

    init(countdown: CountdownEntity?) {
        self.countdown = countdown
    }

    func perform() async throws -> some IntentResult {
        // Accidental-reset safeguard: the system asks before running.
        let dialog = IntentDialog(
            full: "Reset “\(countdown?.name ?? "this countdown")” to the current time?",
            systemImageName: "arrow.clockwise"
        )
        try await requestConfirmation(
            conditions: [],
            actionName: .continue,
            dialog: dialog
        )

        guard let countdown else {
            return .result()
        }

        applyReset(to: countdown)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }

    /// Mirrors the app's reset: re-anchor the schedule (or re-set its date) to
    /// "now" and resume a paused cadence, since a reset is an explicit restart.
    private func applyReset(to entity: CountdownEntity) {
        let store = CountdownStore()
        store.update(entity.id) { countdown in
            // A reset is an explicit restart, so it also resumes a paused cadence.
            countdown.paused = false
            switch countdown.schedule.mode {
            case .recurring:
                countdown.schedule.anchor = .now
            case .byDate:
                countdown.schedule.byDate = .now
            }
        }
    }
}
