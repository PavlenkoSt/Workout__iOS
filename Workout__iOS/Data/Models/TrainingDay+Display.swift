import Foundation

extension TrainingDay {
    /// The one day to show for a date. After an iCloud sync two devices can each have a day for the
    /// same date until `StoreMerger` deletes the empty one, so this never picks an empty duplicate
    /// over a day with exercises. Order: has exercises, then earliest `createdAt`, then list order.
    static func displayDay(among days: [TrainingDay]) -> TrainingDay? {
        let withExercises = days.filter { !$0.exercises.isEmpty }
        let candidates = withExercises.isEmpty ? days : withExercises
        // `min(by:)` keeps the first of equal elements.
        return candidates.min { $0.createdAt < $1.createdAt }
    }
}
