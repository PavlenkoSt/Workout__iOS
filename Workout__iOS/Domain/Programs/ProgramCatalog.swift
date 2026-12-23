import Foundation

/// The static v1 catalog of programs and ready workouts. Exercise lists do not contain the warm-up.
enum ProgramCatalog {
    static let recommendedFirstProgramID = "first-pull-up"

    static func program(id: String) -> Program? {
        programs.first { $0.id == id }
    }

    static func workout(id: String) -> PlanWorkout? {
        workouts.first { $0.id == id }
    }

    // MARK: - Programs

    static let programs: [Program] = [
        Program(
            id: "first-pull-up",
            name: "First pull-up",
            summary: "From zero to your first strict pull-up. Hangs, negatives and short ladders. About 25 min a session.",
            equipment: [.bar],
            level: .beginner,
            weeks: 6,
            daysPerWeek: 3,
            isFree: true,
            blocks: [
                PlanWeekBlock(weeks: 1...2, exercises: [
                    .hold("Dead hang", 3, 20, rest: 60),
                    .reps("Scapular pull-ups", 3, 8, rest: 60),
                    .reps("Negative pull-ups", 3, 3, rest: 90),
                    .reps("Australian rows", 3, 8, rest: 60),
                ]),
                PlanWeekBlock(weeks: 3...4, exercises: [
                    .hold("Dead hang", 3, 30, rest: 60),
                    .reps("Negative pull-ups", 4, 4, rest: 90),
                    .hold("Flexed-arm hang", 3, 10, rest: 90),
                    .reps("Australian rows", 3, 10, rest: 60),
                ]),
                PlanWeekBlock(weeks: 5...6, exercises: [
                    .reps("Negative pull-ups", 3, 5, rest: 90),
                    .ladder("Pull-ups", from: 1, to: 2, rest: 90),
                    .hold("Flexed-arm hang", 3, 15, rest: 90),
                    .reps("Australian rows", 3, 12, rest: 60),
                ]),
            ]
        ),
        Program(
            id: "push-up-builder",
            name: "Push-up builder",
            summary: "Build to 50 push-ups in a row with sets that grow each week.",
            equipment: [.floor],
            level: .beginner,
            weeks: 6,
            daysPerWeek: 3,
            isFree: true,
            blocks: [
                pushUpWeek(1, sets: 5, reps: 6, rest: 60, plank: 30),
                pushUpWeek(2, sets: 5, reps: 8, rest: 60, plank: 30),
                pushUpWeek(3, sets: 5, reps: 10, rest: 60, plank: 40),
                pushUpWeek(4, sets: 5, reps: 12, rest: 60, plank: 40),
                pushUpWeek(5, sets: 5, reps: 15, rest: 75, plank: 50),
                pushUpWeek(6, sets: 4, reps: 20, rest: 90, plank: 60),
            ]
        ),
        Program(
            id: "pull-up-ladders",
            name: "Pull-up ladders",
            summary: "The ladder method for more pull-ups. Climb, rest, climb again.",
            equipment: [.bar],
            level: .intermediate,
            weeks: 6,
            daysPerWeek: 3,
            isFree: false,
            blocks: [
                PlanWeekBlock(weeks: 1...2, exercises: [
                    .ladder("Pull-ups", from: 1, to: 3, rest: 60, count: 3),
                    .reps("Dips", 3, 10, rest: 90),
                    .hold("Hollow hold", 3, 30, rest: 45),
                ]),
                PlanWeekBlock(weeks: 3...4, exercises: [
                    .ladder("Pull-ups", from: 1, to: 4, rest: 75, count: 3),
                    .reps("Dips", 3, 12, rest: 90),
                    .hold("Hollow hold", 3, 40, rest: 45),
                ]),
                PlanWeekBlock(weeks: 5...6, exercises: [
                    .ladder("Pull-ups", from: 1, to: 5, rest: 90, count: 3),
                    .reps("Dips", 4, 12, rest: 90),
                    .hold("Hollow hold", 3, 45, rest: 45),
                ]),
            ]
        ),
        Program(
            id: "dips-parallel-bars",
            name: "Dips on parallel bars",
            summary: "From support hold to strong dips.",
            equipment: [.parallelBars],
            level: .beginner,
            weeks: 4,
            daysPerWeek: 3,
            isFree: false,
            blocks: [
                PlanWeekBlock(weeks: 1...1, exercises: [
                    .hold("Support hold", 3, 20, rest: 60),
                    .reps("Negative dips", 3, 4, rest: 90),
                    .reps("Push-ups", 3, 10, rest: 60),
                ]),
                PlanWeekBlock(weeks: 2...2, exercises: [
                    .hold("Support hold", 3, 30, rest: 60),
                    .reps("Negative dips", 4, 5, rest: 90),
                    .reps("Push-ups", 3, 12, rest: 60),
                ]),
                PlanWeekBlock(weeks: 3...3, exercises: [
                    .reps("Dips", 4, 5, rest: 90),
                    .hold("Support hold", 2, 30, rest: 60),
                    .reps("Push-ups", 3, 15, rest: 60),
                ]),
                PlanWeekBlock(weeks: 4...4, exercises: [
                    .ladder("Dips", from: 1, to: 6, rest: 90),
                    .reps("Dips", 3, 6, rest: 90),
                    .reps("Push-ups", 3, 15, rest: 60),
                ]),
            ]
        ),
        Program(
            id: "fitness-test-prep",
            name: "Fitness test prep",
            summary: "Prepare for a push-up, pull-up and sit-up fitness test.",
            equipment: [.bar, .floor],
            level: .intermediate,
            weeks: 6,
            daysPerWeek: 3,
            isFree: false,
            blocks: [
                PlanWeekBlock(weeks: 1...2, exercises: [
                    .reps("Push-ups", 4, 15, rest: 60),
                    .reps("Pull-ups", 4, 4, rest: 90),
                    .reps("Sit-ups", 4, 20, rest: 60),
                    .hold("Plank", 2, 45, rest: 45),
                ]),
                PlanWeekBlock(weeks: 3...4, exercises: [
                    .reps("Push-ups", 4, 20, rest: 60),
                    .reps("Pull-ups", 4, 6, rest: 90),
                    .reps("Sit-ups", 4, 28, rest: 60),
                    .hold("Plank", 2, 60, rest: 45),
                ]),
                PlanWeekBlock(weeks: 5...6, exercises: [
                    .reps("Push-ups", 4, 25, rest: 75),
                    .reps("Pull-ups", 4, 8, rest: 90),
                    .reps("Sit-ups", 4, 35, rest: 60),
                    .hold("Plank", 2, 75, rest: 45),
                ]),
            ]
        ),
        Program(
            id: "hand-balance-basics",
            name: "Hand balance basics",
            summary: "Wall handstand to your first free hold.",
            equipment: [.wall, .floor],
            level: .beginner,
            weeks: 6,
            daysPerWeek: 3,
            isFree: false,
            blocks: [
                PlanWeekBlock(weeks: 1...2, exercises: [
                    wristPrep,
                    .hold("Pike hold", 3, 20, rest: 60),
                    .hold("Crow pose", 3, 10, rest: 60),
                    .hold("Wall handstand (chest to wall)", 3, 20, rest: 90),
                ]),
                PlanWeekBlock(weeks: 3...4, exercises: [
                    wristPrep,
                    .hold("Crow pose", 3, 20, rest: 60),
                    .hold("Wall handstand", 4, 30, rest: 90),
                    handBalancePractice,
                ]),
                PlanWeekBlock(weeks: 5...6, exercises: [
                    wristPrep,
                    .hold("Crow pose", 3, 30, rest: 60),
                    .hold("Wall handstand", 3, 45, rest: 90),
                    handBalancePractice,
                ]),
            ]
        ),
    ]

    // MARK: - Ready workouts

    static let workouts: [PlanWorkout] = [
        PlanWorkout(
            id: "street-classic",
            name: "Street classic",
            summary: "High-volume street workout in ladders.",
            equipment: [.bar, .parallelBars],
            minutes: 30,
            isFree: true,
            exercises: [
                .ladder("Pull-ups", from: 1, to: 5, rest: 90),
                .ladder("Dips", from: 1, to: 8, rest: 90),
                .reps("Push-ups", 4, 15, rest: 60),
                .reps("Hanging knee raises", 3, 12, rest: 60),
            ]
        ),
        PlanWorkout(
            id: "home-full-body",
            name: "Home full body",
            summary: "No equipment. About 20 min.",
            equipment: [.floor],
            minutes: 20,
            isFree: true,
            exercises: [
                .reps("Squats", 4, 20, rest: 60),
                .reps("Push-ups", 4, 12, rest: 60),
                .reps("Lunges", 3, 12, rest: 60),
                .hold("Plank", 3, 40, rest: 45),
            ]
        ),
        PlanWorkout(
            id: "core-l-sit",
            name: "Core and L-sit",
            summary: "Holds for a strong core. About 15 min.",
            equipment: [.parallelBars, .floor],
            minutes: 15,
            isFree: true,
            exercises: [
                .hold("Tuck L-sit", 4, 15, rest: 60),
                .hold("Hollow hold", 3, 30, rest: 45),
                .hold("Plank", 3, 45, rest: 45),
                .reps("Hanging knee raises", 3, 12, rest: 60),
            ]
        ),
        PlanWorkout(
            id: "bar-complex",
            name: "Bar complex",
            summary: "Pulls and pushes on bars. About 35 min.",
            equipment: [.bar, .parallelBars],
            minutes: 35,
            isFree: false,
            exercises: [
                .reps("Pull-ups", 5, 5, rest: 90),
                .reps("Chin-ups", 3, 6, rest: 90),
                .reps("Dips", 4, 10, rest: 90),
                .reps("Australian rows", 3, 12, rest: 60),
            ]
        ),
        PlanWorkout(
            id: "handstand-practice",
            name: "Handstand practice",
            summary: "Short daily balance session.",
            equipment: [.wall, .floor],
            minutes: 20,
            isFree: false,
            exercises: [
                wristPrep,
                .hold("Wall handstand", 5, 30, rest: 90),
                handBalancePractice,
            ]
        ),
        PlanWorkout(
            id: "legs-and-lungs",
            name: "Legs and lungs",
            summary: "Bodyweight legs with short rests.",
            equipment: [.floor],
            minutes: 25,
            isFree: false,
            exercises: [
                .reps("Squats", 5, 20, rest: 45),
                .reps("Lunges", 4, 12, rest: 45),
                .reps("Calf raises", 4, 20, rest: 30),
                .hold("Wall sit", 3, 45, rest: 60),
            ]
        ),
    ]

    // MARK: - Shared rows

    private static let wristPrep = PlanExercise.session("Wrist prep", .flexibilitySession)
    private static let handBalancePractice = PlanExercise.session(
        "Hand balance practice", .handBalanceSession)

    private static func pushUpWeek(
        _ week: Int, sets: Int, reps: Int, rest: Int, plank: Int
    ) -> PlanWeekBlock {
        PlanWeekBlock(weeks: week...week, exercises: [
            .reps("Push-ups", sets, reps, rest: rest),
            .hold("Plank", 3, plank, rest: 45),
        ])
    }
}
