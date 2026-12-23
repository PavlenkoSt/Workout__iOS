//
//  PresetsRepository.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 14.12.2025.
//

import Foundation
import SwiftData

@MainActor
final class PresetsRepository {
    private var internalContext: ModelContext

    var context: ModelContext { internalContext }

    init(context: ModelContext) {
        self.internalContext = context
    }

    func updateContext(_ newContext: ModelContext) {
        self.internalContext = newContext
    }

    func getPresets() async throws -> [Preset] {
        let descriptor = FetchDescriptor<Preset>()
        return try self.internalContext.fetch(descriptor)
    }

    func createPreset(_ preset: Preset) async throws {
        self.internalContext.insert(preset)
        try self.internalContext.save()
    }

    func addExerciseToPreset(_ presetExercise: PresetExercise) async throws {
        self.internalContext.insert(presetExercise)
        try self.internalContext.save()
    }

    func addExercisesToPreset(_ presetExercises: [PresetExercise]) async throws
    {
        for exercise in presetExercises {
            internalContext.insert(exercise)
        }
        try internalContext.save()
    }

    func deletePreset(_ preset: Preset) async throws {
        self.internalContext.delete(preset)
        try self.internalContext.save()
    }

    func deleteExerciseFromPreset(_ presetExercise: PresetExercise) async throws
    {
        self.internalContext.delete(presetExercise)
        try self.internalContext.save()
    }

    func save() async throws {
        try self.internalContext.save()
    }

    /// Adds the preset's rows to the date. Without a day for the date, it creates one with all
    /// rows. On an existing day (a program day, or an empty day that a merge kept) the rows go
    /// after the day's highest `order`; a warm-up row is skipped when the date already has
    /// exercises. The same rule as `ProgramService` uses for ready workouts.
    func createTrainingDayFromPreset(date: Date, preset: Preset) async throws {
        let calendar = Calendar.current
        let startDate = calendar.startOfDay(for: date)
        let endDate = calendar.date(byAdding: .day, value: 1, to: startDate)
            ?? startDate.addingTimeInterval(86_400)
        let existing = try internalContext.fetch(FetchDescriptor<TrainingDay>(
            predicate: #Predicate { $0.date >= startDate && $0.date < endDate }
        )).filter { !$0.isDeleted }

        let trainingDay: TrainingDay
        if let shown = TrainingDay.displayDay(among: existing) {
            trainingDay = shown
        } else {
            trainingDay = TrainingDay(date: startDate)
            internalContext.insert(trainingDay)
        }
        let hadExercises = existing.contains { day in day.exercises.contains { !$0.isDeleted } }
        var nextOrder = (trainingDay.exercises.filter { !$0.isDeleted }.map(\.order).max() ?? -1) + 1
        var groupIDMap: [UUID: UUID] = [:]

        for presetExercise in preset.exercises.sorted(by: PlanOrdering.precedes) {
            if hadExercises && presetExercise.type == .warmup { continue }
            let dayGroupID = presetExercise.ladderGroupID.map { presetGroupID in
                if let existing = groupIDMap[presetGroupID] { return existing }
                let fresh = UUID()
                groupIDMap[presetGroupID] = fresh
                return fresh
            }
            let newExercise = TrainingExercise(
                name: presetExercise.name,
                order: nextOrder,
                sets: presetExercise.sets,
                reps: presetExercise.reps,
                rest: presetExercise.rest,
                trainingDay: trainingDay,
                type: presetExercise.type,
            )
            newExercise.ladderGroupID = dayGroupID
            internalContext.insert(newExercise)
            nextOrder += 1
        }

        do {
            try internalContext.save()
        } catch {
            internalContext.rollback()
            throw error
        }
    }
}
