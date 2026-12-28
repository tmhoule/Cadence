import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme

    @State private var showingImporter = false
    @State private var exportURL: URL?
    @State private var showingShare = false
    @State private var newCategoryName = ""

    var body: some View {
        NavigationStack {
            Form {
                section("Appearance") {
                    Picker("Theme", selection: appearanceBinding) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                section("Categories") {
                    ForEach(model.categories) { category in
                        HStack {
                            Text(category.name)
                            Spacer()
                            Button(role: .destructive) {
                                model.deleteCategory(category.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                        }
                    }
                    HStack {
                        TextField("New category", text: $newCategoryName)
                        Button("Add") {
                            addCategory()
                        }
                        .disabled(newCategoryName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                section("Data") {
                    Button("Export data") {
                        export()
                    }
                    .disabled(model.document.countdowns.isEmpty)

                    Button("Import data") {
                        showingImporter = true
                    }

                    Toggle("iCloud sync", isOn: syncBinding)
                }
            }
            .navigationTitle("Settings")
            .fileImporter(isPresented: $showingImporter,
                          allowedContentTypes: [ImportExport.contentType],
                          onCompletion: import_)
            .sheet(isPresented: $showingShare) {
                if let exportURL {
                    ShareSheet(url: exportURL)
                }
            }
        }
    }

    private var appearanceBinding: Binding<AppearanceMode> {
        Binding(
            get: { model.settings.appearance },
            set: { model.setAppearance($0) }
        )
    }

    private var syncBinding: Binding<Bool> {
        Binding(
            get: { model.sync.isEnabled },
            set: { model.setSync($0) }
        )
    }

    private func addCategory() {
        let name = newCategoryName.trimmingCharacters(in: .whitespaces)
        // “General” is the built-in label for cadences without a category.
        guard !name.isEmpty,
              name.caseInsensitiveCompare("General") != .orderedSame else { return }
        let exists = model.categories.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame }
        if exists { return }

        let category = Category(name: name, symbol: "tag.fill", color: "#4A9FE8")
        model.upsertCategory(category)
        newCategoryName = ""
    }

    private func export() {
        if let url = ImportExport.export(model.document) {
            exportURL = url
            showingShare = true
        }
    }

    private func import_(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            if let doc = ImportExport.importData(from: url) {
                model.replaceDocument(doc, archiveBeforeSync: true)
            }
        case .failure:
            break
        }
    }
}
