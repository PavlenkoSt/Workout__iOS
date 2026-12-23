import SwiftData
@testable import Workout__iOS

@MainActor
enum TestModelContainer {
    static func make() throws -> ModelContainer {
        try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}
