import SwiftData
@testable import Workout__iOS

@MainActor
enum TestModelContainer {
    static func make() throws -> ModelContainer {
        try ModelContainer(
            for: Schema(AppSchema.models),
            // `.none`: the app has iCloud entitlements, and the default (`.automatic`) would turn
            // CloudKit on for test stores too.
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }
}
