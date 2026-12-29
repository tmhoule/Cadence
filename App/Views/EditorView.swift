import SwiftUI

struct EditorView: View {
    var countdown: Countdown?

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var name = ""
    @State private var note = ""
    @State private var symbol = "clock.fill"
    @State private var categoryID: UUID?
    @State private var paused = false
    @State private var autoReset = false
    @State private var scheduleMode = Schedule.Mode.recurring
    @State private var periodAmount = 1
    @State private var periodUnit: TimeUnit = .months
    @State private var byDate = Date.now
    @State private var hasThresholds = true
    @State private var thresholds: [Threshold] = []
    @State private var notifyAtThresholds = true
    @State private var notifyAtExpiration = true
    @State private var soundAtExpiration = true
    @State private var notifyPeriodic = false

    private let maxThresholdDays = 400

    /// A text binding for the period amount. It accepts only digits, keeps the
    /// value inside the supported range, and shows an empty field while the
    /// user is mid-edit (before any digit is entered).
    private var amountBinding: Binding<String> {
        Binding(
            get: { periodAmount == 0 ? "" : String(periodAmount) },
            set: { newValue in
                let digits = newValue.filter(\.isNumber)
                periodAmount = digits.isEmpty ? 0 : min(Int(digits) ?? 1, maxThresholdDays)
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                if countdown == nil {
                    section("Start from") {
                        Menu {
                            ForEach(TemplateLibrary.all) { template in
                                Button(template.name) { apply(template) }
                            }
                        } label: {
                            HStack {
                                Label("Choose a template", systemImage: "square.grid.2x2")
                                Spacer()
                            }
                        }
                    }
                }

                section("Identity") {
                    TextField("Name", text: $name)
                    TextField("Note", text: $note)
                }

                section("Presentation") {
                    Picker("Category", selection: $categoryID) {
                        Text("None").tag(UUID?.none)
                        ForEach(model.categories) { category in
                            Text(category.name).tag(Optional(category.id))
                        }
                    }
                }

                if countdown != nil {
                    section("Status") {
                        Toggle("Paused", isOn: $paused)
                        Toggle("Auto-reset", isOn: $autoReset)
                    }
                }

                section("Cadence") {
                    Picker("Mode", selection: $scheduleMode) {
                        ForEach([Schedule.Mode.recurring, .byDate], id: \.self) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    if scheduleMode == .recurring {
                        HStack(spacing: 12) {
                            TextField("Amount", text: amountBinding)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.center)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .frame(width: 76)

                            Picker("Unit", selection: $periodUnit) {
                                ForEach(TimeUnit.allCases, id: \.self) { unit in
                                    Text(unit.label).tag(unit)
                                }
                            }
                            .pickerStyle(.menu)
                        }
                    } else {
                        DatePicker("Next due", selection: $byDate, in: Date.now...)
                    }
                }

                section("Alerts") {
                    ThresholdEditorList(thresholds: $thresholds, maxDays: maxThresholdDays)

                    Toggle("Honor thresholds", isOn: $hasThresholds)
                }

                section("At Expiry") {
                    Toggle("Alert", isOn: $notifyAtExpiration)
                    Toggle("Sound", isOn: $soundAtExpiration)
                        .disabled(!notifyAtExpiration)
                    Toggle("Periodic reminder", isOn: $notifyPeriodic)
                }
            }
            .navigationTitle(countdown == nil ? "New Cadence" : "Edit Cadence")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    /// Pre-fills the editor from a template (new countdowns only).
    private func apply(_ template: CountdownTemplate) {
        name = template.name
        note = template.subtitle
        symbol = template.symbol
        periodAmount = template.period.amount
        periodUnit = template.period.unit
        scheduleMode = .recurring
        thresholds = template.thresholds
        hasThresholds = !template.thresholds.isEmpty
    }

    private func load() {
        guard let countdown else { return }
        name = countdown.name
        note = countdown.note
        symbol = countdown.symbol
        categoryID = countdown.categoryID
        paused = countdown.isPaused
        autoReset = countdown.isAutoResetEnabled
        scheduleMode = countdown.schedule.mode
        periodAmount = countdown.schedule.period.amount
        periodUnit = countdown.schedule.period.unit
        if let date = countdown.schedule.byDate { byDate = date }
        hasThresholds = !countdown.thresholds.isEmpty
        thresholds = countdown.thresholds
        notifyAtThresholds = countdown.notify.atThresholds
        notifyAtExpiration = countdown.notify.atExpiration
        soundAtExpiration = countdown.notify.playsSoundAtExpiration
        notifyPeriodic = countdown.notify.periodicAfterExpiration
    }

    private func save() {
        var countdown = countdown ?? Countdown(
            name: name,
            note: note,
            symbol: symbol,
            accent: nil,
            schedule: .recurring,
            categoryID: categoryID,
            thresholds: [],
            notify: NotifyPrefs()
        )

        countdown.name = name
        countdown.note = note
        countdown.symbol = symbol
        countdown.categoryID = categoryID
        countdown.paused = paused

        // Keep the existing anchor when editing. Reconstructing Schedule here
        // previously used Date.now as its default anchor, restarting every
        // recurring cadence after an unrelated edit (such as its name).
        var schedule = countdown.schedule
        schedule.mode = scheduleMode
        if scheduleMode == .recurring {
            schedule.period = Period(amount: periodAmount, unit: periodUnit)
            schedule.byDate = nil
        } else {
            schedule.byDate = byDate
        }

        // If Auto-reset is turned off mid-cycle, preserve the cycle currently
        // shown to the user. Without this normalization, reverting to the
        // original anchor could make the cadence appear immediately overdue.
        if countdown.isAutoResetEnabled && !autoReset && scheduleMode == .recurring {
            schedule.anchor = CountdownMath.cycleStart(for: countdown, now: .now, calendar: .current)
        }
        countdown.schedule = schedule
        countdown.autoReset = autoReset

        countdown.thresholds = hasThresholds ? thresholds : []
        var notify = NotifyPrefs()
        notify.atThresholds = hasThresholds && notifyAtThresholds
        notify.atExpiration = notifyAtExpiration
        notify.soundAtExpiration = soundAtExpiration
        notify.periodicAfterExpiration = notifyPeriodic
        countdown.notify = notify

        model.upsert(countdown)
        dismiss()
    }
}

extension TimeUnit {
    var label: String {
        switch self {
        case .minutes: return "minutes"
        case .hours: return "hours"
        case .days: return "days"
        case .weeks: return "weeks"
        case .months: return "months"
        case .years: return "years"
        }
    }

    var singularLabel: String {
        switch self {
        case .minutes: return "minute"
        case .hours: return "hour"
        case .days: return "day"
        case .weeks: return "week"
        case .months: return "month"
        case .years: return "year"
        }
    }

    func label(count: Int) -> String {
        count == 1 ? singularLabel : label
    }
}

extension Schedule.Mode {
    var title: String {
        switch self {
        case .recurring: return "Recurring"
        case .byDate: return "On a date"
        }
    }
}
