import Foundation

/// Best-effort optional sync of the store document through the iCloud
/// key-value store. The document is chunked because the KV store caps each
/// value at well under the size a large store can reach.
public final class CloudSync {

    private let store: CountdownStore
    private let kv = NSUbiquitousKeyValueStore.default
    private let enabledKey = "cloudSync.enabled"

    private let metaKey = "cc.sync.meta"
    private let chunkPrefix = "cc.sync.chunk."
    private static let chunkSize = 400_000   // characters, safely under the cap

    public init(store: CountdownStore) {
        self.store = store
    }

    public var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "cloudSync.enabled") }
        set {
            UserDefaults.standard.set(newValue, forKey: "cloudSync.enabled")
            if newValue { push() } else { wipe() }
        }
    }

    /// Pushes the current document to the KV store, chunked.
    public func push() {
        guard isEnabled else { return }
        let encoder = JSONEncoder.cadence
        guard let data = try? encoder.encode(store.document),
              let text = String(data: data, encoding: .utf8) else { return }

        // Drop any old chunks first.
        let existing = kv.dictionaryRepresentation.keys.filter { $0.hasPrefix(chunkPrefix) }
        existing.forEach { kv.removeObject(forKey: $0) }

        let chars = Array(text)
        let chunks = stride(from: 0, to: chars.count, by: CloudSync.chunkSize).map { start in
            let end = min(start + CloudSync.chunkSize, chars.count)
            return String(chars[start..<end])
        }
        for (index, chunk) in chunks.enumerated() {
            kv.set(chunk, forKey: chunkPrefix + "\(index)")
        }
        let meta: [String: String] = [
            "count": "\(chunks.count)",
            "updatedAt": ISO8601Format.string(from: .now),
        ]
        if let data = try? JSONEncoder().encode(meta) {
            kv.set(String(data: data, encoding: .utf8) ?? "", forKey: metaKey)
        }
    }

    /// Pulls the remote document if it is newer than the local one.
    /// Returns true if a newer document was adopted.
    @discardableResult
    public func pullIfRemoteNewer() -> Bool {
        guard isEnabled else { return false }
        guard let remoteText = reassemble(),
              let remote = decode(remoteText) else { return false }

        let localStamp = store.document.updatedAt
        let remoteStamp = remote.updatedAt

        guard remoteStamp > localStamp else { return false }
        store.replaceDocument(remote)
        return true
    }

    private func reassemble() -> String? {
        guard let metaText = kv.string(forKey: metaKey),
              let data = metaText.data(using: .utf8),
              let meta = try? JSONDecoder().decode([String: String].self, from: data),
              let countString = meta["count"],
              let expected = Int(countString) else { return nil }

        var text = ""
        for index in 0..<expected {
            guard let chunk = kv.string(forKey: chunkPrefix + "\(index)") else { return nil }
            text += chunk
        }
        return text
    }

    private func decode(_ text: String) -> StoreDocument? {
        guard let data = text.data(using: .utf8) else { return nil }
        return try? JSONDecoder.cadence.decode(StoreDocument.self, from: data)
    }

    private func wipe() {
        let keys = kv.dictionaryRepresentation.keys.filter { $0.hasPrefix(chunkPrefix) || $0 == metaKey }
        keys.forEach { kv.removeObject(forKey: $0) }
    }
}