import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// JSON export / import of the whole store document.
public enum ImportExport {

    public static let contentType = UTType(filenameExtension: "json") ?? .json

    public static func export(_ document: StoreDocument) -> URL? {
        let encoder = JSONEncoder.cadence
        guard let data = try? encoder.encode(document) else { return nil }

        let stamp = ISO8601Format.string(from: .now)
            .replacingOccurrences(of: ":", with: "-")

        // Write to a temp location and return the URL for the share sheet.
        let destination = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("Cadence-\(stamp).json")
        do {
            try data.write(to: destination, options: [.atomic])
            return destination
        } catch {
            return nil
        }
    }

    public static func importData(from url: URL) -> StoreDocument? {
        guard url.startAccessingSecurityScopedResource() else { return nil }
        defer { url.stopAccessingSecurityScopedResource() }

        guard let data = try? Data(contentsOf: url),
              var doc = try? JSONDecoder.cadence.decode(StoreDocument.self, from: data) else {
            return nil
        }
        doc.updatedAt = .now
        return doc
    }
}

// MARK: - Share sheet

/// Presents a share sheet for the exported file.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}