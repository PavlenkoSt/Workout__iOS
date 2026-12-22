import ActivityKit
import Foundation

/// Shows the rest countdown outside the app (Lock Screen, Dynamic Island).
protocol RestActivityControlling {
    /// Starts the activity, or updates the one that runs for the same exercise.
    func show(exercise: String, endsAt: Date, nextLabel: String, stationHex: String)
    /// Ends the running activity at once.
    func end()
    /// Ends activities left over from an earlier run of the app.
    func endOrphans()
}

/// No activity at all: previews and tests that do not check the activity.
struct NoRestActivity: RestActivityControlling {
    func show(exercise: String, endsAt: Date, nextLabel: String, stationHex: String) {}
    func end() {}
    func endOrphans() {}
}

/// ActivityKit-backed rest activity. If the user turned Live Activities off, it does nothing;
/// the in-app ring and the rest notification still work.
final class RestActivityController: RestActivityControlling {
    static let shared = RestActivityController()

    /// How long "Rest over" stays up after the countdown reaches zero.
    static let restOverDuration: TimeInterval = 5

    private var activity: Activity<RestActivityAttributes>?
    /// Ends the activity when its rest runs out.
    private var expiry: Task<Void, Never>?

    func show(exercise: String, endsAt: Date, nextLabel: String, stationHex: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        expiry?.cancel()
        let state = RestActivityAttributes.ContentState(endsAt: endsAt, nextLabel: nextLabel,
                                                        stationHex: stationHex)
        // Past endsAt the system marks the content stale, and the views show "Rest over".
        let content = ActivityContent(state: state, staleDate: endsAt)
        if let current = activity, current.activityState == .active,
           current.attributes.exerciseName == exercise {
            Task { await current.update(content) }
        } else {
            end()
            do {
                activity = try Activity.request(
                    attributes: RestActivityAttributes(exerciseName: exercise),
                    content: content,
                    pushType: nil)
            } catch {
                print("Failed to start the rest activity: \(error)")
                return
            }
        }
        scheduleExpiry(content: content)
    }

    func end() {
        expiry?.cancel()
        expiry = nil
        guard let current = activity else { return }
        activity = nil
        Task { await current.end(nil, dismissalPolicy: .immediate) }
    }

    func endOrphans() {
        let currentID = activity?.id
        for orphan in Activity<RestActivityAttributes>.activities where orphan.id != currentID {
            Task { await orphan.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// At the end of the rest: re-render ("Rest over"), keep it up to 5 s, then remove it.
    /// A suspended app runs this late, when it comes back; the stale content covers the gap.
    private func scheduleExpiry(content: ActivityContent<RestActivityAttributes.ContentState>) {
        guard let current = activity else { return }
        let endsAt = content.state.endsAt
        expiry = Task { [weak self] in
            let untilEnd = endsAt.timeIntervalSinceNow
            if untilEnd > 0 { try? await Task.sleep(for: .seconds(untilEnd)) }
            guard !Task.isCancelled else { return }
            await current.update(content)
            let untilDismissal = endsAt.addingTimeInterval(Self.restOverDuration).timeIntervalSinceNow
            if untilDismissal > 0 { try? await Task.sleep(for: .seconds(untilDismissal)) }
            guard !Task.isCancelled else { return }
            await current.end(nil, dismissalPolicy: .immediate)
            if self?.activity?.id == current.id {
                self?.activity = nil
                self?.expiry = nil
            }
        }
    }

    /// What the athlete does after this rest: the next set of this card, else the next card.
    static func nextLabel(after card: WorkoutCard, nextCard: WorkoutCard?) -> String {
        if let step = card.currentStep {
            switch card.kind {
            case .reps: return "Next: \(step.target) \(step.target == 1 ? "rep" : "reps")"
            case .seconds: return "Next: \(step.target) s hold"
            case .session: return "Next: \(card.title)"
            }
        }
        if let nextCard { return "Next: \(nextCard.title)" }
        return "Last set done"
    }
}
