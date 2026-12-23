import Foundation
import os
import SwiftData

/// Card and step ids for the watch: a row's `PersistentIdentifier` as JSON, then base64.
/// Sorted keys, so the same row always gives the same string.
enum WatchIDs {
    private static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "watch")

    static func string(for id: PersistentIdentifier) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        do {
            return try encoder.encode(id).base64EncodedString()
        } catch {
            logger.error("Failed to encode a watch id: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// True for the id of a row inserted but not saved yet: it has no store.
    static func isTemporary(_ id: PersistentIdentifier) -> Bool {
        id.storeIdentifier == nil
    }

    static func identifier(from string: String) -> PersistentIdentifier? {
        guard let data = Data(base64Encoded: string) else { return nil }
        return try? JSONDecoder().decode(PersistentIdentifier.self, from: data)
    }
}
