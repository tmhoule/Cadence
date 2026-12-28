import SwiftUI

/// A single dashboard card: category, title, gauge readout, and a reset button,
/// matching the reference layout.
struct CountdownCard: View {
    let countdown: Countdown
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var showingResetConfirmation = false

    private var snapshot: CycleSnapshot {
        CountdownMath.snapshot(for: countdown, now: .now, calendar: .current)
    }

    private var accent: Color {
        if let hex = countdown.accent, !hex.isEmpty {
            return Color(hex: hex)
        }
        return StatusColor.tone(snapshot.tone)
    }

    var body: some View {
        VStack(spacing: 10) {
            Text(countdown.categoryName(model: model) ?? "General")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary(scheme))
                .lineLimit(1)

            Text(countdown.name)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary(scheme))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            if countdown.isPaused {
                pausedReadout
            } else {
                GaugeReadout(snapshot: snapshot, size: 108, showsLabel: true)
                    .padding(.vertical, 2)
            }

            resetButton
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 210)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(countdown.isPaused ? Theme.chip(scheme) : Theme.card(scheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(borderColor, lineWidth: borderWidth)
        )
        .sheet(isPresented: $showingResetConfirmation) {
            ResetSheet(countdown: countdown)
        }
    }

    private var pausedReadout: some View {
        VStack(spacing: 8) {
            Image(systemName: "pause.circle.fill")
                .font(.system(size: 42))
            Text("Paused")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(Theme.textSecondary(scheme))
        .frame(width: 108, height: 108)
    }

    /// A card-level urgency cue that remains visible even when the gauge is
    /// small or partly obscured. At exactly 5%, red takes precedence.
    private var borderColor: Color {
        if countdown.isPaused || snapshot.expired {
            return Theme.textSecondary(scheme).opacity(0.5)
        }
        if snapshot.fraction <= 0.05 {
            return StatusColor.red
        }
        if snapshot.fraction <= 0.10 {
            return StatusColor.yellow
        }
        return Theme.stroke(scheme)
    }

    private var borderWidth: CGFloat {
        (countdown.isPaused || snapshot.expired || snapshot.fraction <= 0.10) ? 4 : 1
    }

    private var resetButton: some View {
        Button {
            showingResetConfirmation = true
        } label: {
            Text("Reset")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary(scheme))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.chip(scheme))
                )
        }
        .buttonStyle(.plain)
    }
}

extension Countdown {
    @MainActor
    func categoryName(model: AppModel) -> String? {
        guard let categoryID else { return nil }
        return model.category(for: categoryID)?.name
    }
}
