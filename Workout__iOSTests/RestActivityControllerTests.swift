import XCTest
import SwiftData
import SwiftUI
@testable import Workout__iOS

final class FakeRestActivity: RestActivityControlling {
    struct Shown: Equatable {
        let exercise: String
        let endsAt: Date
        let nextLabel: String
        let stationHex: String
    }

    var shown: [Shown] = []
    var endCount = 0
    var orphanCount = 0

    func show(exercise: String, endsAt: Date, nextLabel: String, stationHex: String) {
        shown.append(Shown(exercise: exercise, endsAt: endsAt, nextLabel: nextLabel, stationHex: stationHex))
    }
    func end() { endCount += 1 }
    func endOrphans() { orphanCount += 1 }
}

@MainActor
final class RestActivityControllerTests: XCTestCase {
    private let clock = Date(timeIntervalSince1970: 1_000_000)
    private var container: ModelContainer!
    private var ctx: ModelContext!
    private var day: TrainingDay!

    override func setUpWithError() throws {
        container = try TestModelContainer.make()
        ctx = container.mainContext
        day = TrainingDay(date: Date().startOfDay)
        ctx.insert(day)
    }

    @discardableResult
    private func add(_ name: String, order: Int, sets: Int = 3, reps: Int = 10, rest: Int = 90,
                     done: Int = 0, type: ExerciseType = .dynamic, group: UUID? = nil) -> TrainingExercise {
        let ex = TrainingExercise(name: name, order: order, sets: sets, reps: reps, rest: rest,
                                  setsDone: done, trainingDay: day, type: type)
        ex.ladderGroupID = group
        ctx.insert(ex)
        return ex
    }

    private func makeViewModel(_ fake: FakeRestActivity) -> (WorkoutViewModel, RestTimer) {
        let clockValue = clock
        let timer = RestTimer(defaults: UserDefaults(suiteName: UUID().uuidString)!,
                              notifier: FakeNotifier(), now: { clockValue })
        let vm = WorkoutViewModel(repository: TrainingRepository(context: ctx), restTimer: timer,
                                  restActivity: fake)
        return (vm, timer)
    }

    // MARK: nextLabel

    func testNextLabelLadderNamesTheNextRung() {
        let g = UUID()
        let rungs = (1...5).map { add("Pull-ups", order: $0, sets: 1, reps: $0, done: $0 <= 3 ? 1 : 0, group: g) }
        let card = WorkoutCard.makeCards(from: rungs)[0]
        XCTAssertEqual(RestActivityController.nextLabel(after: card, nextCard: nil), "Next: 4 reps")
    }

    func testNextLabelHoldNamesTheNextHold() {
        let plank = add("Plank", order: 0, sets: 3, reps: 45, done: 1, type: .staticType)
        let card = WorkoutCard.makeCards(from: [plank])[0]
        XCTAssertEqual(RestActivityController.nextLabel(after: card, nextCard: nil), "Next: 45 s hold")
    }

    func testNextLabelCompletedCardNamesTheNextCard() {
        let squats = add("Squats", order: 0, sets: 2, done: 2)
        let dips = add("Dips", order: 1)
        let cards = WorkoutCard.makeCards(from: [squats, dips])
        XCTAssertEqual(RestActivityController.nextLabel(after: cards[0], nextCard: cards[1]), "Next: Dips")
    }

    func testNextLabelLastCardComplete() {
        let dips = add("Dips", order: 0, sets: 2, done: 2)
        let card = WorkoutCard.makeCards(from: [dips])[0]
        XCTAssertEqual(RestActivityController.nextLabel(after: card, nextCard: nil), "Last set done")
    }

    func testNextLabelSingleRep() {
        let ex = add("Muscle-ups", order: 0, sets: 3, reps: 1, done: 1)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(RestActivityController.nextLabel(after: card, nextCard: nil), "Next: 1 rep")
    }

    // MARK: View model lifecycle

    func testLoggingASetShowsTheRestEnd() {
        let fake = FakeRestActivity()
        let (vm, timer) = makeViewModel(fake)
        let dips = add("Dips", order: 0, sets: 3, reps: 10, rest: 90)
        let card = WorkoutCard.makeCards(from: [dips])[0]
        vm.logNextSet(in: card, isLastCard: true, nextCard: nil, station: .orange)
        XCTAssertEqual(fake.shown, [.init(exercise: "Dips", endsAt: clock.addingTimeInterval(90),
                                          nextLabel: "Next: 10 reps", stationHex: "FF6A2B")])
        XCTAssertEqual(timer.endsAt, clock.addingTimeInterval(90))
        XCTAssertEqual(fake.endCount, 0)
    }

    func testCompletingACardShowsTheNextCard() {
        let fake = FakeRestActivity()
        let (vm, _) = makeViewModel(fake)
        let squats = add("Squats", order: 0, sets: 1, rest: 60)
        let plank = add("Plank", order: 1, sets: 3, reps: 45, type: .staticType)
        let cards = WorkoutCard.makeCards(from: [squats, plank])
        vm.logNextSet(in: cards[0], isLastCard: false, nextCard: cards[1], station: .lime)
        XCTAssertEqual(fake.shown.map(\.nextLabel), ["Next: Plank"])
        XCTAssertEqual(fake.shown.map(\.stationHex), ["C8F031"])
    }

    func testHoldShowsTheNextHold() {
        let fake = FakeRestActivity()
        let (vm, _) = makeViewModel(fake)
        let plank = add("Plank", order: 0, sets: 3, reps: 45, rest: 60, type: .staticType)
        let card = WorkoutCard.makeCards(from: [plank])[0]
        vm.logHold(in: card, seconds: 50, isLastCard: true, nextCard: nil, station: .green)
        XCTAssertEqual(fake.shown, [.init(exercise: "Plank", endsAt: clock.addingTimeInterval(60),
                                          nextLabel: "Next: 45 s hold", stationHex: "2A8654")])
    }

    func testWorkoutFinishEndsTheActivity() {
        let fake = FakeRestActivity()
        let (vm, timer) = makeViewModel(fake)
        let dips = add("Dips", order: 0, sets: 2)
        let card = WorkoutCard.makeCards(from: [dips])[0]
        vm.logNextSet(in: card, isLastCard: true)
        XCTAssertEqual(fake.shown.count, 1)
        vm.logNextSet(in: card, isLastCard: true)
        XCTAssertNil(timer.endsAt)
        XCTAssertEqual(fake.shown.count, 1, "the final set starts no rest")
        XCTAssertEqual(fake.endCount, 1)
    }

    func testStopOnTheRingEndsTheActivity() {
        let fake = FakeRestActivity()
        let (vm, timer) = makeViewModel(fake)
        let dips = add("Dips", order: 0)
        vm.logNextSet(in: WorkoutCard.makeCards(from: [dips])[0], isLastCard: false)
        timer.stop()
        XCTAssertEqual(fake.endCount, 1)
        timer.stop()
        XCTAssertEqual(fake.endCount, 1, "a second stop has nothing to end")
    }

    func testUndoEndsTheActivity() {
        let fake = FakeRestActivity()
        let (vm, _) = makeViewModel(fake)
        let dips = add("Dips", order: 0)
        let card = WorkoutCard.makeCards(from: [dips])[0]
        vm.logNextSet(in: card, isLastCard: false)
        vm.undoLastSet(in: card)
        XCTAssertEqual(fake.endCount, 1)
    }

    func testClosingTheWorkoutEndsTheActivity() {
        let fake = FakeRestActivity()
        let (vm, _) = makeViewModel(fake)
        vm.endRestActivity()
        XCTAssertEqual(fake.endCount, 1)
    }

    func testReopeningWithARunningRestShowsTheActivityAgain() {
        let fake = FakeRestActivity()
        let (vm, timer) = makeViewModel(fake)
        let dips = add("Dips", order: 0, sets: 3, reps: 10, done: 1)
        timer.start(seconds: 90, exerciseName: "Dips")
        let card = WorkoutCard.makeCards(from: [dips])[0]

        vm.resumeRestActivity(card: card, nextCard: nil, station: .orange, now: clock.addingTimeInterval(30))

        XCTAssertEqual(fake.shown, [.init(exercise: "Dips", endsAt: clock.addingTimeInterval(90),
                                          nextLabel: "Next: 10 reps", stationHex: "FF6A2B")])
    }

    func testReopeningWithoutARunningRestShowsNothing() {
        let fake = FakeRestActivity()
        let (vm, timer) = makeViewModel(fake)
        let dips = add("Dips", order: 0)
        let card = WorkoutCard.makeCards(from: [dips])[0]

        vm.resumeRestActivity(card: card, nextCard: nil, station: .lime, now: clock)
        timer.start(seconds: 60, exerciseName: "Dips")
        vm.resumeRestActivity(card: card, nextCard: nil, station: .lime, now: clock.addingTimeInterval(61))

        XCTAssertTrue(fake.shown.isEmpty)
    }

    func testSessionCardShowsNoActivity() {
        let fake = FakeRestActivity()
        let (vm, _) = makeViewModel(fake)
        let session = add("Hand balance", order: 0, sets: 1, reps: 1, rest: 0, type: .handBalanceSession)
        vm.logNextSet(in: WorkoutCard.makeCards(from: [session])[0], isLastCard: false)
        XCTAssertTrue(fake.shown.isEmpty)
    }

    // MARK: Views

    func testStationHexMatchesTheStationFill() {
        for station in StationColor.allCases {
            let expected = UIColor(station.fill).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
            let actual = UIColor(RestActivityStyle.color(hex: station.hex))
            var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
            var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
            expected.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
            actual.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
            XCTAssertEqual(r1, r2, accuracy: 0.01, "\(station)")
            XCTAssertEqual(g1, g2, accuracy: 0.01, "\(station)")
            XCTAssertEqual(b1, b2, accuracy: 0.01, "\(station)")
        }
    }

    func testIsOverWhenStaleOrPastTheEnd() {
        let state = RestActivityAttributes.ContentState(endsAt: clock, nextLabel: "", stationHex: "C8F031")
        XCTAssertFalse(RestActivityStyle.isOver(state, isStale: false, now: clock.addingTimeInterval(-1)))
        XCTAssertTrue(RestActivityStyle.isOver(state, isStale: false, now: clock))
        XCTAssertTrue(RestActivityStyle.isOver(state, isStale: true, now: clock.addingTimeInterval(-30)))
    }

    /// Lock Screen and expanded Dynamic Island, light and dark, as attachments and as PNGs for
    /// manual review. Not pixel baselines.
    func testRenderRestActivityViews() throws {
        let endsAt = Date().addingTimeInterval(83)
        let state = RestActivityAttributes.ContentState(endsAt: endsAt, nextLabel: "Next: 4 reps",
                                                        stationHex: StationColor.orange.hex)
        for scheme in [ColorScheme.light, .dark] {
            let name = scheme == .light ? "light" : "dark"
            for isOver in [false, true] {
                let suffix = isOver ? "-over" : ""
                render(RestActivityPreview.lockScreen(exercise: "Pull-ups", state: state, isOver: isOver),
                       scheme: scheme, name: "t5-lockscreen-\(name)\(suffix)")
                render(RestActivityPreview.expandedIsland(exercise: "Pull-ups", state: state, isOver: isOver),
                       scheme: scheme, name: "t5-island-expanded-\(name)\(suffix)")
            }
            render(RestActivityPreview.compactIsland(state: state), scheme: scheme, name: "t5-island-compact-\(name)")
        }
    }

    private func render<V: View>(_ view: V, scheme: ColorScheme, name: String) {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme))
        renderer.scale = 3
        guard let image = renderer.uiImage else {
            XCTFail("no image for \(name)")
            return
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let dir = URL(fileURLWithPath: "/private/tmp/claude-501/s/412147951553/scratchpad/step4")
        if FileManager.default.fileExists(atPath: dir.path), let data = image.pngData() {
            try? data.write(to: dir.appendingPathComponent("\(name).png"))
        }
    }
}

/// Stand-ins for the system containers (the Lock Screen banner and the Dynamic Island), sized
/// like an iPhone 18 Pro, so the shared activity views can be rendered outside the system.
@MainActor
private enum RestActivityPreview {
    static func backdrop<V: View>(_ content: V) -> some View {
        ZStack {
            BackdropColor()
            content.padding(16)
        }
        .frame(width: 402)
    }

    private struct BackdropColor: View {
        @Environment(\.colorScheme) private var scheme
        var body: some View {
            LinearGradient(colors: scheme == .dark
                           ? [Color(white: 0.08), Color(white: 0.2)]
                           : [Color(red: 0.62, green: 0.72, blue: 0.86), Color(red: 0.86, green: 0.8, blue: 0.74)],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    static func lockScreen(exercise: String, state: RestActivityAttributes.ContentState,
                           isOver: Bool) -> some View {
        backdrop(
            RestLockScreenView(exerciseName: exercise, state: state, isOver: isOver)
                .frame(maxWidth: .infinity)
                .background(RestActivityStyle.rubber)
                .clipShape(.rect(cornerRadius: 22, style: .continuous))
        )
    }

    static func expandedIsland(exercise: String, state: RestActivityAttributes.ContentState,
                               isOver: Bool) -> some View {
        backdrop(
            VStack(spacing: 8) {
                HStack {
                    RestIslandLeading(exerciseName: exercise, stationHex: state.stationHex)
                    Spacer(minLength: 8)
                    RestIslandTrailing(endsAt: state.endsAt, isOver: isOver)
                }
                RestIslandBottom(nextLabel: state.nextLabel)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 18)
            .frame(width: 370)
            .background(.black)
            .clipShape(.rect(cornerRadius: 44, style: .continuous))
        )
    }

    static func compactIsland(state: RestActivityAttributes.ContentState) -> some View {
        backdrop(
            HStack {
                Image(systemName: "timer")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(RestActivityStyle.color(hex: state.stationHex))
                Spacer()
                RestIslandCompactCountdown(endsAt: state.endsAt, isOver: false)
            }
            .padding(.horizontal, 14)
            .frame(width: 250, height: 37)
            .background(.black)
            .clipShape(Capsule())
        )
    }
}
