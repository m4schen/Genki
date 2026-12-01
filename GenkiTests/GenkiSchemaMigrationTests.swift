import Foundation
import SwiftData
import Testing
@testable import Genki

/// Verifies `GenkiSchemaV1` and `GenkiSchemaMigrationPlan` open existing V1
/// on-disk stores without losing fields or external-storage attachments (T-007, D-007).
struct GenkiSchemaMigrationTests {
    private struct LegacyFixture {
        let recordID = UUID()
        let attachmentID = UUID()
        let occurredAt = Date(timeIntervalSince1970: 1_772_668_800)
        let followUpDate = Date(timeIntervalSince1970: 1_780_444_800)
        // >128 KB exceeds Core Data's external-storage threshold so `_SUPPORT` is exercised on disk.
        let imageBytes = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(repeating: 0x5A, count: 160_000)
    }

    @Test("Schema V1 declares version 1.0.0 and both persisted models")
    func schemaV1Metadata() {
        #expect(GenkiSchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
        #expect(GenkiSchemaV1.models.count == 2)
        #expect(GenkiSchemaMigrationPlan.schemas.count == 1)
    }

    @Test("A pre-plan on-disk store with external-storage attachment opens cleanly through GenkiSchemaMigrationPlan")
    func opensExistingOnDiskStoreThroughMigrationPlan() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GenkiMigrationTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let storeURL = directory.appendingPathComponent("genki-v1.store")
        let fixture = LegacyFixture()

        try seedLegacyStore(at: storeURL, fixture: fixture)

        let supportDir = directory.appendingPathComponent(".genki-v1_SUPPORT", isDirectory: true)
        #expect(FileManager.default.fileExists(atPath: supportDir.path))

        let migratedContainer = try GenkiStore.makeContainer(storeURL: storeURL)
        let fetched = try migratedContainer.mainContext.fetch(FetchDescriptor<HealthRecord>())
        let record = try #require(fetched.first)
        let attachment = try #require(record.attachments.first)

        #expect(fetched.count == 1)
        assertMigratedRecord(record, fixture: fixture)
        #expect(attachment.attachmentID == fixture.attachmentID)
        #expect(attachment.sortOrder == 0)
        #expect(attachment.kindValue == .medicalImage)
        #expect(attachment.contentType == "public.jpeg")
        #expect(attachment.source == AttachmentSource.demo.rawValue)
        #expect(attachment.displayName == "Chest X-Ray (Demo)")
        #expect(attachment.imageData == fixture.imageBytes)
    }

    private func assertMigratedRecord(_ record: HealthRecord, fixture: LegacyFixture) {
        #expect(record.recordID == fixture.recordID)
        #expect(record.sourceLanguageCode == "en-US")
        #expect(record.occurredAt == fixture.occurredAt)
        #expect(record.hospitalName == "Harborview General Hospital")
        #expect(record.department == "Internal Medicine")
        #expect(record.doctorName == "Dr. Taylor")
        #expect(record.categoryValue == .checkup)
        #expect(record.medicalRecordNumber == "DEMO-MIG-001")
        #expect(record.visitReason == "Annual checkup")
        #expect(record.diagnosisOrConclusion == "No remarkable findings")
        #expect(record.examinationResults == "All labs within reference range")
        #expect(record.medications == "None")
        #expect(record.doctorAdvice == "Routine annual follow-up")
        #expect(record.followUpDate == fixture.followUpDate)
        #expect(record.notes == "Fictional migration test record")
        #expect(record.rawOCRText == "Sample OCR text")
        #expect(record.isDemo)
    }

    private func seedLegacyStore(at storeURL: URL, fixture: LegacyFixture) throws {
        let legacySchema = Schema([HealthRecord.self, RecordAttachment.self])
        let legacyConfig = ModelConfiguration(
            schema: legacySchema,
            url: storeURL,
            cloudKitDatabase: .none
        )
        let legacyContainer = try ModelContainer(for: legacySchema, configurations: [legacyConfig])
        let context = legacyContainer.mainContext
        let record = HealthRecord(
            recordID: fixture.recordID,
            sourceLanguageCode: "en-US",
            isDemo: true,
            occurredAt: fixture.occurredAt,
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
            followUpDate: fixture.followUpDate,
            notes: "Fictional migration test record",
            rawOCRText: "Sample OCR text"
        )
        let attachment = RecordAttachment(
            attachmentID: fixture.attachmentID,
            sortOrder: 0,
            kind: AttachmentKind.medicalImage.rawValue,
            contentType: "public.jpeg",
            displayName: "Chest X-Ray (Demo)",
            source: AttachmentSource.demo.rawValue,
            data: fixture.imageBytes,
            record: record
        )
        context.insert(record)
        context.insert(attachment)
        try context.save()
    }
}
