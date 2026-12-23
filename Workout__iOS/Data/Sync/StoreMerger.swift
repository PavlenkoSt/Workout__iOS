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
    var enrollmentsFinished = 0

    var isEmpty: Bool {
        mergedDays == 0 && mergedRecords == 0 && removedSetLogs == 0
            && fixedSetsDone == 0 && movedExercises == 0 && enrollmentsFinished == 0
    }
}

/// When this device first saw each empty duplicate day. Local only, never synced.
protocol EmptyDayMarkers: AnyObject {
    var emptyLoserSince: [String: Date] { get set }
}

final class UserDefaultsEmptyDayMarkers: EmptyDayMarkers {
    private static let key = "storeMerger.emptyLoserSince"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var emptyLoserSince: [String: Date] {
        get { defaults.dictionary(forKey: Self.key) as? [String: Date] ?? [:] }
        set { defaults.set(newValue, forKey: Self.key) }
    }
}

/// Joins the duplicates that sync makes when two devices write the same thing.
/// Every device runs it on the same synced rows, so each choice of a survivor depends only on
/// the data, never on fetch order (except between identical rows).
/// Rows without a parent are never deleted: the parent may not have arrived yet.
@MainActor
enum StoreMerger {
    /// How long a duplicate day must look empty before it is deleted.
    static let emptyDayGrace: TimeInterval = 24 * 3600

    static func run(in context: ModelContext, calendar: Calendar = .current,
                    markers: EmptyDayMarkers = UserDefaultsEmptyDayMarkers(),
                    now: Date = .now) throws -> MergeReport {
        var report = MergeReport()
        let emptySince = try mergeDays(in: context, calendar: calendar,
                                       markedSince: markers.emptyLoserSince, now: now, report: &report)
        try mergeSetLogs(in: context, report: &report)
        try mergeRecords(in: context, report: &report)
        // After the set logs: "done" reads `setsDone`, which that pass fixes.
        try mergeEnrollments(in: context, calendar: calendar, now: now, report: &report)
        if !report.isEmpty { try context.save() }
        // After the save: a failed delete must keep its marker.
        markers.emptyLoserSince = emptySince
        return report
    }

    // MARK: - Days

    /// Returns the markers to keep: one for each duplicate day that is empty and not yet deleted.
    private static func mergeDays(in context: ModelContext, calendar: Calendar,
                                  markedSince: [String: Date], now: Date,
                                  report: inout MergeReport) throws -> [String: Date] {
        var emptySince: [String: Date] = [:]
        let days = try context.fetch(FetchDescriptor<TrainingDay>())
        let byDate = Dictionary(grouping: days) { calendar.startOfDay(for: $0.date) }
        for group in byDate.values where group.count > 1 {
            // Ranked before any exercise moves, because the moves change the ranking keys.
            let ranked = rankedDays(group)
            // A day can look empty only because its exercises have not arrived from sync yet. So a
            // day is deleted only after this device has seen it as an empty duplicate for
            // `emptyDayGrace`. The same delay covers two devices that pick different survivors:
            // they only move exercises. If an exercise still reaches a deleted day, the `.nullify`
            // rule on `TrainingDay.exercisesStore` leaves it as an orphan, never deletes it.
            let survivor = ranked[0]
            var nextOrder = (survivor.exercises.last?.order ?? -1) + 1
            for loser in ranked.dropFirst() {
                // `loser.exercises` is the snapshot from before any move.
                if loser.exercises.isEmpty {
                    let key = try markerKey(of: loser.day)
                    let since = markedSince[key] ?? now
                    if now.timeIntervalSince(since) >= emptyDayGrace {
                        context.delete(loser.day)
                        report.mergedDays += 1
                    } else {
                        emptySince[key] = since
                    }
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
        return emptySince
    }

    /// Days of one date in survivor order: the first one keeps the exercises of the others.
    /// Earliest `createdAt`, then non-empty before empty, then content, then list order.
    /// `TrainingDay.displayDay(among:)` uses the same order, so Home shows the survivor.
    nonisolated static func rankedDays(_ days: [TrainingDay]) -> [(day: TrainingDay, exercises: [TrainingExercise])] {
        days
            .map { (day: $0, exercises: sortedExercises(of: $0)) }
            .sorted { a, b in
                if a.day.createdAt != b.day.createdAt { return a.day.createdAt < b.day.createdAt }
                // A day that an earlier run emptied must not win, or the exercises move back.
                if a.exercises.isEmpty != b.exercises.isEmpty { return b.exercises.isEmpty }
                return signature(a.exercises) < signature(b.exercises)
            }
    }

    /// `PersistentIdentifier` of a saved row is stable across launches on one device;
    /// sorted keys make its encoding stable too.
    private static func markerKey(of day: TrainingDay) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(day.persistentModelID).base64EncodedString()
    }

    /// Plan order (`PlanOrdering`, the same as Home cards): by `order`, then content, so the
    /// result does not depend on fetch order.
    private nonisolated static func sortedExercises(of day: TrainingDay) -> [TrainingExercise] {
        day.exercises.sorted(by: PlanOrdering.precedes)
    }

    private nonisolated static func signature(_ exercises: [TrainingExercise]) -> String {
        exercises.map(PlanOrdering.signature).joined(separator: "\n")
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

    // MARK: - Enrollments

    /// Two devices can each start a program offline. Only one enrollment may run.
    /// When more than one is not finished: a complete one (`ProgramService.isComplete`) is not
    /// running; it becomes finished and not paused, so it can still show "Program complete".
    /// Among the rest, the newest `createdAt` stays (tie: smaller `id.uuidString`). A replace on
    /// one device (stop X, start Y) can arrive in two batches on another device; keeping the
    /// newer one keeps Y when Y arrives before X's stop. Each other one loses its untouched
    /// placements (the same rule as a pause) and becomes stopped (paused and finished). Days
    /// that this empties stay: exercises for them may still arrive from sync, and Home shows
    /// an empty day as before.
    private static func mergeEnrollments(in context: ModelContext, calendar: Calendar, now: Date,
                                         report: inout MergeReport) throws {
        let notFinished = try context.fetch(FetchDescriptor<ProgramEnrollment>())
            .filter { !$0.isFinished }
        guard notFinished.count > 1 else { return }
        var running: [ProgramEnrollment] = []
        for enrollment in notFinished {
            if try ProgramService.isComplete(enrollment, in: context, calendar: calendar, now: now) {
                enrollment.isFinished = true
                enrollment.isPaused = false
                report.enrollmentsFinished += 1
            } else {
                running.append(enrollment)
            }
        }
        running.sort(by: ProgramService.newerFirst)
        for loser in running.dropFirst() {
            try ProgramService.deleteUntouchedPlacements(of: loser, in: context,
                                                         calendar: calendar, now: now)
            // The same state as `ProgramService.stop`.
            loser.isPaused = true
            loser.isFinished = true
            report.enrollmentsFinished += 1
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
