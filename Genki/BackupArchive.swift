import Foundation

/// Top-level `manifest.json` written inside every Genki backup archive (D-022, D-032).
nonisolated struct BackupManifest: Codable, Equatable, Sendable {
    static let currentFormatVersion = 1

    let formatVersion: Int
    let appVersion: String
    let createdAt: Date
    let recordCount: Int
    let recordsSHA256: String
    let assetSHA256ByPath: [String: String]
}

nonisolated enum BackupExportMode: Equatable, Sendable {
    case encrypted(password: String)
    case plain
}

/// Identifies a record whose backup attachment is missing or failed SHA-256 verification (D-031 Q-2).
nonisolated struct DamagedBackupRecord: Identifiable, Equatable, Sendable {
    let id: String
    let hospitalName: String
    let occurredAt: Date
    let missingOrCorruptAssets: [String]
}

/// User-selected batch strategy when one or more restored records share a `recordID`
/// with a local record whose content or attachments differ (D-031 Q-1).
nonisolated enum RestoreConflictStrategy: String, CaseIterable, Identifiable, Sendable {
    case keepLocal
    case overwriteWithBackup
    case keepNewer

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .keepLocal: "Keep Local Version"
        case .overwriteWithBackup: "Overwrite with Backup"
        case .keepNewer: "Keep Newer Modification"
        }
    }
}

nonisolated enum BackupError: LocalizedError, Equatable, Sendable {
    case emptyArchive
    case passwordTooShort(minimum: Int)
    case unsupportedFormat
    case passwordRequired
    case wrongPassword
    case unsupportedNewerVersion(found: Int, supported: Int)
    case corruptArchive
    case corruptAssets([DamagedBackupRecord])

    var errorDescription: String? {
        switch self {
        case .emptyArchive:
            return String(localized: "There are no health records to back up yet.")
        case .passwordTooShort(let minimum):
            return String(localized: "Backup password must be at least \(minimum) characters.")
        case .unsupportedFormat:
            return String(localized: "This file is not a valid Genki backup archive.")
        case .passwordRequired:
            return String(localized: "Please enter the backup password to unlock this file.")
        case .wrongPassword:
            return String(localized: "Incorrect password or damaged encrypted backup. No data was changed.")
        case .unsupportedNewerVersion:
            return String(
                localized: "This backup was created by a newer version of Genki. Please update Genki and try again."
            )
        case .corruptArchive:
            return String(localized: "This backup file is damaged or incomplete. No data was changed.")
        case .corruptAssets:
            return String(localized: "One or more attachments in this backup are missing or damaged.")
        }
    }
}

/// Pure, off-main-thread backup archive exporter (UC7, D-022, D-023, D-032, D-036).
nonisolated enum BackupExporter {
    static let minimumPasswordLength = 8
    static let manifestFileName = "manifest.json"
    static let recordsFileName = "records.json"

    static func exportAsync(
        packages: [HealthRecordTransferPackage],
        mode: BackupExportMode,
        appVersion: String = currentAppVersion(),
        now: Date = .now
    ) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try export(packages: packages, mode: mode, appVersion: appVersion, now: now)
        }.value
    }

    static func export(
        packages: [HealthRecordTransferPackage],
        mode: BackupExportMode,
        appVersion: String = currentAppVersion(),
        now: Date = .now
    ) throws -> Data {
        guard !packages.isEmpty else {
            throw BackupError.emptyArchive
        }
        if case .encrypted(let password) = mode, password.count < minimumPasswordLength {
            throw BackupError.passwordTooShort(minimum: minimumPasswordLength)
        }

        let sortedPackages = packages.sorted { $0.record.id < $1.record.id }
        let encoder = BackupJSONCoding.makeEncoder()
        let recordsData = try encoder.encode(sortedPackages.map(\.record))
        let recordsHash = BackupJSONCoding.sha256Hex(of: recordsData)
        let (assetHashes, assetEntries) = collectAssets(from: sortedPackages)

        let manifest = BackupManifest(
            formatVersion: BackupManifest.currentFormatVersion,
            appVersion: appVersion,
            createdAt: BackupJSONCoding.truncatedToMilliseconds(now),
            recordCount: sortedPackages.count,
            recordsSHA256: recordsHash,
            assetSHA256ByPath: assetHashes
        )
        let manifestData = try encoder.encode(manifest)

        let allEntries = [
            ZipEntry(path: manifestFileName, data: manifestData, compress: true),
            ZipEntry(path: recordsFileName, data: recordsData, compress: true),
        ] + assetEntries.sorted { $0.path < $1.path }

        let zipData = try StandardZipArchive.encode(allEntries)
        return try wrapContainer(zipData, mode: mode)
    }

    private static func collectAssets(
        from packages: [HealthRecordTransferPackage]
    ) -> ([String: String], [ZipEntry]) {
        var assetHashes: [String: String] = [:]
        var assetEntries: [ZipEntry] = []
        for package in packages {
            for asset in package.assets {
                let path = asset.metadata.fileName
                    ?? BackupMapper.assetFilePath(
                        attachmentID: asset.metadata.id,
                        contentType: asset.metadata.contentType
                    )
                assetHashes[path] = BackupJSONCoding.sha256Hex(of: asset.data)
                assetEntries.append(ZipEntry(path: path, data: asset.data, compress: false))
            }
        }
        return (assetHashes, assetEntries)
    }

    private static func wrapContainer(_ zipData: Data, mode: BackupExportMode) throws -> Data {
        switch mode {
        case .plain:
            return zipData
        case .encrypted(let password):
            return try EncryptedArchiveCodec.encrypt(zipData, password: password)
        }
    }

    static func defaultFileName(mode: BackupExportMode, now: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let ext = mode == .plain ? "zip" : "genkibackup"
        return "Genki-Backup-\(formatter.string(from: now)).\(ext)"
    }

    static func currentAppVersion() -> String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
}
