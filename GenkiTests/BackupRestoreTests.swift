import Foundation
import SwiftData
import Testing
@testable import Genki

/// End-to-end tests for backup export, round-trip restore, idempotency, and error paths (T-014, UC7, UC8).
struct BackupRestoreTests {
    private static func freshDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "GenkiBackupTests.\(UUID().uuidString)"))
    }

    private func exportPackages(from context: ModelContext) throws -> [HealthRecordTransferPackage] {
        try context.fetch(FetchDescriptor<HealthRecord>()).map(BackupMapper.makePackage(from:))
    }

    private func assetHashes(of packages: [HealthRecordTransferPackage]) -> Set<String> {
        Set(packages.flatMap(\.assets).map { BackupJSONCoding.sha256Hex(of: $0.data) })
    }

    @Test("Encrypted export -> delete all -> restore round-trips demo records and all attachment SHA-256 hashes")
    func encryptedExportAndRestoreRoundTripsDemoRecords() throws {
        let source = try TestStore.makeContainer()
        try DemoDataSeeder.seedIfNeeded(
            in: source.mainContext,
            defaults: Self.freshDefaults(),
            locale: Locale(identifier: "en_US")
        )
        let originalPackages = try exportPackages(from: source.mainContext)
        let encrypted = try BackupExporter.export(
            packages: originalPackages,
            mode: .encrypted(password: "GenkiPass8")
        )
        #expect(EncryptedArchiveCodec.detectFormat(of: encrypted) == .encryptedAEA)

        let fresh = try TestStore.makeContainer()
        let firstInspect = try BackupRestoreEngine.inspect(
            archiveData: encrypted,
            password: "GenkiPass8",
            localRecords: []
        )
        #expect(firstInspect.totalBackupRecords == 3 && firstInspect.newCount == 3)
        #expect(!firstInspect.hasConflicts && !firstInspect.hasDamagedRecords)

        let firstResult = try BackupRestoreEngine.apply(firstInspect, in: fresh.mainContext)
        #expect(firstResult.insertedCount == 3 && firstResult.updatedCount == 0 && firstResult.skippedCount == 0)

        let restoredPackages = try exportPackages(from: fresh.mainContext)
        #expect(restoredPackages.count == 3)
        #expect(assetHashes(of: restoredPackages) == assetHashes(of: originalPackages))

        // Restoring the same backup twice adds no duplicates and skips every record.
        let secondInspect = try BackupRestoreEngine.inspect(
            archiveData: encrypted,
            password: "GenkiPass8",
            localRecords: restoredPackages.map(\.record)
        )
        #expect(secondInspect.newCount == 0 && secondInspect.identicalCount == 3 && !secondInspect.hasConflicts)
        let secondResult = try BackupRestoreEngine.apply(secondInspect, in: fresh.mainContext)
        #expect(secondResult.insertedCount == 0 && secondResult.skippedCount == 3)
        #expect(try fresh.mainContext.fetchCount(FetchDescriptor<HealthRecord>()) == 3)
    }

    @Test("Plain ZIP export round-trips records without a password")
    func plainZipExportRoundTrips() throws {
        let source = try TestStore.makeContainer()
        let record = HealthRecord(hospitalName: "Harborview General Hospital", diagnosisOrConclusion: "Unremarkable")
        let attachment = RecordAttachment(sortOrder: 0, data: Data([0xFF, 0xD8, 0x01, 0x02]), record: record)
        source.mainContext.insert(record)
        source.mainContext.insert(attachment)
        try source.mainContext.save()

        let zipData = try BackupExporter.export(packages: try exportPackages(from: source.mainContext), mode: .plain)
        #expect(EncryptedArchiveCodec.detectFormat(of: zipData) == .plainZip)

        let target = try TestStore.makeContainer()
        let inspection = try BackupRestoreEngine.inspect(archiveData: zipData, password: nil, localRecords: [])
        let result = try BackupRestoreEngine.apply(inspection, in: target.mainContext)
        #expect(result.insertedCount == 1)
        let restored = try #require(try target.mainContext.fetch(FetchDescriptor<HealthRecord>()).first)
        #expect(restored.attachments.first?.imageData == Data([0xFF, 0xD8, 0x01, 0x02]))
    }

    @Test("Export rejects empty archives and passwords shorter than 8 characters")
    func exportValidationErrors() {
        #expect(throws: BackupError.emptyArchive) {
            _ = try BackupExporter.export(packages: [], mode: .plain)
        }
        let dummy = HealthRecordTransferPackage(
            record: HealthRecordTransferRecord(
                id: UUID().uuidString,
                createdAt: .now,
                updatedAt: .now,
                occurredAt: .now,
                categoryIdentifier: HealthRecordCategory.visit.rawValue,
                fields: []
            )
        )
        #expect(throws: BackupError.passwordTooShort(minimum: 8)) {
            _ = try BackupExporter.export(packages: [dummy], mode: .encrypted(password: "short77"))
        }
    }

    @Test("Wrong password, missing password, newer version, and tampered records.json fail cleanly")
    func restoreErrorHandling() throws {
        let source = try TestStore.makeContainer()
        source.mainContext.insert(HealthRecord(hospitalName: "Riverside Medical Center"))
        try source.mainContext.save()

        let encrypted = try BackupExporter.export(
            packages: try exportPackages(from: source.mainContext),
            mode: .encrypted(password: "GenkiPass8")
        )
        #expect(throws: BackupError.passwordRequired) {
            _ = try BackupRestoreEngine.inspect(archiveData: encrypted, password: nil, localRecords: [])
        }
        #expect(throws: BackupError.wrongPassword) {
            _ = try BackupRestoreEngine.inspect(archiveData: encrypted, password: "WrongPass9", localRecords: [])
        }

        let plainZip = try BackupExporter.export(
            packages: try exportPackages(from: source.mainContext),
            mode: .plain
        )
        var entries = try StandardZipArchive.decode(plainZip)
        entries[BackupExporter.recordsFileName] = Data("[]".utf8)
        let tamperedRecordsZip = try StandardZipArchive.encode(
            entries.map { ZipEntry(path: $0.key, data: $0.value, compress: true) }
        )
        #expect(throws: BackupError.corruptArchive) {
            _ = try BackupRestoreEngine.inspect(archiveData: tamperedRecordsZip, password: nil, localRecords: [])
        }

        let recordsData = Data("[]".utf8)
        let futureManifest = BackupManifest(
            formatVersion: 99,
            appVersion: "9.0",
            createdAt: .now,
            recordCount: 0,
            recordsSHA256: BackupJSONCoding.sha256Hex(of: recordsData),
            assetSHA256ByPath: [:]
        )
        let manifestData = try BackupJSONCoding.makeEncoder().encode(futureManifest)
        let futureZip = try StandardZipArchive.encode([
            ZipEntry(path: "manifest.json", data: manifestData, compress: true),
            ZipEntry(path: "records.json", data: recordsData, compress: true),
        ])
        #expect(throws: BackupError.unsupportedNewerVersion(found: 99, supported: 1)) {
            _ = try BackupRestoreEngine.inspect(archiveData: futureZip, password: nil, localRecords: [])
        }
        #expect(throws: BackupError.unsupportedFormat) {
            _ = try BackupRestoreEngine.inspect(archiveData: Data("plain text".utf8), password: nil, localRecords: [])
        }
    }

    @Test("Async export/inspect, default file names, duplicate-ID guard, and localized error descriptions")
    func asyncRoundTripAndMetadataHelpers() async throws {
        let source = try TestStore.makeContainer()
        source.mainContext.insert(HealthRecord(hospitalName: "Async Clinic"))
        try source.mainContext.save()

        let packages = try exportPackages(from: source.mainContext)
        let data = try await BackupExporter.exportAsync(packages: packages, mode: .plain)
        let inspection = try await BackupRestoreEngine.inspectAsync(archiveData: data, password: nil, localRecords: [])
        #expect(inspection.newCount == 1)

        let fixedDate = Date(timeIntervalSince1970: 1_772_668_800)
        #expect(BackupExporter.defaultFileName(mode: .plain, now: fixedDate).hasSuffix(".zip"))
        #expect(
            BackupExporter.defaultFileName(mode: .encrypted(password: "GenkiPass8"), now: fixedDate)
                .hasSuffix(".genkibackup")
        )

        let errors: [BackupError] = [
            .emptyArchive,
            .passwordTooShort(minimum: 8),
            .unsupportedFormat,
            .passwordRequired,
            .wrongPassword,
            .unsupportedNewerVersion(found: 2, supported: 1),
            .corruptArchive,
            .corruptAssets([]),
        ]
        #expect(errors.allSatisfy { ($0.errorDescription?.isEmpty == false) })
        #expect(RestoreConflictStrategy.allCases.count == 3)

        // Duplicate record IDs in a crafted archive must fail closed as corruptArchive.
        let duplicateRecords = [packages[0].record, packages[0].record]
        let recordsData = try BackupJSONCoding.makeEncoder().encode(duplicateRecords)
        let manifest = BackupManifest(
            formatVersion: 1,
            appVersion: "1.0",
            createdAt: fixedDate,
            recordCount: 2,
            recordsSHA256: BackupJSONCoding.sha256Hex(of: recordsData),
            assetSHA256ByPath: [:]
        )
        let manifestData = try BackupJSONCoding.makeEncoder().encode(manifest)
        let dupZip = try StandardZipArchive.encode([
            ZipEntry(path: "manifest.json", data: manifestData, compress: true),
            ZipEntry(path: "records.json", data: recordsData, compress: true),
        ])
        #expect(throws: BackupError.corruptArchive) {
            _ = try BackupRestoreEngine.inspect(archiveData: dupZip, password: nil, localRecords: [])
        }
    }
}

/// Tests for D-031 Q-1 conflict strategies and D-031 Q-2 corrupt-asset fail-closed & rescue.
struct BackupConflictAndRescueTests {
    private func exportPackages(from context: ModelContext) throws -> [HealthRecordTransferPackage] {
        try context.fetch(FetchDescriptor<HealthRecord>()).map(BackupMapper.makePackage(from:))
    }

    private func makeSingleRecordBackup(
        recordID: UUID,
        updatedAt: Date,
        hospital: String,
        diagnosis: String
    ) throws -> Data {
        let source = try TestStore.makeContainer()
        source.mainContext.insert(
            HealthRecord(
                recordID: recordID,
                updatedAt: updatedAt,
                hospitalName: hospital,
                diagnosisOrConclusion: diagnosis
            )
        )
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

    @Test("D-031 Q-1 keepNewer overwrites local record when backup has a newer updatedAt")
    func keepNewerOverwritesWhenBackupIsNewer() throws {
        let sharedID = UUID()
        let olderDate = Date(timeIntervalSince1970: 1_772_668_800)
        let newerDate = Date(timeIntervalSince1970: 1_772_755_200)
        let newerBackup = try makeSingleRecordBackup(
            recordID: sharedID,
            updatedAt: newerDate,
            hospital: "Updated Hospital",
            diagnosis: "Updated Diagnosis"
        )

        let device = try TestStore.makeContainer()
        let staleLocal = HealthRecord(
            recordID: sharedID,
            updatedAt: olderDate,
            hospitalName: "Old Hospital",
            diagnosisOrConclusion: "Old Diagnosis"
        )
        device.mainContext.insert(staleLocal)
        try device.mainContext.save()

        let inspection = try BackupRestoreEngine.inspect(
            archiveData: newerBackup,
            password: nil,
            localRecords: try exportPackages(from: device.mainContext).map(\.record)
        )
        let result = try BackupRestoreEngine.apply(inspection, strategy: .keepNewer, in: device.mainContext)
        #expect(result.updatedCount == 1)
        #expect(staleLocal.diagnosisOrConclusion == "Updated Diagnosis")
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

        let validZip = try BackupExporter.export(
            packages: try exportPackages(from: source.mainContext),
            mode: .plain
        )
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

        let rescueResult = try BackupRestoreEngine.apply(
            inspection,
            allowPartialRescue: true,
            in: target.mainContext
        )
        #expect(rescueResult.insertedCount == 1 && rescueResult.skippedDamagedCount == 1)
        let restored = try target.mainContext.fetch(FetchDescriptor<HealthRecord>())
        #expect(restored.map(\.hospitalName) == ["Intact Hospital"])
        #expect(restored.first?.attachments.first?.imageData == Data([1, 2, 3, 4]))
    }
}
