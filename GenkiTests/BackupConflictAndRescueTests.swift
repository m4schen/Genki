import Foundation
import SwiftData
import Testing
@testable import Genki

/// Tests for D-031 Q-1 conflict strategies (including attachments), D-031 Q-2 fail-closed & rescue,
/// and UUID canonicalization during restore (T-014, UC8).
struct BackupConflictAndRescueTests {
    private func exportPackages(from context: ModelContext) throws -> [HealthRecordTransferPackage] {
        try context.fetch(FetchDescriptor<HealthRecord>()).map(BackupMapper.makePackage(from:))
    }

    private struct AttachmentFixture {
        let id: UUID
        let order: Int
        let bytes: Data
    }

    private func makeSingleRecordBackup(
        recordID: UUID,
        updatedAt: Date,
        hospital: String,
        diagnosis: String,
        attachments: [AttachmentFixture] = []
    ) throws -> Data {
        let source = try TestStore.makeContainer()
        let record = HealthRecord(
            recordID: recordID,
            updatedAt: updatedAt,
            hospitalName: hospital,
            diagnosisOrConclusion: diagnosis
        )
        source.mainContext.insert(record)
        for item in attachments {
            source.mainContext.insert(
                RecordAttachment(attachmentID: item.id, sortOrder: item.order, data: item.bytes, record: record)
            )
        }
        try source.mainContext.save()
        return try BackupExporter.export(packages: try exportPackages(from: source.mainContext), mode: .plain)
    }

    @Test("D-031 Q-1 keepLocal, keepNewer (older backup), and overwriteWithBackup preserve local-only records")
    func conflictResolutionWithOlderBackup() throws {
        let sharedID = UUID()
        let olderDate = Date(timeIntervalSince1970: 1_772_668_800)
        let newerDate = Date(timeIntervalSince1970: 1_772_755_200)
        let backupZip = try makeSingleRecordBackup(
            recordID: sharedID,
            updatedAt: olderDate,
            hospital: "Backup Hospital",
            diagnosis: "Original Backup Diagnosis"
        )

        let device = try TestStore.makeContainer()
        let localEdited = HealthRecord(
            recordID: sharedID,
            updatedAt: newerDate,
            hospitalName: "Local Edited Hospital",
            diagnosisOrConclusion: "Accidental Local Edit"
        )
        device.mainContext.insert(localEdited)
        device.mainContext.insert(HealthRecord(hospitalName: "Local-Only Clinic"))
        try device.mainContext.save()

        let inspection = try BackupRestoreEngine.inspect(
            archiveData: backupZip,
            password: nil,
            localRecords: try exportPackages(from: device.mainContext).map(\.record)
        )
        #expect(inspection.conflictCount == 1)

        let keepLocal = try BackupRestoreEngine.apply(inspection, strategy: .keepLocal, in: device.mainContext)
        let keepNewer = try BackupRestoreEngine.apply(inspection, strategy: .keepNewer, in: device.mainContext)
        #expect(keepLocal.skippedCount == 1 && keepNewer.updatedCount == 0)
        #expect(localEdited.diagnosisOrConclusion == "Accidental Local Edit")

        let overwrite = try BackupRestoreEngine.apply(
            inspection,
            strategy: .overwriteWithBackup,
            in: device.mainContext
        )
        #expect(overwrite.updatedCount == 1)
        #expect(localEdited.diagnosisOrConclusion == "Original Backup Diagnosis")
        #expect(try device.mainContext.fetchCount(FetchDescriptor<HealthRecord>()) == 2)

        let recheck = try BackupRestoreEngine.inspect(
            archiveData: backupZip,
            password: nil,
            localRecords: try exportPackages(from: device.mainContext).map(\.record)
        )
        #expect(!recheck.hasConflicts && recheck.identicalCount == 1)
    }

    @Test("D-031 Q-1 attachment-only conflict and overwrite replace persisted attachments with zero orphans")
    func attachmentConflictDetectionAndOverwriteReplacesAttachmentsCleanly() throws {
        let (sharedID, attA, attB, attC) = (UUID(), UUID(), UUID(), UUID())
        let olderDate = Date(timeIntervalSince1970: 1_772_668_800)
        let newerDate = Date(timeIntervalSince1970: 1_772_755_200)
        let backupZip = try makeSingleRecordBackup(
            recordID: sharedID,
            updatedAt: newerDate,
            hospital: "Same Hospital",
            diagnosis: "Same Diagnosis",
            attachments: [
                AttachmentFixture(id: attA, order: 0, bytes: Data([0xAA, 0xBB, 0xCC])),
                AttachmentFixture(id: attC, order: 1, bytes: Data([0xDD, 0xEE])),
            ]
        )

        let device = try TestStore.makeContainer()
        let localRecord = HealthRecord(
            recordID: sharedID,
            updatedAt: olderDate,
            hospitalName: "Same Hospital",
            diagnosisOrConclusion: "Same Diagnosis"
        )
        device.mainContext.insert(localRecord)
        device.mainContext.insert(
            RecordAttachment(attachmentID: attA, sortOrder: 0, data: Data([0x01, 0x02]), record: localRecord)
        )
        device.mainContext.insert(
            RecordAttachment(attachmentID: attB, sortOrder: 1, data: Data([0x03, 0x04]), record: localRecord)
        )
        try device.mainContext.save()

        let inspection = try BackupRestoreEngine.inspect(
            archiveData: backupZip,
            password: nil,
            localRecords: try exportPackages(from: device.mainContext).map(\.record)
        )
        #expect(inspection.conflictCount == 1 && inspection.identicalCount == 0)

        let keepLocal = try BackupRestoreEngine.apply(inspection, strategy: .keepLocal, in: device.mainContext)
        #expect(keepLocal.skippedCount == 1)
        #expect(try device.mainContext.fetchCount(FetchDescriptor<RecordAttachment>()) == 2)

        let keepNewer = try BackupRestoreEngine.apply(inspection, strategy: .keepNewer, in: device.mainContext)
        #expect(keepNewer.updatedCount == 1)
        #expect(try device.mainContext.fetchCount(FetchDescriptor<RecordAttachment>()) == 2)
        let sorted = localRecord.attachments.sorted { $0.sortOrder < $1.sortOrder }
        #expect(sorted.map(\.attachmentID) == [attA, attC])
        #expect(sorted.map(\.imageData) == [Data([0xAA, 0xBB, 0xCC]), Data([0xDD, 0xEE])])

        let recheck = try BackupRestoreEngine.inspect(
            archiveData: backupZip,
            password: nil,
            localRecords: try exportPackages(from: device.mainContext).map(\.record)
        )
        #expect(!recheck.hasConflicts && recheck.identicalCount == 1)
    }

    @Test("D-031 Q-2 corrupt asset fails closed by default and rescues only intact records when explicitly confirmed")
    func corruptAssetFailClosedAndPartialRescue() throws {
        let source = try TestStore.makeContainer()
        let intactRecord = HealthRecord(hospitalName: "Intact Hospital")
        let intactImage = RecordAttachment(sortOrder: 0, data: Data([1, 2, 3, 4]), record: intactRecord)
        let damagedRecord = HealthRecord(hospitalName: "Damaged Hospital")
        let damagedImage = RecordAttachment(sortOrder: 0, data: Data([9, 8, 7, 6]), record: damagedRecord)
        [intactRecord, damagedRecord].forEach(source.mainContext.insert)
        [intactImage, damagedImage].forEach(source.mainContext.insert)
        try source.mainContext.save()

        let validZip = try BackupExporter.export(packages: try exportPackages(from: source.mainContext), mode: .plain)
        var entries = try StandardZipArchive.decode(validZip)
        let damagedPath = BackupMapper.assetFilePath(
            attachmentID: damagedImage.attachmentID.uuidString,
            contentType: damagedImage.contentType
        )
        entries[damagedPath] = Data([0, 0, 0, 0])
        let tamperedZip = try StandardZipArchive.encode(
            entries.map { ZipEntry(path: $0.key, data: $0.value, compress: $0.key.hasSuffix(".json")) }
        )

        let inspection = try BackupRestoreEngine.inspect(archiveData: tamperedZip, password: nil, localRecords: [])
        #expect(inspection.hasDamagedRecords && inspection.damagedRecords.count == 1)
        #expect(inspection.damagedRecords.first?.hospitalName == "Damaged Hospital")
        #expect(inspection.intactRecords.count == 1 && inspection.canRescueIntactRecords)

        let target = try TestStore.makeContainer()
        #expect(throws: BackupError.corruptAssets(inspection.damagedRecords)) {
            _ = try BackupRestoreEngine.apply(inspection, allowPartialRescue: false, in: target.mainContext)
        }
        #expect(try target.mainContext.fetchCount(FetchDescriptor<HealthRecord>()) == 0)

        let rescueResult = try BackupRestoreEngine.apply(inspection, allowPartialRescue: true, in: target.mainContext)
        #expect(rescueResult.insertedCount == 1 && rescueResult.skippedDamagedCount == 1)
        let restored = try target.mainContext.fetch(FetchDescriptor<HealthRecord>())
        #expect(restored.map(\.hospitalName) == ["Intact Hospital"])
        #expect(restored.first?.attachments.first?.imageData == Data([1, 2, 3, 4]))
    }

    @Test("D-031 Q-2 missing asset in an all-damaged backup fails closed with rescue disabled")
    func missingAssetInAllDamagedBackupDisablesRescue() throws {
        let recordID = UUID()
        let attachmentID = UUID()
        let validZip = try makeSingleRecordBackup(
            recordID: recordID,
            updatedAt: Date(timeIntervalSince1970: 1_772_668_800),
            hospital: "Only Record Hospital",
            diagnosis: "Checkup",
            attachments: [AttachmentFixture(id: attachmentID, order: 0, bytes: Data([5, 6, 7]))]
        )

        var entries = try StandardZipArchive.decode(validZip)
        let assetPath = BackupMapper.assetFilePath(attachmentID: attachmentID.uuidString, contentType: "public.jpeg")
        entries.removeValue(forKey: assetPath)
        let missingAssetZip = try StandardZipArchive.encode(
            entries.map { ZipEntry(path: $0.key, data: $0.value, compress: $0.key.hasSuffix(".json")) }
        )

        let damagedInspection = try BackupRestoreEngine.inspect(
            archiveData: missingAssetZip,
            password: nil,
            localRecords: []
        )
        #expect(damagedInspection.hasDamagedRecords)
        #expect(!damagedInspection.canRescueIntactRecords)
    }

    @Test("Lowercase UUIDs in an externally formatted archive canonicalize idempotently")
    func lowercaseUUIDsCanonicalizeIdempotently() throws {
        let recordID = UUID()
        let attachmentID = UUID()
        let validZip = try makeSingleRecordBackup(
            recordID: recordID,
            updatedAt: Date(timeIntervalSince1970: 1_772_668_800),
            hospital: "Canonical Hospital",
            diagnosis: "Checkup",
            attachments: [AttachmentFixture(id: attachmentID, order: 0, bytes: Data([5, 6, 7]))]
        )

        var entries = try StandardZipArchive.decode(validZip)
        let recordsEntry = try #require(entries["records.json"])
        let rawRecords = try #require(String(data: recordsEntry, encoding: .utf8))
        let lowerRecords = Data(
            rawRecords.replacingOccurrences(of: recordID.uuidString, with: recordID.uuidString.lowercased()).utf8
        )
        let manifestEntry = try #require(entries["manifest.json"])
        let orig = try BackupJSONCoding.makeDecoder().decode(BackupManifest.self, from: manifestEntry)
        let manifest = BackupManifest(
            formatVersion: orig.formatVersion,
            appVersion: orig.appVersion,
            createdAt: orig.createdAt,
            recordCount: orig.recordCount,
            recordsSHA256: BackupJSONCoding.sha256Hex(of: lowerRecords),
            assetSHA256ByPath: orig.assetSHA256ByPath
        )
        entries["records.json"] = lowerRecords
        entries["manifest.json"] = try BackupJSONCoding.makeEncoder().encode(manifest)
        let lowerZip = try StandardZipArchive.encode(
            entries.map { ZipEntry(path: $0.key, data: $0.value, compress: $0.key.hasSuffix(".json")) }
        )

        let target = try TestStore.makeContainer()
        let first = try BackupRestoreEngine.inspect(archiveData: lowerZip, password: nil, localRecords: [])
        #expect(first.intactRecords.first?.id == recordID.uuidString)
        _ = try BackupRestoreEngine.apply(first, in: target.mainContext)

        let second = try BackupRestoreEngine.inspect(
            archiveData: lowerZip,
            password: nil,
            localRecords: try exportPackages(from: target.mainContext).map(\.record)
        )
        #expect(second.newCount == 0 && second.identicalCount == 1 && !second.hasConflicts)
    }
}
