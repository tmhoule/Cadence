import SwiftUI

/// A chronological log of every reset that has been performed, newest first.
struct HistoryView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme

    private struct Entry: Identifiable {
        let id = UUID()
        let countdownName: String
        let performedAt: Date
        let resetTo: Date
        let previousExpiration: Date?
    }

    private var entries: [Entry] {
        var result: [Entry] = []
        for countdown in model.document.countdowns {
            for reset in countdown.history {
                result.append(
                    Entry(countdownName: countdown.name,
                          performedAt: reset.performedAt,
                          resetTo: reset.resetTo,
                          previousExpiration: reset.previousExpiration)
                )
            }
        }
        return result.sorted { $0.performedAt > $1.performedAt }
    }

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .background(Theme.background(scheme).ignoresSafeArea())
            .navigationTitle("History")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 40))
                .foregroundStyle(Theme.textSecondary(scheme))
            Text("No history yet")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary(scheme))
            Text("When you reset a countdown, it shows up here.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary(scheme))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 50)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(entry.countdownName)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary(scheme))
                            Spacer()
                        }
                        Text("Reset to \(entry.resetTo.shortText)")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(Theme.textSecondary(scheme))
                        if let previous = entry.previousExpiration {
                            Text("Previous expiry: \(previous.shortText)")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(Theme.textSecondary(scheme))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Theme.chip(scheme))
                    )
                }
            }
            .padding()
        }
    }
}