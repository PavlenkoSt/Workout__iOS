import CoreData
import Foundation
import os
import SwiftData

enum SyncLog {
    static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "sync")
}

/// Runs `StoreMerger` when synced changes can have made duplicates: once at start, after each
/// remote store change, and when the app becomes active (so the 24-hour empty-day deletion
/// happens on a later launch). Bursts of triggers within `debounce` run one merge.
@MainActor
final class SyncMergeScheduler {
    typealias Merge = @MainActor (ModelContext) throws -> MergeReport

    private let context: ModelContext
    private let debounce: Duration
    private let notificationCenter: NotificationCenter
    private let merge: Merge
    private var observer: NSObjectProtocol?
    private var pending: Task<Void, Never>?

    init(context: ModelContext, debounce: Duration = .seconds(2),
         notificationCenter: NotificationCenter = .default,
         merge: @escaping Merge = { try StoreMerger.run(in: $0) }) {
        self.context = context
        self.debounce = debounce
        self.notificationCenter = notificationCenter
        self.merge = merge
    }

    deinit {
        if let observer { notificationCenter.removeObserver(observer) }
        pending?.cancel()
    }

    /// Merges now, then after each `NSPersistentStoreRemoteChange` (debounced). Call once.
    func start() {
        runMerge()
        guard observer == nil else { return }
        // The store posts on a background queue; `.main` delivers on the main thread.
        observer = notificationCenter.addObserver(
            forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleMerge() }
        }
    }

    /// Call when the scene becomes active.
    func sceneBecameActive() {
        scheduleMerge()
    }

    private func scheduleMerge() {
        pending?.cancel()
        pending = Task { [weak self, debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            self?.runMerge()
        }
    }

    private func runMerge() {
        do {
            let report = try merge(context)
            if !report.isEmpty {
                SyncLog.logger.info("Merged synced duplicates: \(String(describing: report), privacy: .public)")
            }
        } catch {
            SyncLog.logger.error("Merge failed: \(String(describing: error), privacy: .public)")
        }
    }
}
