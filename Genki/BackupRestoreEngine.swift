import Foundation
import SwiftData

/// Verified, store-independent summary produced before touching SwiftData (UC8, D-031).
nonisolated struct BackupInspection: Equatable, Sendable {
    let manifest: BackupManifest
    let format: BackupContainerFormat
    let intactRecords: [HealthRecordTransferRecord]
    let intactAssetsByID: [String: Data]
    let damagedRecords: [DamagedBackupRecord]
    let newCount: Int
    let identicalCount: Int
    let conflictCount: Int

    var totalBackupRecords: Int {
        intactRecords.count + damagedRecords.count
    }

    var hasDamagedRecords: Bool {
        !damagedRecords.isEmpty
    }

    var hasConflicts: Bool {
        conflictCount > 0
    }

    var canRescueIntactRecords: Bool {
        hasDamagedRecords && !intactRecords.isEmpty
    }
}

nonisolated struct RestoreResult: Equatable, Sendable {
    let insertedCount: Int
    let updatedCount: Int
    let skippedCount: Int
    let skippedDamagedCount: Int
}

/// Inspects, verifies, and idempotently restores Genki backups (UC8, D-022, D-031, D-032).
enum BackupRestoreEngine {
    nonisolated static let maxMetadataBytes = 64 * 1024 * 1024

    nonisolated static func inspectAsync(
        archiveData: Data,
        password: String?,
        localRecords: [HealthRecordTransferRecord]
    ) async throws -> BackupInspection {
        try await Task.detached(priority: .userInitiated) {
            try inspect(archiveData: archiveData, password: password, localRecords: localRecords)
        }.value
    }

    nonisolated static func inspect(
        archiveData: Data,
        password: String?,
        localRecords: [HealthRecordTransferRecord]
    ) throws -> BackupInspection {
        guard let format = EncryptedArchiveCodec.detectFormat(of: archiveData) else {
            throw BackupError.unsupportedFormat
        }
        let zipData = try unwrapZipData(from: archiveData, format: format, password: password)
        let entries = try decodeZipEntries(zipData)
        let (manifest, records) = try verifyManifestAndRecords(in: entries)
        let verified = partitionIntactAndDamaged(records: records, manifest: manifest, entries: entries)
        let diff = classifyDiff(intact: verified.intactRecords, localRecords: localRecords)

        return BackupInspection(
            manifest: manifest,
            format: format,
            intactRecords: verified.intactRecords,
            intactAssetsByID: verified.assetsByID,
            damagedRecords: verified.damagedRecords,
            newCount: diff.newCount,
            identicalCount: diff.identicalCount,
            conflictCount: diff.conflictCount
        )
    }

    /// Applies a verified inspection to SwiftData. Fails closed if damaged assets
    /// exist unless the user explicitly confirmed rescue (`allowPartialRescue == true`).
    /// Never writes partial/image-missing records and never deletes local-only records.
    static func apply(
        _ inspection: BackupInspection,
        strategy: RestoreConflictStrategy = .keepLocal,
        allowPartialRescue: Bool = false,
        in context: ModelContext
    ) throws -> RestoreResult {
        if inspection.hasDamagedRecords, !allowPartialRescue {
            throw BackupError.corruptAssets(inspection.damagedRecords)
        }

        var localByID = try localRecordsByID(in: context)
        var inserted = 0
        var updated = 0
        var skipped = 0

        for incoming in inspection.intactRecords {
            if let existing = localByID[incoming.id] {
                let didUpdate = applyConflict(
                    existing: existing,
                    incoming: incoming,
                    inspection: inspection,
                    strategy: strategy,
                    in: context
                )
                updated += didUpdate ? 1 : 0
                skipped += didUpdate ? 0 : 1
            } else {
                let (record, attachments) = BackupMapper.makeRecord(
                    from: incoming,
                    assetsByID: inspection.intactAssetsByID
                )
                context.insert(record)
                attachments.forEach(context.insert)
                localByID[incoming.id] = record
                inserted += 1
            }
        }

        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }

        return RestoreResult(
            insertedCount: inserted,
            updatedCount: updated,
            skippedCount: skipped,
            skippedDamagedCount: inspection.damagedRecords.count
        )
    }

    private static func localRecordsByID(in context: ModelContext) throws -> [String: HealthRecord] {
        let existingRecords = try context.fetch(FetchDescriptor<HealthRecord>())
        return Dictionary(
            existingRecords.map { ($0.recordID.uuidString, $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private static func applyConflict(
        existing: HealthRecord,
        incoming: HealthRecordTransferRecord,
        inspection: BackupInspection,
        strategy: RestoreConflictStrategy,
        in context: ModelContext
    ) -> Bool {
        let localSnapshot = BackupMapper.makePackage(from: existing).record
        if BackupMapper.isSemanticallyEqual(localSnapshot, incoming) {
            return false
        }

        switch strategy {
        case .keepLocal:
            return false
        case .overwriteWithBackup:
            BackupMapper.overwrite(
                existing,
                with: incoming,
                assetsByID: inspection.intactAssetsByID,
                in: context
            )
            return true
        case .keepNewer:
            let localUpdated = BackupJSONCoding.epochMilliseconds(of: existing.updatedAt)
            let incomingUpdated = BackupJSONCoding.epochMilliseconds(of: incoming.updatedAt)
            guard incomingUpdated > localUpdated else {
                return false
            }
            BackupMapper.overwrite(
                existing,
                with: incoming,
                assetsByID: inspection.intactAssetsByID,
                in: context
            )
            return true
        }
    }
}

// MARK: - Verification & Partitioning

extension BackupRestoreEngine {
    private nonisolated struct PartitionedBackup {
        let intactRecords: [HealthRecordTransferRecord]
        let assetsByID: [String: Data]
        let damagedRecords: [DamagedBackupRecord]
    }

    private nonisolated struct DiffSummary {
        let newCount: Int
        let identicalCount: Int
        let conflictCount: Int
    }

    private nonisolated static func unwrapZipData(
        from archiveData: Data,
        format: BackupContainerFormat,
        password: String?
    ) throws -> Data {
        switch format {
        case .plainZip:
            return archiveData
        case .encryptedAEA:
            guard let password, !password.isEmpty else {
                throw BackupError.passwordRequired
            }
            do {
                return try EncryptedArchiveCodec.decrypt(archiveData, password: password)
            } catch EncryptedArchiveError.wrongPasswordOrCorrupted {
                throw BackupError.wrongPassword
            } catch {
                throw BackupError.corruptArchive
            }
        }
    }

    private nonisolated static func decodeZipEntries(_ zipData: Data) throws -> [String: Data] {
        do {
            return try StandardZipArchive.decode(zipData)
        } catch {
            throw BackupError.corruptArchive
        }
    }

    private nonisolated static func verifyManifestAndRecords(
        in entries: [String: Data]
    ) throws -> (BackupManifest, [HealthRecordTransferRecord]) {
        guard
            let manifestData = entries[BackupExporter.manifestFileName],
            let recordsData = entries[BackupExporter.recordsFileName],
            manifestData.count <= maxMetadataBytes,
            recordsData.count <= maxMetadataBytes
        else {
            throw BackupError.corruptArchive
        }

        let decoder = BackupJSONCoding.makeDecoder()
        let manifest = try decodeManifest(from: manifestData, decoder: decoder)
        let records = try decodeRecords(from: recordsData, manifest: manifest, decoder: decoder)
        return (manifest, records)
    }

    private nonisolated static func decodeManifest(
        from data: Data,
        decoder: JSONDecoder
    ) throws -> BackupManifest {
        let manifest: BackupManifest
        do {
            manifest = try decoder.decode(BackupManifest.self, from: data)
        } catch {
            throw BackupError.corruptArchive
        }
        if manifest.formatVersion > BackupManifest.currentFormatVersion {
            throw BackupError.unsupportedNewerVersion(
                found: manifest.formatVersion,
                supported: BackupManifest.currentFormatVersion
            )
        }
        guard manifest.formatVersion >= 1 else {
            throw BackupError.corruptArchive
        }
        return manifest
    }

    private nonisolated static func decodeRecords(
        from data: Data,
        manifest: BackupManifest,
        decoder: JSONDecoder
    ) throws -> [HealthRecordTransferRecord] {
        guard BackupJSONCoding.sha256Hex(of: data) == manifest.recordsSHA256 else {
            throw BackupError.corruptArchive
        }
        let records: [HealthRecordTransferRecord]
        do {
            records = try decoder.decode([HealthRecordTransferRecord].self, from: data)
        } catch {
            throw BackupError.corruptArchive
        }
        let canonical = try records.map { record -> HealthRecordTransferRecord in
            guard let normalized = BackupMapper.canonicalized(record) else {
                throw BackupError.corruptArchive
            }
            return normalized
        }
        let uniqueIDCount = Set(canonical.map(\.id)).count
        guard canonical.count == manifest.recordCount, uniqueIDCount == canonical.count else {
            throw BackupError.corruptArchive
        }
        return canonical
    }

    private nonisolated static func partitionIntactAndDamaged(
        records: [HealthRecordTransferRecord],
        manifest: BackupManifest,
        entries: [String: Data]
    ) -> PartitionedBackup {
        var intact: [HealthRecordTransferRecord] = []
        var assetsByID: [String: Data] = [:]
        var damaged: [DamagedBackupRecord] = []

        for record in records {
            let (recordAssets, badAssets) = verifyAssets(for: record, manifest: manifest, entries: entries)
            if badAssets.isEmpty {
                intact.append(record)
                assetsByID.merge(recordAssets) { _, newest in newest }
            } else {
                damaged.append(
                    DamagedBackupRecord(
                        id: record.id,
                        hospitalName: BackupMapper.fieldText(.institutionName, in: record),
                        occurredAt: record.occurredAt,
                        missingOrCorruptAssets: badAssets
                    )
                )
            }
        }
        return PartitionedBackup(intactRecords: intact, assetsByID: assetsByID, damagedRecords: damaged)
    }

    private nonisolated static func verifyAssets(
        for record: HealthRecordTransferRecord,
        manifest: BackupManifest,
        entries: [String: Data]
    ) -> ([String: Data], [String]) {
        var recordAssets: [String: Data] = [:]
        var badAssets: [String] = []
        for meta in record.attachments {
            let path = meta.fileName
                ?? BackupMapper.assetFilePath(attachmentID: meta.id, contentType: meta.contentType)
            if let bytes = verifiedAssetBytes(
                path: path,
                expectedMetaHash: meta.contentHash,
                manifest: manifest,
                entries: entries
            ) {
                recordAssets[meta.id] = bytes
            } else {
                badAssets.append(path)
            }
        }
        return (recordAssets, badAssets)
    }

    private nonisolated static func verifiedAssetBytes(
        path: String,
        expectedMetaHash: String?,
        manifest: BackupManifest,
        entries: [String: Data]
    ) -> Data? {
        guard
            let bytes = entries[path],
            let expectedHash = manifest.assetSHA256ByPath[path],
            BackupJSONCoding.sha256Hex(of: bytes) == expectedHash
        else {
            return nil
        }
        guard expectedMetaHash == nil || expectedMetaHash == expectedHash else {
            return nil
        }
        return bytes
    }

    private nonisolated static func classifyDiff(
        intact: [HealthRecordTransferRecord],
        localRecords: [HealthRecordTransferRecord]
    ) -> DiffSummary {
        let localByID = Dictionary(
            localRecords.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var newCount = 0
        var identicalCount = 0
        var conflictCount = 0

        for incoming in intact {
            guard let local = localByID[incoming.id] else {
                newCount += 1
                continue
            }
            if BackupMapper.isSemanticallyEqual(local, incoming) {
                identicalCount += 1
            } else {
                conflictCount += 1
            }
        }
        return DiffSummary(newCount: newCount, identicalCount: identicalCount, conflictCount: conflictCount)
    }
}
