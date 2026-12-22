//
//  RecordsRepository.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 14.12.2025.
//

import Foundation
import SwiftData

@MainActor
final class RecordsRepository {
    private var internalContext: ModelContext

    var context: ModelContext { internalContext }

    init(context: ModelContext) {
        self.internalContext = context
    }

    func updateContext(_ newContext: ModelContext) {
        self.internalContext = newContext
    }

    func addRecord(_ record: RecordModel) async throws {
        self.internalContext.insert(record)
        try self.internalContext.save()
    }

    /// Synchronous insert, for callers that must see the row before they return.
    func insertRecord(_ record: RecordModel) throws {
        internalContext.insert(record)
        try internalContext.save()
    }

    /// Synchronous delete, the counterpart of `insertRecord`.
    func removeRecord(_ record: RecordModel) throws {
        internalContext.delete(record)
        try internalContext.save()
    }

    func recordCount() throws -> Int {
        try internalContext.fetchCount(FetchDescriptor<RecordModel>())
    }

    func record(id: PersistentIdentifier) throws -> RecordModel? {
        try internalContext.fetch(FetchDescriptor<RecordModel>())
            .first { $0.persistentModelID == id }
    }

    func deleteRecord(_ record: RecordModel) async throws {
        self.internalContext.delete(record)
        try self.internalContext.save()
    }

    func getRecordByExercise(
        _ exercise: String,
        unit: RecordUnit
    ) -> RecordModel? {
        do {
            let descriptor = FetchDescriptor<RecordModel>(
                sortBy: [SortDescriptor(\.count, order: .reverse)]
            )

            let normalizedExercise = normalizeExerciseName(exercise)

            return try internalContext.fetch(descriptor).first {
                normalizeExerciseName($0.exercise) == normalizedExercise
                    && $0.unit == unit
            }
        } catch {
            return nil
        }
    }

    func save() async throws {
        try internalContext.save()
    }

    private func normalizeExerciseName(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
