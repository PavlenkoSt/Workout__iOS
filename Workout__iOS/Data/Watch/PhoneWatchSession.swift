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
        Self.logger.info("Sent the watch snapshot (\((context["snapshot"] as? Data)?.count ?? 0, privacy: .public) bytes)")
    }
}

/// The phone end of the watch link: applies events from the watch and sends it snapshots.
/// Made and started at app launch (also a launch with no scene), so the session is active at once.
/// Sends go out at most once per `debounce`, after launch, activation, reachability and
/// store changes, a Pro change and each applied event. The first send waits for the first
/// entitlement check, so a Pro user's watch never shows the Pro lock.
/// Events are applied one at a time in the order they arrive; events that arrive before the
/// applier is attached (the views make it later) wait in a saved buffer.
@MainActor
final class PhoneWatchSession: NSObject, WCSessionDelegate {
    typealias MakeSnapshot = @MainActor (_ isPro: Bool) -> WatchSnapshot?
    typealias Apply = @MainActor (WatchEvent) -> Bool
    typealias Sleep = @Sendable (Duration) async -> Void

    /// UserDefaults key of the events that arrived before `attach(apply:)`.
    static let bufferedEventsKey = "watch.bufferedEvents"

    private nonisolated static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "watch")

    /// Copied into every snapshot.
    var isPro: Bool {
        didSet { if isPro != oldValue { snapshotNeeded() } }
    }

    /// False until the first entitlement check is done; no snapshot goes out before that.
    private(set) var hasEntitlements: Bool

    private let sender: WatchContextSending
    private let session: WCSession?
    private let debounce: Duration
    private let sleep: Sleep
    private let notificationCenter: NotificationCenter
    private let observedContext: ModelContext?
    private let makeSnapshot: MakeSnapshot
    private let defaults: UserDefaults
    private var apply: Apply?
    private var observers: [NSObjectProtocol] = []
    /// Set when a send was asked for before the first entitlement check.
    private var sendHeld = false
    /// The debounced send in flight, if any (tests await it).
    private(set) var pendingSend: Task<Void, Never>?

    /// One serial queue of received payloads, drained by `consumer` on the main actor in arrival order.
    private enum Inbox: Sendable {
        case event(WatchEvent)
        case flush(CheckedContinuation<Void, Never>)
    }
    private nonisolated let inbox: AsyncStream<Inbox>.Continuation
    private var consumer: Task<Void, Never>?

    /// `session` is activated by `start()`; pass nil where `WCSession` is not supported, and in tests.
    /// `isPro` nil: not known yet, the first send waits for `entitlementsChecked(isPro:)`.
    /// `sleep` waits out the debounce (tests pass one that returns at once).
    /// `apply` nil: events wait until `attach(apply:)`.
    init(sender: WatchContextSending, session: WCSession? = nil, isPro: Bool?,
         debounce: Duration = .seconds(1), sleep: @escaping Sleep = { try? await Task.sleep(for: $0) },
         notificationCenter: NotificationCenter = .default, observedContext: ModelContext?,
         defaults: UserDefaults = .standard,
         makeSnapshot: @escaping MakeSnapshot, apply: Apply? = nil) {
        self.sender = sender
        self.session = session
        self.isPro = isPro ?? false
        self.hasEntitlements = isPro != nil
        self.debounce = debounce
        self.sleep = sleep
        self.notificationCenter = notificationCenter
        self.observedContext = observedContext
        self.defaults = defaults
        self.makeSnapshot = makeSnapshot
        self.apply = apply
        let (stream, inbox) = AsyncStream<Inbox>.makeStream()
        self.inbox = inbox
        super.init()
        consumer = Task { [weak self] in
            for await item in stream {
                switch item {
                case let .event(event): self?.handle(event)
                case let .flush(continuation): continuation.resume()
                }
            }
        }
    }

    /// The app's session: `WCSession.default` when supported, snapshots from `context`. Pro is not
    /// known yet, and the events wait for `attach(apply:)`.
    static func live(context: ModelContext, defaults: UserDefaults = .standard) -> PhoneWatchSession {
        PhoneWatchSession(
            sender: WCSessionContextSender(),
            session: WCSession.isSupported() ? .default : nil,
            isPro: nil,
            observedContext: context,
            defaults: defaults,
            makeSnapshot: { isPro in snapshot(in: context, isPro: isPro, now: Date(), defaults: defaults) }
        )
    }

    /// How many applied event ids go back to the watch in each snapshot.
    static let acknowledgedIDsLimit = 100

    /// Today through today + 6, the GtG plans and the newest applied event ids. nil, logged, when a fetch fails.
    static func snapshot(in context: ModelContext, isPro: Bool, now: Date, defaults: UserDefaults = .standard,
                         calendar: Calendar = .current) -> WatchSnapshot? {
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: WatchSnapshotBuilder.dayCount, to: today) ?? today
        let applied = (defaults.stringArray(forKey: WatchEventApplier.appliedIDsKey) ?? [])
            .suffix(acknowledgedIDsLimit)
            .compactMap(UUID.init(uuidString:))
        do {
            let days = try TrainingRepository(context: context).trainingDays(from: today, to: end)
            let plans = try GtgRepository(context: context).plans()
            return WatchSnapshotBuilder.make(days: days, gtgPlans: plans, isPro: isPro, now: now, calendar: calendar,
                                             appliedEventIDs: Array(applied))
        } catch {
            logger.error("Failed to fetch the watch snapshot: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    deinit {
        observers.forEach(notificationCenter.removeObserver)
        pendingSend?.cancel()
        inbox.finish()
        consumer?.cancel()
    }

    /// Starts applying events: first the buffered ones, in arrival order. Later calls replace `apply`.
    func attach(apply: @escaping Apply) {
        self.apply = apply
        let buffered = loadBuffered()
        guard !buffered.isEmpty else { return }
        defaults.removeObject(forKey: Self.bufferedEventsKey)
        Self.logger.info("Applying \(buffered.count, privacy: .public) buffered watch event(s)")
        var changed = false
        for event in buffered where apply(event) { changed = true }
        if changed { snapshotNeeded() }
    }

    /// The first (and each later) entitlement result. Releases a held first send.
    func entitlementsChecked(isPro: Bool) {
        let first = !hasEntitlements
        hasEntitlements = true
        self.isPro = isPro
        if first && sendHeld {
            sendHeld = false
            snapshotNeeded()
        }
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
    /// Before the first entitlement check the send is held, not dropped.
    func snapshotNeeded() {
        guard sender.isSupported else { return }
        guard hasEntitlements else {
            if !sendHeld { Self.logger.info("Holding the first watch snapshot until the entitlement check") }
            sendHeld = true
            return
        }
        pendingSend?.cancel()
        pendingSend = Task { [weak self, debounce, sleep] in
            await sleep(debounce)
            guard !Task.isCancelled else { return }
            self?.sendSnapshot()
        }
    }

    /// Decodes a `transferUserInfo` payload and queues it; the main actor applies queued events one at a
    /// time in arrival order. Bad payloads are logged. False for a payload that does not decode.
    @discardableResult
    nonisolated func receive(userInfo: [String: Any]) -> Bool {
        let event: WatchEvent
        do {
            event = try WatchEvent(userInfo: userInfo)
        } catch {
            Self.logger.error("Dropped a watch event that does not decode: \(String(describing: error), privacy: .public)")
            return false
        }
        inbox.yield(.event(event))
        return true
    }

    /// Returns once every event received before this call is handled (tests).
    func flushEvents() async {
        await withCheckedContinuation { continuation in
            inbox.yield(.flush(continuation))
        }
    }

    private func handle(_ event: WatchEvent) {
        guard let apply else {
            var buffered = loadBuffered()
            buffered.append(event)
            saveBuffered(buffered)
            Self.logger.info("Buffered a watch event until the app is ready to apply it")
            return
        }
        if apply(event) { snapshotNeeded() }
    }

    private func loadBuffered() -> [WatchEvent] {
        guard let data = defaults.data(forKey: Self.bufferedEventsKey) else { return [] }
        do {
            return try JSONDecoder().decode([WatchEvent].self, from: data)
        } catch {
            Self.logger.error("Dropped buffered watch events that do not decode: \(String(describing: error), privacy: .public)")
            defaults.removeObject(forKey: Self.bufferedEventsKey)
            return []
        }
    }

    private func saveBuffered(_ events: [WatchEvent]) {
        do {
            defaults.set(try JSONEncoder().encode(events), forKey: Self.bufferedEventsKey)
        } catch {
            Self.logger.error("Failed to buffer a watch event: \(String(describing: error), privacy: .public)")
        }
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
