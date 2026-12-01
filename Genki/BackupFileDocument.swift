import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// Custom exported UTType for password-encrypted Genki backups (`.genkibackup`, D-023, D-036).
    nonisolated static let genkiBackup = UTType(
        exportedAs: "com.yikmingchen.genki.backup",
        conformingTo: .data
    )
}

/// SwiftUI `FileDocument` wrapper for exporting `.genkibackup` and `.zip` archives.
struct BackupFileDocument: FileDocument {
    nonisolated static var readableContentTypes: [UTType] { [.genkiBackup, .zip] }
    nonisolated static var writableContentTypes: [UTType] { [.genkiBackup, .zip] }

    let data: Data

    nonisolated init(data: Data = Data()) {
        self.data = data
    }

    nonisolated init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw BackupError.corruptArchive
        }
        self.data = contents
    }

    nonisolated func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Reads user-selected backup files (from `fileImporter` or `onOpenURL`) using
/// security-scoped access and file coordination off the main actor.
nonisolated enum BackupFileReader {
    static func readArchiveDataAsync(from url: URL) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try readArchiveData(from: url)
        }.value
    }

    static func readArchiveData(from url: URL) throws -> Data {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }

        var coordinatorError: NSError?
        var readResult: Result<Data, Error>?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinatorError) { fileURL in
            readResult = Result { try Data(contentsOf: fileURL, options: [.mappedIfSafe]) }
        }
        if let coordinatorError {
            throw coordinatorError
        }
        guard let readResult else {
            throw BackupError.corruptArchive
        }
        return try readResult.get()
    }
}
