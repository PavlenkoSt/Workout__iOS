import Foundation
import Observation
import os
import WatchConnectivity

/// The watch end of the watch link. Keeps the last phone snapshot on disk, applies the watch's own
/// events to it at once, and sends those events to the phone with `transferUserInfo`.
/// The next phone snapshot replaces the shown state, so an event is applied on the watch only once.
@MainActor
@Observable
final class WatchStore: NSObject, WCSessionDelegate {
    private nonisolated static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "watch")

    /// What is on disk: the shown snapshot and the `generatedAt` of the phone snapshot it came from.
    /// `snapshot.generatedAt` can differ: a day change on the watch moves it to the new day.
    private struct Saved: Codable {
        var snapshot: WatchSnapshot
        var phoneGeneratedAt: Date
    }

    /// The last phone snapshot with the watch's own events applied. nil before the first one arrives.
    private(set) var snapshot: WatchSnapshot?

    @ObservationIgnored private var phoneGeneratedAt: Date?
    @ObservationIgnored private let fileURL: URL?
    @ObservationIgnored private let session: WCSession?
    @ObservationIgnored private var started = false
    /// Events made before the session finished activating. `transferUserInfo` owns them after that.
    @ObservationIgnored private var awaitingActivation: [WatchEvent] = []

    /// `fileURL` nil keeps the snapshot in memory only; `session` nil sends nothing (previews, debug samples).
    init(snapshot: WatchSnapshot? = nil, fileURL: URL?, session: WCSession?) {
        self.snapshot = snapshot
        self.phoneGeneratedAt = snapshot?.generatedAt
        self.fileURL = fileURL
        self.session = session
        super.init()
    }

    static func live() -> WatchStore {
        #if DEBUG
        if let sample = DebugWatchLaunch.sample {
            return WatchStore(snapshot: sample, fileURL: nil, session: nil)
        }
        if DebugWatchLaunch.noSnapshot {
            return WatchStore(fileURL: nil, session: nil)
        }
        #endif
        return WatchStore(fileURL: defaultFileURL, session: WCSession.isSupported() ? .default : nil)
    }

    private static var defaultFileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("watch-snapshot.json")
    }

    /// Loads the saved snapshot and activates the session. Later calls do nothing.
    func start() {
        guard !started else { return }
        started = true
        if snapshot == nil { load() }
        guard let session else { return }
        session.delegate = self
        session.activate()
    }

    /// The snapshot to show at `now`. GtG counts from an earlier day read 0 until today's snapshot arrives.
    func snapshot(at now: Date) -> WatchSnapshot? {
        snapshot?.rolledOver(to: now)
    }

    // MARK: Events

    func logSet(exerciseID: String, stepIndex: Int, value: Int) {
        send(.logSet(exerciseID: exerciseID, stepIndex: stepIndex, value: value))
    }

    func logHold(exerciseID: String, stepIndex: Int, seconds: Int) {
        send(.logHold(exerciseID: exerciseID, stepIndex: stepIndex, seconds: seconds))
    }

    func undo(exerciseID: String, stepIndex: Int) {
        send(.undo(exerciseID: exerciseID, stepIndex: stepIndex))
    }

    func logGtg(planID: String, value: Int) {
        send(.gtgLog(planID: planID, value: value))
    }

    /// Applies the event to the shown snapshot once, saves it, and sends it to the phone.
    func send(_ kind: WatchEvent.Kind, at now: Date = Date()) {
        let event = WatchEvent(eventID: UUID(), at: now, kind: kind)
        if let snapshot {
            self.snapshot = snapshot.rolledOver(to: now).applying(event)
            save()
        }
        transfer(event)
    }

    private func transfer(_ event: WatchEvent) {
        guard let session else { return }
        guard session.activationState == .activated else {
            awaitingActivation.append(event)
            return
        }
        do {
            session.transferUserInfo(try event.userInfo())
        } catch {
            Self.logger.error("Failed to encode a watch event: \(String(describing: error), privacy: .public)")
        }
    }

    private func sendAwaitingEvents() {
        let events = awaitingActivation
        awaitingActivation = []
        events.forEach(transfer)
    }

    // MARK: Snapshots

    /// Shows a phone snapshot. The same phone snapshot again (for example at activation) changes nothing,
    /// so the watch's own events stay applied until the phone sends a newer snapshot.
    private func replace(with phoneSnapshot: WatchSnapshot) {
        guard phoneSnapshot.generatedAt != phoneGeneratedAt else { return }
        snapshot = phoneSnapshot
        phoneGeneratedAt = phoneSnapshot.generatedAt
        save()
    }

    /// Decodes an application context on the delegate queue, then shows it on the main actor.
    private nonisolated func receive(context: [String: Any]) {
        let decoded: WatchSnapshot
        do {
            decoded = try WatchSnapshot(context: context)
        } catch {
            Self.logger.error("Dropped a watch snapshot that does not decode: \(String(describing: error), privacy: .public)")
            return
        }
        Task { @MainActor [weak self] in self?.replace(with: decoded) }
    }

    private func load() {
        guard let fileURL, FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let saved = try JSONDecoder().decode(Saved.self, from: Data(contentsOf: fileURL))
            snapshot = saved.snapshot
            phoneGeneratedAt = saved.phoneGeneratedAt
        } catch {
            Self.logger.error("Failed to read the saved watch snapshot: \(String(describing: error), privacy: .public)")
        }
    }

    private func save() {
        guard let fileURL, let snapshot, let phoneGeneratedAt else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(Saved(snapshot: snapshot, phoneGeneratedAt: phoneGeneratedAt))
            try data.write(to: fileURL, options: .atomic)
        } catch {
            Self.logger.error("Failed to save the watch snapshot: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: WCSessionDelegate (called on a background queue)

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        if let error {
            Self.logger.error("Watch session activation failed: \(String(describing: error), privacy: .public)")
        } else {
            Self.logger.info("Watch session activated: \(activationState.rawValue, privacy: .public)")
        }
        let context = session.receivedApplicationContext
        if !context.isEmpty { receive(context: context) }
        Task { @MainActor [weak self] in self?.sendAwaitingEvents() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        receive(context: applicationContext)
    }
}

extension WatchSnapshot {
    /// The snapshot as of `now`: when it was made on an earlier day, today's GtG counts are 0
    /// and `generatedAt` moves to `now`, so a set logged now counts for today.
    func rolledOver(to now: Date, calendar: Calendar = .current) -> WatchSnapshot {
        guard DayKey.string(for: generatedAt, calendar: calendar) != DayKey.string(for: now, calendar: calendar) else {
            return self
        }
        var result = self
        result.generatedAt = now
        for index in result.gtgPlans.indices {
            result.gtgPlans[index].todayTotal = 0
            result.gtgPlans[index].setsToday = 0
        }
        return result
    }
}
