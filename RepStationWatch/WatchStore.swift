import Foundation
import Observation
import os
import WatchConnectivity

/// The watch end of the watch link. Keeps the last phone snapshot on disk, applies the watch's own
/// events to it at once, and sends those events to the phone with `transferUserInfo`.
/// A new phone snapshot replaces the shown state with the watch's unacknowledged events of the last
/// hours applied on top (`WatchPendingEvents`), so an old snapshot never takes back a set logged here.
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
    @ObservationIgnored private let pendingFileURL: URL?
    /// The watch's own events the phone has not acknowledged yet. Saved after each change.
    @ObservationIgnored private var pending = WatchPendingEvents()
    @ObservationIgnored private let session: WCSession?
    @ObservationIgnored private var started = false
    /// Events made before the session finished activating. `transferUserInfo` owns them after that.
    @ObservationIgnored private var awaitingActivation: [WatchEvent] = []

    /// `fileURL` nil keeps the snapshot in memory only; `session` nil sends nothing (previews, debug samples).
    init(snapshot: WatchSnapshot? = nil, fileURL: URL?, pendingFileURL: URL? = nil, session: WCSession?) {
        self.snapshot = snapshot
        self.phoneGeneratedAt = snapshot?.generatedAt
        self.fileURL = fileURL
        self.pendingFileURL = pendingFileURL
        self.session = session
        super.init()
        // Read the saved snapshot before the first frame, so the "no snapshot" text does not flash.
        if snapshot == nil { load() }
        loadPending()
    }

    static func live() -> WatchStore {
        #if DEBUG
        if let sample = DebugWatchLaunch.sample {
            let store = WatchStore(snapshot: sample, fileURL: nil, session: nil)
            if let delay = DebugWatchLaunch.replaySampleAfter {
                // The same plan as an older phone snapshot that has not seen the watch's events yet.
                var old = sample
                old.generatedAt = sample.generatedAt.addingTimeInterval(-60)
                Task { @MainActor [weak store] in
                    try? await Task.sleep(for: .seconds(delay))
                    Self.logger.info("Debug: showing an old sample snapshot")
                    store?.replace(with: old)
                }
            }
            return store
        }
        if DebugWatchLaunch.noSnapshot {
            return WatchStore(fileURL: nil, session: nil)
        }
        #endif
        return WatchStore(fileURL: supportFileURL("watch-snapshot.json"),
                          pendingFileURL: supportFileURL("watch-pending-events.json"),
                          session: WCSession.isSupported() ? .default : nil)
    }

    private static func supportFileURL(_ name: String) -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(name)
    }

    /// Activates the session. Later calls do nothing.
    func start() {
        guard !started else { return }
        started = true
        guard let session else { return }
        session.delegate = self
        session.activate()
    }

    /// The snapshot to show at `now`. GtG counts from an earlier day read 0 until today's snapshot arrives.
    func snapshot(at now: Date) -> WatchSnapshot? {
        snapshot?.rolledOver(to: now)
    }

    /// True when the last phone snapshot does not reach `now` (made 7 or more days ago).
    func isPlanOutdated(at now: Date) -> Bool {
        guard let phoneGeneratedAt else { return false }
        return WatchSnapshot.isOutdated(phoneGeneratedAt: phoneGeneratedAt, at: now)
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

    /// Applies the event to the shown snapshot once, saves it, keeps it until the phone acknowledges it,
    /// and sends it to the phone.
    func send(_ kind: WatchEvent.Kind, at now: Date = Date()) {
        let event = WatchEvent(eventID: UUID(), at: now, kind: kind)
        if let snapshot {
            self.snapshot = snapshot.rolledOver(to: now).applying(event)
            save()
        }
        let before = pending
        pending.add(event)
        if pending != before { savePending() }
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

    /// Shows a phone snapshot with the watch's unacknowledged events applied on top, unless it is the
    /// one already shown (`WatchSnapshot.shouldReplace`).
    private func replace(with phoneSnapshot: WatchSnapshot, now: Date = Date()) {
        guard WatchSnapshot.shouldReplace(shownPhoneGeneratedAt: phoneGeneratedAt, with: phoneSnapshot) else { return }
        let before = pending
        snapshot = pending.merge(phoneSnapshot, now: now)
        phoneGeneratedAt = phoneSnapshot.generatedAt
        save()
        if pending != before { savePending() }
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

    private func loadPending() {
        guard let pendingFileURL, FileManager.default.fileExists(atPath: pendingFileURL.path) else { return }
        do {
            pending = try WatchPendingEvents(data: Data(contentsOf: pendingFileURL))
        } catch {
            Self.logger.error("Failed to read the pending watch events: \(String(describing: error), privacy: .public)")
        }
    }

    private func savePending() {
        guard let pendingFileURL else { return }
        do {
            try FileManager.default.createDirectory(at: pendingFileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try pending.encoded().write(to: pendingFileURL, options: .atomic)
        } catch {
            Self.logger.error("Failed to save the pending watch events: \(String(describing: error), privacy: .public)")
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
