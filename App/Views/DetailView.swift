import SwiftUI

/// Full detail for one countdown: readout, reset controls, history, and
/// delete / pin actions.
struct DetailView: View {
    let countdownID: UUID
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var showingReset = false
    @State private var showingEditor = false

    private var countdown: Countdown? {
        model.document.countdowns.first { $0.id == countdownID }
    }

    private var snapshot: CycleSnapshot {
        CountdownMath.snapshot(for: countdown ?? fallback, now: .now, calendar: .current)
    }

    private var fallback: Countdown {
        Countdown(name: "", symbol: "clock.fill", schedule: .recurring)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let countdown {
                    VStack(spacing: 18) {
                        GaugeReadout(snapshot: CountdownMath.snapshot(for: countdown, now: .now, calendar: .current),
                                      size: 150, showsLabel: true)
                            .padding(.top, 8)

                        VStack(spacing: 4) {
                            Text(countdown.name)
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary(scheme))
                            if let category = model.category(for: countdown.categoryID) {
                                Text(category.name)
                                    .font(.system(size: 13, design: .rounded))
                                    .foregroundStyle(Theme.textSecondary(scheme))
                            }
                        }

                        actions(countdown)

                        history(countdown)
                    }
                    .padding()
                }
            }
            .background(Theme.background(scheme).ignoresSafeArea())
            .navigationTitle("Details")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingEditor = true
                    } label: {
                        Image(systemName: "pencil")
                    }
                }
            }
            .sheet(isPresented: $showingReset) {
                if let countdown {
                    ResetSheet(countdown: countdown)
                }
            }
            .sheet(isPresented: $showingEditor) {
                if let countdown {
                    EditorView(countdown: countdown)
                }
            }
        }
    }

    private func actions(_ countdown: Countdown) -> some View {
        VStack(spacing: 10) {
            Button {
                showingReset = true
            } label: {
                Label("Reset", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)

            HStack {
                Button {
                    model.setPinned(!countdown.pinned, for: countdown.id)
                } label: {
                    Label(countdown.pinned ? "Unpin" : "Pin",
                          systemImage: countdown.pinned ? "pin.slash" : "pin")
                }

                Spacer()

                Button(role: .destructive) {
                    model.delete(id: countdown.id)
                    dismiss()
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            .font(.system(size: 13, design: .rounded))
        }
    }

    private func history(_ countdown: Countdown) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Reset history")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textSecondary(scheme))

            if countdown.history.isEmpty {
                Text("No resets yet.")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Theme.textSecondary(scheme))
            } else {
                ForEach(countdown.history.prefix(10)) { entry in
                    HStack {
                        Text(entry.performedAt.shortText)
                        Spacer()
                        Text("→ \(entry.resetTo.shortText)")
                    }
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Theme.textPrimary(scheme))
                }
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

private let shortDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter
}()

extension Date {
    var shortText: String { shortDateFormatter.string(from: self) }
}
