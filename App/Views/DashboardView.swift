import SwiftUI
import WidgetKit

struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var showingNewCadence = false
    @State private var showingSettings = false
    @State private var editingCountdown: Countdown?
    @State private var detailCountdown: Countdown?
    @State private var resettingCountdown: Countdown?
    @State private var isArranging = false
    @State private var arrangeMessage: String?

    private var gridColumns: [GridItem] {
        sizeClass == .regular
            ? [GridItem(.adaptive(minimum: 220), spacing: 16, alignment: .top)]
            : [GridItem(.adaptive(minimum: 150), spacing: 16, alignment: .top)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    controls
                    if model.countdowns.isEmpty {
                        emptyState
                    } else {
                        grid
                    }
                }
                .padding()
            }
            .background(Theme.background(scheme).ignoresSafeArea())
            .sheet(isPresented: $showingNewCadence) {
                EditorView(countdown: nil)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .sheet(item: $editingCountdown) { countdown in
                EditorView(countdown: countdown)
            }
            .alert("Can’t move Cadence", isPresented: Binding(
                get: { arrangeMessage != nil },
                set: { if !$0 { arrangeMessage = nil } }
            )) {
                Button("OK", role: .cancel) { arrangeMessage = nil }
            } message: {
                Text(arrangeMessage ?? "")
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Cadence")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary(scheme))
                Text("Your recurring deadlines, at a glance.")
                    .font(.system(size: 15, design: .rounded))
                    .foregroundStyle(Theme.textSecondary(scheme))
            }

            Spacer()

            headerActions
        }
    }

    /// Header-level actions keep creation and configuration readily accessible
    /// without a persistent tab bar.
    private var headerActions: some View {
        HStack(spacing: 10) {
            Button {
                showingSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary(scheme))
                    .frame(width: 38, height: 38)
                    .background(
                        Circle()
                            .fill(Theme.card(scheme))
                            .overlay(Circle().stroke(Theme.stroke(scheme), lineWidth: 1))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")

            headerAddButton
        }
    }

    private var headerAddButton: some View {
        Button {
            startNew()
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(
                    Circle()
                        .fill(Theme.accent)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("New cadence")
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("Sort", selection: sortBinding) {
                    ForEach(Sorting.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
            } label: {
                chipLabel
            }

            if model.settings.sortMode == .manual {
                Button(isArranging ? "Done" : "Arrange") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isArranging.toggle()
                    }
                }
                .buttonStyle(.bordered)
                .tint(isArranging ? Theme.accent : Theme.textSecondary(scheme))
                .accessibilityHint(isArranging
                    ? "Finish rearranging cadences"
                    : "Rearrange cadence tiles")
            }

            Menu {
                Picker("Category", selection: categoryBinding) {
                    Text("All").tag(UUID?.none)
                    Text("General").tag(Optional(AppModel.generalCategoryFilterID))
                    ForEach(model.categories) { category in
                        Text(category.name).tag(Optional(category.id))
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                    if model.settings.categoryFilter != nil {
                        Text(selectedCategoryFilterName)
                            .lineLimit(1)
                            // Keep the selected name from being momentarily
                            // compressed while the grid refreshes.
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .layoutPriority(1)
            }

            Spacer()
        }
        .font(.system(size: 13, weight: .medium, design: .rounded))
        .foregroundStyle(Theme.textPrimary(scheme))
        .onChange(of: model.settings.sortMode) { _, mode in
            if mode != .manual { isArranging = false }
        }
    }

    private var chipLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: "arrow.up.arrow.down")
            Text(model.settings.sortMode.label)
        }
    }

    private var selectedCategoryFilterName: String {
        guard let filter = model.settings.categoryFilter else { return "All" }
        if filter == AppModel.generalCategoryFilterID { return "General" }
        return model.category(for: filter)?.name ?? "All"
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            Image(systemName: "clock.badge.questionmark")
                .font(.system(size: 44))
                .foregroundStyle(Theme.textSecondary(scheme))
                .padding(.top, 20)

            Text("No countdowns yet")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.textPrimary(scheme))
                .padding(.top, 12)

            Text("Track the deadlines that matter — oil changes, certifications, restocks — and get nudged before they lapse.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textSecondary(scheme))
                .padding(.horizontal, 24)
                .padding(.top, 4)

            primaryAddButton
                .padding(.horizontal, 24)
                .padding(.top, 18)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }

    /// The single most important action on the screen, so it gets a solid,
    /// high-contrast button rather than a bare icon.
    private var primaryAddButton: some View {
        Button {
            startNew()
        } label: {
            Label("New Cadence", systemImage: "plus")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.accent)
                )
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("New cadence")
    }

    private var grid: some View {
        let pinned = model.countdowns.filter { $0.pinned && !$0.isPaused }
        let unpinned = model.countdowns.filter { !$0.pinned || $0.isPaused }

        return VStack(alignment: .leading, spacing: 16) {
            if !pinned.isEmpty {
                sectionHeader("Pinned", systemImage: "pin.fill")
                cadenceGrid(pinned)
            }

            if !unpinned.isEmpty {
                if !pinned.isEmpty {
                    sectionHeader("All Cadences", systemImage: "square.grid.2x2")
                }
                cadenceGrid(unpinned)
            }
        }
        .sheet(item: $detailCountdown) { countdown in
            DetailView(countdownID: countdown.id)
        }
        .sheet(item: $resettingCountdown) { countdown in
            ResetSheet(countdown: countdown)
        }
    }

    private func cadenceGrid(_ countdowns: [Countdown]) -> some View {
        LazyVGrid(columns: gridColumns, alignment: .center, spacing: 16) {
            ForEach(countdowns) { countdown in
                countdownTile(countdown)
            }
            if !isArranging && countdowns.last?.id == model.countdowns.last?.id {
                addButtonCard
            }
        }
    }

    private func sectionHeader(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.textSecondary(scheme))
            .padding(.top, 4)
    }

    @ViewBuilder
    private func countdownTile(_ countdown: Countdown) -> some View {
        if isArranging {
            CountdownCard(countdown: countdown)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.textSecondary(scheme))
                        .padding(10)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Theme.accent.opacity(0.55), lineWidth: 2)
                }
                // Do not supply a custom preview here: drag previews are hosted
                // outside this view's environment, while CountdownCard depends
                // on AppModel from that environment.
                .draggable(countdown.id.uuidString)
                .dropDestination(for: String.self) { identifiers, _ in
                    guard let identifier = identifiers.first,
                          let draggedID = UUID(uuidString: identifier) else { return false }
                    guard let dragged = model.document.countdowns.first(where: { $0.id == draggedID }) else {
                        return false
                    }
                    guard dragged.pinned == countdown.pinned else {
                        arrangeMessage = "Pinned Cadences are always displayed first. Unpin a Cadence before moving it below unpinned items, or pin it before moving it above them."
                        return false
                    }
                    model.moveInManualOrder(draggedID, before: countdown.id)
                    return true
                }
        } else {
            CountdownCard(countdown: countdown)
                .onTapGesture {
                    detailCountdown = countdown
                }
                .contextMenu {
                    cardMenu(for: countdown)
                }
        }
    }

    /// The "create" tile that sits at the end of the grid. It mirrors the real
    /// cards' surface so it reads as part of the system, but its accent "+" and
    /// label make the tap-to-create intent unmistakable.
    @ViewBuilder
    private var addButtonCard: some View {
        if isArranging {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(minHeight: 210)
        } else {
            Button {
                startNew()
            } label: {
            VStack(spacing: 12) {
                Spacer()
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.16))
                        .frame(width: 58, height: 58)
                    Image(systemName: "plus")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                Text("New Cadence")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary(scheme))
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 210)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Theme.card(scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.stroke(scheme), lineWidth: 1)
            )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("New cadence")
        }
    }

    /// Long-press quick actions so reset / adjust don't require opening the
    /// detail sheet first.
    @ViewBuilder
    private func cardMenu(for countdown: Countdown) -> some View {
        Button {
            adjust(countdown)
        } label: {
            Label("Adjust", systemImage: "slider.horizontal.3")
        }

        Button {
            resettingCountdown = countdown
        } label: {
            Label(countdown.isPaused ? "Reset & resume…" : "Reset…",
                  systemImage: "arrow.clockwise")
        }

        Divider()

        Button {
            model.setPinned(!countdown.pinned, for: countdown.id)
        } label: {
            Label(countdown.pinned ? "Unpin" : "Pin",
                  systemImage: countdown.pinned ? "pin.slash" : "pin")
        }

        Button(role: .destructive) {
            model.delete(id: countdown.id)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private func startNew() {
        showingNewCadence = true
    }

    /// Opens the editor pre-filled with an existing countdown.
    private func adjust(_ countdown: Countdown) {
        editingCountdown = countdown
    }

    // MARK: - Bindings

    private var sortBinding: Binding<Sorting> {
        Binding(
            get: { model.settings.sortMode },
            set: { model.setSorting($0) }
        )
    }

    private var categoryBinding: Binding<UUID?> {
        Binding(
            get: { model.settings.categoryFilter },
            set: { model.setCategoryFilter($0) }
        )
    }
}
