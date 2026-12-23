import Foundation
import os
import SwiftData

enum ContainerMode: Equatable {
    case cloudKit, localOnly
}

/// Opens the app store synced through the user's private iCloud database, or the same store file
/// without sync when the CloudKit container cannot load.
@MainActor
enum ModelContainerFactory {
    static let cloudKitContainerID = "iCloud.com.stanislav-pav.repstation"

    /// Tries `cloudKit` first, then `local`. Throws only when both fail.
    static func make(
        cloudKit: () throws -> ModelContainer = ModelContainerFactory.cloudKitContainer,
        local: () throws -> ModelContainer = ModelContainerFactory.localContainer
    ) throws -> (ModelContainer, ContainerMode) {
        do {
            return (try cloudKit(), .cloudKit)
        } catch {
            SyncLog.logger.error("CloudKit container failed, using local store: \(String(describing: error), privacy: .public)")
            return (try local(), .localOnly)
        }
    }

    static func cloudKitContainer() throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: cloudKitConfiguration())
    }

    static func localContainer() throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: localConfiguration())
    }

    // Both configurations keep the default name, so both open the store file of earlier versions.

    static func cloudKitConfiguration() -> ModelConfiguration {
        ModelConfiguration(schema: schema, cloudKitDatabase: .private(cloudKitContainerID))
    }

    static func localConfiguration() -> ModelConfiguration {
        ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .none)
    }

    private static var schema: Schema { Schema(AppSchema.models) }
}
