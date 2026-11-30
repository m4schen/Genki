import SwiftData
import SwiftUI

/// Where the archive lives: one SwiftData store on the device, with CloudKit
/// off (D-001) and versioned schema migration enabled (T-007, D-007).
/// The app and the tests both open it through here, so they use the same schema.
enum GenkiStore {
    static func makeContainer(
        inMemory: Bool = false,
        storeURL: URL? = nil
    ) throws -> ModelContainer {
        let schema = Schema(versionedSchema: GenkiSchemaV1.self)
        let configuration: ModelConfiguration
        if let storeURL {
            configuration = ModelConfiguration(
                schema: schema,
                url: storeURL,
                cloudKitDatabase: .none
            )
        } else {
            configuration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: inMemory,
                cloudKitDatabase: .none
            )
        }
        return try ModelContainer(
            for: schema,
            migrationPlan: GenkiSchemaMigrationPlan.self,
            configurations: [configuration]
        )
    }
}

/// Shown when the store can't be opened, for example after a failed
/// migration. The app explains the problem instead of crashing on every
/// launch, and it doesn't touch the data on disk (non-negotiable 3).
struct StoreUnavailableView: View {
    let error: any Error

    var body: some View {
        ContentUnavailableView {
            Label("Unable to Open Health Records", systemImage: "exclamationmark.triangle")
        } description: {
            Text(
                """
                Your records are still saved on this device and have not been deleted. \
                Please reopen the app; if the issue persists, update to the latest version.
                """
            )
            Text(error.localizedDescription)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
