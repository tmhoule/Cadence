import SwiftUI

/// Editor for the warning thresholds of a countdown.
struct ThresholdEditorList: View {
    @Binding var thresholds: [Threshold]
    let maxDays: Int
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach($thresholds) { $threshold in
                ThresholdRow(threshold: $threshold, maxDays: maxDays)
            }

            Button {
                thresholds.append(Threshold(amount: 7, unit: .days, tone: .yellow))
            } label: {
                Label("Add threshold", systemImage: "plus")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
            }
        }
    }
}

private struct ThresholdRow: View {
    @Binding var threshold: Threshold
    let maxDays: Int
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack {
            Stepper(value: $threshold.amount, in: 1...maxDays) {
                Text("\(threshold.amount) \(threshold.unit.label(count: threshold.amount))")
                    .font(.system(size: 13, design: .rounded))
            }

            Picker("Unit", selection: $threshold.unit) {
                ForEach(TimeUnit.allCases, id: \.self) { unit in
                    Text(unit.label).tag(unit)
                }
            }
            .pickerStyle(.menu)

            Picker("Tone", selection: $threshold.tone) {
                ForEach([StatusTone.yellow, .orange, .red], id: \.self) { tone in
                    Text(tone.label).tag(tone)
                }
            }
            .pickerStyle(.menu)
        }
    }
}

extension StatusTone {
    var label: String {
        switch self {
        case .green: return "green"
        case .yellow: return "yellow"
        case .orange: return "orange"
        case .red: return "red"
        }
    }

    var color: Color { StatusColor.tone(self) }
}
