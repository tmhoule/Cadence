import SwiftUI

/// Compact row used by the list layout and the detail navigation.
struct CountdownListRow: View {
    let countdown: Countdown
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme

    private var snapshot: CycleSnapshot {
        CountdownMath.snapshot(for: countdown, now: .now, calendar: .current)
    }

    var body: some View {
        HStack(spacing: 12) {
            GaugeReadout(snapshot: snapshot, size: 44, showsLabel: false)

            VStack(alignment: .leading, spacing: 2) {
                Text(countdown.name)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary(scheme))
                    .lineLimit(1)

                Text(countdown.isPaused ? "Paused" : snapshot.unitText)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(color)
            }

            Spacer()

            if countdown.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textSecondary(scheme))
                    .accessibilityLabel("Pinned")
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private var color: Color {
        if let hex = countdown.accent, !hex.isEmpty {
            return Color(hex: hex)
        }
        return countdown.isPaused ? Theme.textSecondary(scheme) : StatusColor.tone(snapshot.tone)
    }
}
