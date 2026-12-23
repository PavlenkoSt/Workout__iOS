//
//  StoreMerger.swift
//  Workout__iOS
//

import Foundation
import SwiftData

struct MergeReport: Equatable {
    var mergedDays = 0
    var mergedRecords = 0
    var removedSetLogs = 0
    var fixedSetsDone = 0
    var movedExercises = 0

    var isEmpty: Bool {
        mergedDays == 0 && mergedRecords == 0 && removedSetLogs == 0
            && fixedSetsDone == 0 && movedExercises == 0
    }
}

/// Joins the duplicates that sync makes when two devices write the same thing.
/// Every device runs it on the same synced rows, so each choice of a survivor depends only on
/// the data, never on fetch order (except between identical rows).
/// Rows without a parent are never deleted: the parent may not have arrived yet.
@MainActor
enum StoreMerger {
    static func run(in context: ModelContext, calendar: Calendar = .current) throws -> MergeReport {
        var report = MergeReport()
        try mergeDays(in: context, calendar: calendar, report: &report)
        try mergeSetLogs(in: context, report: &report)
        try mergeRecords(in: context, report: &report)
        if !report.isEmpty { try context.save() }
        return report
    }

    // MARK: - Days

    private static func mergeDays(in context: ModelContext, calendar: Calendar,
                                  report: inout MergeReport) throws {
        let days = try context.fetch(FetchDescriptor<TrainingDay>())
        let byDate = Dictionary(grouping: days) { calendar.startOfDay(for: $0.date) }
        for group in byDate.values where group.count > 1 {
            // Ranked before any exercise moves, because the moves change the ranking keys.
            let ranked = group
                .map { (day: $0, exercises: sortedExercises(of: $0)) }
                .sorted { a, b in
                    if a.day.createdAt != b.day.createdAt { return a.day.createdAt < b.day.createdAt }
                    if a.exercises.count != b.exercises.count { return a.exercises.count > b.exercises.count }
                    return signature(a.exercises) < signature(b.exercises)
                }
            // Two phases, so that a day is never deleted in the run that empties it. On a full tie
            // two devices can pick different survivors: then both only move exercises (nothing
            // cascades), sync settles, and a later run deletes the day that stayed empty.
            let survivor = ranked[0]
            var nextOrder = (survivor.exercises.last?.order ?? -1) + 1
            for loser in ranked.dropFirst() {
                // `loser.exercises` is the snapshot from before any move.
                if loser.exercises.isEmpty {
                    context.delete(loser.day)
                    report.mergedDays += 1
                } else {
                    for exercise in loser.exercises {
                        exercise.order = nextOrder
                        exercise.trainingDay = survivor.day
                        nextOrder += 1
                        report.movedExercises += 1
                    }
                }
            }
        }
    }

    /// By `order`; equal orders fall back to content, so the result does not depend on fetch order.
    private static func sortedExercises(of day: TrainingDay) -> [TrainingExercise] {
        day.exercises.sorted { a, b in
            a.order != b.order ? a.order < b.order : signature(a) < signature(b)
        }
    }

    private static func signature(_ exercises: [TrainingExercise]) -> String {
        exercises.map(signature).joined(separator: "\n")
    }

    private static func signature(_ e: TrainingExercise) -> String {
        "\(e.name)|\(e.type.rawValue)|\(e.sets)|\(e.reps)|\(e.rest)|\(e.order)"
    }

    // MARK: - Set logs

    private static func mergeSetLogs(in context: ModelContext, report: inout MergeReport) throws {
        for exercise in try context.fetch(FetchDescriptor<TrainingExercise>())
        where !exercise.setLogs.isEmpty {
            let byIndex = Dictionary(grouping: exercise.setLogs, by: \.index)
            for logs in byIndex.values where logs.count > 1 {
                // Identical rows have no synced tie-break: two devices may each delete a
                // different one. At most that one set (all copies equal) is lost.
                let ranked = logs.sorted { ($0.loggedAt, $0.value) < ($1.loggedAt, $1.value) }
                for duplicate in ranked.dropFirst() {
                    context.delete(duplicate)
                    report.removedSetLogs += 1
                }
            }
            let setsDone = min(exercise.sets, max(exercise.setsDone, byIndex.count))
            // Assign only a change: a needless write would be synced to every device.
            if exercise.setsDone != setsDone {
                exercise.setsDone = setsDone
                report.fixedSetsDone += 1
            }
        }
    }

    // MARK: - Records

    private struct RecordKey: Hashable {
        let name: String
        let unit: RecordUnit
    }

    private static func mergeRecords(in context: ModelContext, report: inout MergeReport) throws {
        let automatic = try context.fetch(FetchDescriptor<RecordModel>()).filter(\.isAutomatic)
        let byKey = Dictionary(grouping: automatic) {
            RecordKey(name: RecordDetector.normalized($0.exercise), unit: $0.unit)
        }
        for records in byKey.values where records.count > 1 {
            // Highest count, then earliest date; the spelling settles the rest. Identical rows
            // have the same risk as identical set logs: at most that one record is lost.
            let ranked = records.sorted { a, b in
                if a.count != b.count { return a.count > b.count }
                if a.date != b.date { return a.date < b.date }
                return a.exercise < b.exercise
            }
            for duplicate in ranked.dropFirst() {
                context.delete(duplicate)
                report.mergedRecords += 1
            }
        }
    }
}
