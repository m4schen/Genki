import Foundation
import SwiftData
import SwiftUI

/// Where the archive lives: one SwiftData store on the device, with CloudKit
/// off (D-001), complete lock-screen file protection (T-021, D-012, D-036), and
/// versioned schema migration enabled (T-007, D-007).
enum GenkiStore {
    typealias ProtectionApplier = (URL, FileProtectionType) throws -> Void

    static func makeContainer(
        inMemory: Bool = false,
        storeURL: URL? = nil,
        fileManager: FileManager = .default,
        applyProtection: ProtectionApplier? = nil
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

        if !configuration.isStoredInMemoryOnly {
            try applyCompleteFileProtection(
                toStoreAt: configuration.url,
                fileManager: fileManager,
                applyProtection: applyProtection
            )
        }

        let container = try ModelContainer(
            for: schema,
            migrationPlan: GenkiSchemaMigrationPlan.self,
            configurations: [configuration]
        )

        if !configuration.isStoredInMemoryOnly {
            try applyCompleteFileProtection(
                toStoreAt: configuration.url,
                fileManager: fileManager,
                applyProtection: applyProtection
            )
        }

        return container
    }

    /// Idempotently upgrades the SwiftData store, its WAL/SHM sidecars, and
    /// external-storage attachment blobs to `NSFileProtectionComplete` so stores
    /// created before T-021 also become unreadable while the device is locked (D-012, D-036).
    ///
    /// Vanished transient files (`fileNoSuchFile` / `ENOENT`, e.g. a SQLite WAL
    /// unlinked during checkpoint) are ignored so launch is never trapped on
    /// `StoreUnavailableView`, while permission or I/O errors still propagate.
    static func applyCompleteFileProtection(
        toStoreAt storeURL: URL,
        fileManager: FileManager = .default,
        applyProtection: ProtectionApplier? = nil
    ) throws {
        let applier: ProtectionApplier = applyProtection ?? { url, protection in
            try fileManager.setAttributes(
                [.protectionKey: protection],
                ofItemAtPath: url.path
            )
        }
        for url in storeRelatedURLs(for: storeURL, fileManager: fileManager) {
            do {
                try applier(url, .complete)
            } catch where isFileMissingError(error) {
                continue
            }
        }
    }

    private static func isFileMissingError(_ error: any Error) -> Bool {
        if let cocoa = error as? CocoaError, cocoa.code == .fileNoSuchFile {
            return true
        }
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain, nsError.code == CocoaError.fileNoSuchFile.rawValue {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain, nsError.code == Int(POSIXErrorCode.ENOENT.rawValue) {
            return true
        }
        return false
    }

    private static func storeRelatedURLs(
        for storeURL: URL,
        fileManager: FileManager
    ) -> [URL] {
        var urls: [URL] = []
        let primary = [
            storeURL,
            URL(fileURLWithPath: storeURL.path + "-wal"),
            URL(fileURLWithPath: storeURL.path + "-shm"),
        ]
        for url in primary where fileManager.fileExists(atPath: url.path) {
            urls.append(url)
        }

        let baseName = storeURL.deletingPathExtension().lastPathComponent
        let supportDir = storeURL
            .deletingLastPathComponent()
            .appendingPathComponent(".\(baseName)_SUPPORT", isDirectory: true)
        if fileManager.fileExists(atPath: supportDir.path) {
            urls.append(supportDir)
            if let enumerator = fileManager.enumerator(
                at: supportDir,
                includingPropertiesForKeys: nil
            ) {
                for case let itemURL as URL in enumerator {
                    urls.append(itemURL)
                }
            }
        }
        return urls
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
