import SwiftUI

/// A sheet that resets a countdown, either to "now" or to a chosen date.
///
/// The two paths are laid out as separate, always-visible sections instead of a
/// mode switcher: "reset to now" is a single direct action, and "reset to a
/// date" surfaces the calendar up front so there is no hidden second step.
struct ResetSheet: View {
    let countdown: Countdown
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var date = Date.now
    @State private var remainingAmount = 1

    private var displayedUnit: TimeUnit {
        CountdownMath.snapshot(for: countdown, now: .now, calendar: .current).remaining.primaryUnit
    }

    /// The picker represents time left within this cadence's current cycle, so
    /// it must not offer values beyond that cycle (for example, 1...120 days
    /// for a 120-day cadence).
    private var maximumRemainingAmount: Int {
        let cycleSeconds = CountdownMath.cycleLength(for: countdown, now: .now, calendar: .current)
        let secondsPerUnit: Int
        switch displayedUnit {
        case .minutes: secondsPerUnit = 60
        case .hours: secondsPerUnit = 3_600
        case .days: secondsPerUnit = 86_400
        case .weeks: secondsPerUnit = 604_800
        case .months: secondsPerUnit = 2_592_000
        case .years: secondsPerUnit = 31_536_000
        }
        return max(1, Int(ceil(Double(cycleSeconds) / Double(secondsPerUnit))))
    }

    var body: some View {
        NavigationStack {
            Form {
                section("Reset to now") {
                    Button(action: resetToNow) {
                        Label(countdown.isPaused ? "Resume and restart from right now" : "Restart from right now",
                              systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                section("Reset to a date") {
                    DatePicker("Date and time", selection: $date,
                               displayedComponents: [.date, .hourAndMinute])

                    Button(action: resetToDate) {
                        Text("Reset to selected date")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(isSameAsCurrent)
                }

                section("Reset to time remaining") {
                    HStack(spacing: 0) {
                        Picker("Amount", selection: $remainingAmount) {
                            ForEach(1...maximumRemainingAmount, id: \.self) { amount in
                                Text("\(amount)").tag(amount)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("Time remaining")

                        Text(displayedUnit.label(count: remainingAmount))
                            .font(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 130)

                    Button(action: resetToRemaining) {
                        Text("Reset to \(remainingAmount) \(displayedUnit.label(count: remainingAmount)) remaining")
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(countdown.name)
            .onAppear {
                let current = CountdownMath.snapshot(for: countdown, now: .now, calendar: .current)
                remainingAmount = min(maximumRemainingAmount, max(1, current.remaining.primaryValue))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    /// True when the picked date already matches the countdown's current
    /// expiration, so the confirm button is disabled to avoid a no-op reset.
    private var isSameAsCurrent: Bool {
        let current = model.expiration(for: countdown)
        return abs(current.timeIntervalSince(date)) < 1
    }

    private func resetToNow() {
        model.reset(countdown.id, to: .now)
        dismiss()
    }

    private func resetToDate() {
        model.reset(countdown.id, to: date)
        dismiss()
    }

    private func resetToRemaining() {
        model.reset(countdown.id, withRemaining: remainingAmount, unit: displayedUnit)
        dismiss()
    }
}
