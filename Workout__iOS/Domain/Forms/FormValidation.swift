import Foundation

/// Pure validation shared by every form sheet.
enum FormValidation {
    static let emptyMessage = "Cannot be empty"
    static let positiveMessage = "Must be > 0"

    /// Trimmed name, or nil when empty after trimming whitespace and newlines.
    static func name(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Int > 0 from digits, or nil.
    static func positiveInt(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(trimmed), value > 0 else { return nil }
        return value
    }
}
