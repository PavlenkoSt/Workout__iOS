import CoreData
import Foundation
import os
import SwiftData
import WatchConnectivity

/// Sends the watch its application context.
protocol WatchContextSending {
    /// False on a device without watch support (iPad); nothing is sent then.
    var isSupported: Bool { get }
    func send(context: [String: Any]) throws
}

/// `WCSession.default` as a sender. Sends only once the session is active and a paired watch has the app.
struct WCSessionContextSender: WatchContextSending {
    private static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "watch")

    var isSupported: Bool { WCSession.isSupported() }

    func send(context: [String: Any]) throws {
        let session = WCSession.default
        // Activation, pairing and install send a new snapshot, so nothing is lost here.
        guard session.activationState == .activated else {
            Self.logger.debug("Snapshot not sent: session not activated (\(session.activationState.rawValue, privacy: .public))")
            return
        }
        guard session.isPaired else {
            Self.logger.debug("Snapshot not sent: no paired watch")
            return
        }
        guard session.isWatchAppInstalled else {
            Self.logger.debug("Snapshot not sent: the watch app is not installed")
            return
        }
        try session.updateApplicationContext(context)
    }
}

/// The phone end of the watch link: applies events from the watch and sends it snapshots.
/// Sends go out at most once per `debounce`, after launch, activation, reachability and
/// store changes, a Pro change and each applied event.
@MainActor
final class PhoneWatchSession: NSObject, WCSessionDelegate {
    typealias MakeSnapshot = @MainActor (_ isPro: Bool) -> WatchSnapshot?
    typealias Apply = @MainActor (WatchEvent) -> Bool
    typealias Sleep = @Sendable (Duration) async -> Void

    private nonisolated static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "watch")

    /// Copied into every snapshot.
    var isPro: Bool {
        didSet { if isPro != oldValue { snapshotNeeded() } }
    }

    private let sender: WatchContextSending
    private let session: WCSession?
    private let debounce: Duration
    private let sleep: Sleep
    private let notificationCenter: NotificationCenter
    private let observedContext: ModelContext?
    private let makeSnapshot: MakeSnapshot
    private let apply: Apply
    private var observers: [NSObjectProtocol] = []
    /// The debounced send in flight, if any (tests await it).
    private(set) var pendingSend: Task<Void, Never>?

    /// `session` is activated by `start()`; pass nil where `WCSession` is not supported, and in tests.
    /// `sleep` waits out the debounce (tests pass one that returns at once).
    init(sender: WatchContextSending, session: WCSession? = nil, isPro: Bool = false,
         debounce: Duration = .seconds(1), sleep: @escaping Sleep = { try? await Task.sleep(for: $0) },
         notificationCenter: NotificationCenter = .default, observedContext: ModelContext?,
         makeSnapshot: @escaping MakeSnapshot, apply: @escaping Apply) {
        self.sender = sender
        self.session = session
        self.isPro = isPro
        self.debounce = debounce
        self.sleep = sleep
        self.notificationCenter = notificationCenter
        self.observedContext = observedContext
        self.makeSnapshot = makeSnapshot
        self.apply = apply
        super.init()
    }

    /// The app's session: `WCSession.default` when supported, snapshots from `context`,
    /// events through `applier`.
    static func live(context: ModelContext, applier: WatchEventApplier, isPro: Bool) -> PhoneWatchSession {
        PhoneWatchSession(
            sender: WCSessionContextSender(),
            session: WCSession.isSupported() ? .default : nil,
            isPro: isPro,
            observedContext: context,
            makeSnapshot: { isPro in snapshot(in: context, isPro: isPro, now: Date()) },
            apply: { applier.apply($0) }
        )
    }

    /// Today through today + 6 and the GtG plans. nil, logged, when a fetch fails.
    static func snapshot(in context: ModelContext, isPro: Bool, now: Date,
                         calendar: Calendar = .current) -> WatchSnapshot? {
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: WatchSnapshotBuilder.dayCount, to: today) ?? today
        do {
            let days = try TrainingRepository(context: context).trainingDays(from: today, to: end)
            let plans = try GtgRepository(context: context).plans()
            return WatchSnapshotBuilder.make(days: days, gtgPlans: plans, isPro: isPro, now: now, calendar: calendar)
        } catch {
            logger.error("Failed to fetch the watch snapshot: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    deinit {
        observers.forEach(notificationCenter.removeObserver)
        pendingSend?.cancel()
    }

    /// Activates the session, observes store changes and sends the first snapshot. Call once.
    func start() {
        guard sender.isSupported else {
            Self.logger.info("Watch session not supported on this device")
            return
        }
        if let session {
            session.delegate = self
            session.activate()
            Self.logger.info("Watch session activating")
        }
        if observers.isEmpty {
            // Both post on any queue; `.main` delivers on the main thread.
            observers.append(notificationCenter.addObserver(
                forName: ModelContext.didSave, object: observedContext, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.snapshotNeeded() }
            })
            observers.append(notificationCenter.addObserver(
                forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.snapshotNeeded() }
            })
        }
        snapshotNeeded()
    }

    /// Sends a new snapshot after `debounce`; more calls before then send only one.
    func snapshotNeeded() {
        guard sender.isSupported else { return }
        pendingSend?.cancel()
        pendingSend = Task { [weak self, debounce, sleep] in
            await sleep(debounce)
            guard !Task.isCancelled else { return }
            self?.sendSnapshot()
        }
    }

    /// Decodes a `transferUserInfo` payload, then applies it on the main actor. Bad payloads are logged.
    /// Returns the main-actor work (tests await it); nil for a payload that does not decode.
    @discardableResult
    nonisolated func receive(userInfo: [String: Any]) -> Task<Void, Never>? {
        let event: WatchEvent
        do {
            event = try WatchEvent(userInfo: userInfo)
        } catch {
            Self.logger.error("Dropped a watch event that does not decode: \(String(describing: error), privacy: .public)")
            return nil
        }
        return Task { @MainActor [weak self] in
            self?.handle(event)
        }
    }

    private func handle(_ event: WatchEvent) {
        if apply(event) { snapshotNeeded() }
    }

    private func sendSnapshot() {
        guard let snapshot = makeSnapshot(isPro) else { return }
        do {
            try sender.send(context: snapshot.context())
        } catch {
            Self.logger.error("Failed to send the watch snapshot: \(String(describing: error), privacy: .public)")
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
        Task { @MainActor [weak self] in self?.snapshotNeeded() }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor [weak self] in self?.snapshotNeeded() }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        // A new pair or a fresh install of the watch app needs the current snapshot.
        Task { @MainActor [weak self] in self?.snapshotNeeded() }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        _ = receive(userInfo: userInfo)
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // The user switched watches: activate again for the new one.
        session.activate()
    }
}
