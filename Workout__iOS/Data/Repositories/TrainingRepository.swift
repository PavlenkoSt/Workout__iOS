//
//  TrainingRepository.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import Foundation
import SwiftData

enum TrainingRepositoryError: Error {
    case notFound
    case failedToSave
    case failedToFetch
}

@MainActor
final class TrainingRepository {
    private var internalContext: ModelContext

    var context: ModelContext { internalContext }

    init(context: ModelContext) {
        self.internalContext = context
    }

    func updateContext(_ newContext: ModelContext) {
        self.internalContext = newContext
    }

    func getTrainingDay(date: Date) async throws -> TrainingDay {
        let descriptor = FetchDescriptor<TrainingDay>(
            predicate: #Predicate { $0.date == date },
            sortBy: [SortDescriptor(\.date)]
        )

        // Sync can leave duplicate days for one date; use the same day that Home shows.
        guard let dayModel = TrainingDay.displayDay(among: try internalContext.fetch(descriptor)) else {
            throw TrainingRepositoryError.notFound
        }

        return dayModel
    }

    /// Days strictly before the start of `date`'s calendar day, newest first;
    /// at most `limit` days when given.
    func trainingDays(before date: Date, limit: Int? = nil) throws -> [TrainingDay] {
        let cutoff = Calendar.current.startOfDay(for: date)
        var descriptor = FetchDescriptor<TrainingDay>(
            predicate: #Predicate { $0.date < cutoff },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        return try internalContext.fetch(descriptor)
    }

    /// Days with `start <= date < end`, oldest first.
    func trainingDays(from start: Date, to end: Date) throws -> [TrainingDay] {
        try internalContext.fetch(FetchDescriptor<TrainingDay>(
            predicate: #Predicate { $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\.date)]
        ))
    }

    /// Every planned exercise of every training day.
    func allExercises() throws -> [TrainingExercise] {
        try internalContext.fetch(FetchDescriptor<TrainingExercise>())
    }

    func addTrainingDay(_ trainingDay: TrainingDay) async throws {
        internalContext.insert(trainingDay)
        try internalContext.save()
    }

    /// Deletes every day on the calendar date of `trainingDay` (sync can leave duplicates, and a
    /// duplicate left behind would block that date) with their exercises. The exercises go
    /// explicitly because the day relationship only nullifies; their set logs cascade.
    func deleteTrainingDay(trainingDay: TrainingDay) async throws {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: trainingDay.date)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        let sameDate = try internalContext.fetch(FetchDescriptor<TrainingDay>(
            predicate: #Predicate { $0.date >= start && $0.date < end }
        ))
        var days = sameDate
        if !days.contains(where: { $0 === trainingDay }) { days.append(trainingDay) }
        for day in days {
            for exercise in day.exercises {
                internalContext.delete(exercise)
            }
            internalContext.delete(day)
        }
        try internalContext.save()
    }

    func addExercise(_ exercise: TrainingExercise) async throws {
        internalContext.insert(exercise)
        try internalContext.save()
    }

    func addExercises(_ exercises: [TrainingExercise]) async throws {
        for exercise in exercises {
            internalContext.insert(exercise)
        }
        try internalContext.save()
    }

    func deleteExercise(_ exercise: TrainingExercise) async throws {
        internalContext.delete(exercise)

        if let index = exercise.trainingDay?.exercises.firstIndex(of: exercise) {
            exercise.trainingDay?.exercises.remove(at: index)
        }

        try internalContext.save()
    }

    /// Deletes all given exercises, then saves once (all rungs of a ladder go together).
    func deleteExercises(_ exercises: [TrainingExercise]) throws {
        for exercise in exercises {
            internalContext.delete(exercise)
            if let index = exercise.trainingDay?.exercises.firstIndex(of: exercise) {
                exercise.trainingDay?.exercises.remove(at: index)
            }
        }
        try internalContext.save()
    }

    func save() async throws {
        try internalContext.save()
    }

    @discardableResult
    func logSet(for exercise: TrainingExercise, value: Int, at date: Date = Date()) throws -> Bool {
        guard exercise.setsDone < exercise.sets else { return false }
        let log = SetLog(index: exercise.setsDone, value: value, loggedAt: date, exercise: exercise)
        internalContext.insert(log)
        exercise.setsDone += 1
        try internalContext.save()
        return true
    }

    @discardableResult
    func undoLastSet(for exercise: TrainingExercise) throws -> Bool {
        guard exercise.setsDone > 0 else { return false }
        if let last = exercise.setLogs.max(by: { $0.index < $1.index }) {
            internalContext.delete(last)
        }
        exercise.setsDone -= 1
        try internalContext.save()
        return true
    }
}
