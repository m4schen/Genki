import Foundation
import SwiftData
import Testing
@testable import Genki

/// Verifies `GenkiSchemaV1` and `GenkiSchemaMigrationPlan` open existing V1
/// on-disk stores without losing fields or external-storage attachments (T-007, D-007).
struct GenkiSchemaMigrationTests {
    @Test("Schema V1 declares version 1.0.0 and both persisted models")
    func schemaV1Metadata() {
        #expect(GenkiSchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
        #expect(GenkiSchemaV1.models.count == 2)
        #expect(GenkiSchemaMigrationPlan.schemas.count == 1)
    }

    @Test("A store created without a migration plan opens cleanly through GenkiSchemaMigrationPlan")
    func opensExistingOnDiskStoreThroughMigrationPlan() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GenkiMigrationTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let storeURL = directory.appendingPathComponent("genki-v1.store")
        let recordID = UUID()
        let attachmentID = UUID()
        let followUpDate = Date(timeIntervalSince1970: 1_780_444_800)
        let imageBytes = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x12, 0x34, 0x56, 0x78])

        try seedLegacyStore(
            at: storeURL,
            recordID: recordID,
            attachmentID: attachmentID,
            followUpDate: followUpDate,
            imageBytes: imageBytes
        )

        // Reopen the exact same on-disk store through GenkiStore (GenkiSchemaV1 + GenkiSchemaMigrationPlan).
        let migratedContainer = try GenkiStore.makeContainer(storeURL: storeURL)
        let fetched = try migratedContainer.mainContext.fetch(FetchDescriptor<HealthRecord>())
        let record = try #require(fetched.first)
        let attachment = try #require(record.attachments.first)

        #expect(fetched.count == 1)
        #expect(record.recordID == recordID)
        #expect(record.hospitalName == "Harborview General Hospital")
        #expect(record.medicalRecordNumber == "DEMO-MIG-001")
        #expect(record.followUpDate == followUpDate)
        #expect(record.categoryValue == .checkup)
        #expect(record.isDemo)
        #expect(attachment.attachmentID == attachmentID)
        #expect(attachment.imageData == imageBytes)
        #expect(attachment.displayName == "Chest X-Ray (Demo)")
    }

    private func seedLegacyStore(
        at storeURL: URL,
        recordID: UUID,
        attachmentID: UUID,
        followUpDate: Date,
        imageBytes: Data
    ) throws {
        let legacySchema = Schema([HealthRecord.self, RecordAttachment.self])
        let legacyConfig = ModelConfiguration(
            schema: legacySchema,
            url: storeURL,
            cloudKitDatabase: .none
        )
        let legacyContainer = try ModelContainer(for: legacySchema, configurations: [legacyConfig])
        let context = legacyContainer.mainContext
        let record = HealthRecord(
            recordID: recordID,
            sourceLanguageCode: "en-US",
            isDemo: true,
            occurredAt: Date(timeIntervalSince1970: 1_772_668_800),
            hospitalName: "Harborview General Hospital",
            department: "Internal Medicine",
            doctorName: "Dr. Taylor",
            category: HealthRecordCategory.checkup.rawValue,
            medicalRecordNumber: "DEMO-MIG-001",
            visitReason: "Annual checkup",
            diagnosisOrConclusion: "No remarkable findings",
            examinationResults: "All labs within reference range",
            medications: "None",
            doctorAdvice: "Routine annual follow-up",
            followUpDate: followUpDate,
            notes: "Fictional migration test record",
            rawOCRText: "Sample OCR text"
        )
        let attachment = RecordAttachment(
            attachmentID: attachmentID,
            sortOrder: 0,
            kind: AttachmentKind.medicalImage.rawValue,
            contentType: "public.jpeg",
            displayName: "Chest X-Ray (Demo)",
            source: AttachmentSource.demo.rawValue,
            data: imageBytes,
            record: record
        )
        context.insert(record)
        context.insert(attachment)
        try context.save()
    }
}
