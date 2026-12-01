import Foundation
import SwiftData

/// Frozen SwiftData Schema V1 (1.0.0). Its stored properties and defaults must
/// match the original unversioned store byte-for-byte so existing user records
/// open without data loss (non-negotiable 3, D-007, D-036). Never edit V1 after
/// shipping; add `GenkiSchemaV2` and a migration stage instead.
nonisolated enum GenkiSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [HealthRecord.self, RecordAttachment.self]
    }

    @Model
    final class HealthRecord {
        var recordID: UUID = UUID()
        var schemaVersion: Int = 1
        var createdAt: Date
        var updatedAt: Date
        var sourceLanguageCode: String = "und"
        var isDemo: Bool = false

        var occurredAt: Date
        var hospitalName: String
        var department: String
        var doctorName: String
        var category: String
        var medicalRecordNumber: String

        var visitReason: String
        var diagnosisOrConclusion: String
        var examinationResults: String
        var medications: String
        var doctorAdvice: String
        var followUpDate: Date?
        var notes: String
        var rawOCRText: String

        @Relationship(deleteRule: .cascade, inverse: \RecordAttachment.record)
        var attachments: [RecordAttachment]

        init(
            recordID: UUID = UUID(),
            schemaVersion: Int = 1,
            createdAt: Date = .now,
            updatedAt: Date = .now,
            sourceLanguageCode: String = HealthRecord.bcp47LanguageTag(),
            isDemo: Bool = false,
            occurredAt: Date = .now,
            hospitalName: String = "",
            department: String = "",
            doctorName: String = "",
            category: String = HealthRecordCategory.visit.rawValue,
            medicalRecordNumber: String = "",
            visitReason: String = "",
            diagnosisOrConclusion: String = "",
            examinationResults: String = "",
            medications: String = "",
            doctorAdvice: String = "",
            followUpDate: Date? = nil,
            notes: String = "",
            rawOCRText: String = "",
            attachments: [RecordAttachment] = []
        ) {
            self.recordID = recordID
            self.schemaVersion = schemaVersion
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.sourceLanguageCode = sourceLanguageCode
            self.isDemo = isDemo
            self.occurredAt = occurredAt
            self.hospitalName = hospitalName
            self.department = department
            self.doctorName = doctorName
            self.category = category
            self.medicalRecordNumber = medicalRecordNumber
            self.visitReason = visitReason
            self.diagnosisOrConclusion = diagnosisOrConclusion
            self.examinationResults = examinationResults
            self.medications = medications
            self.doctorAdvice = doctorAdvice
            self.followUpDate = followUpDate
            self.notes = notes
            self.rawOCRText = rawOCRText
            self.attachments = attachments
        }
    }

    @Model
    final class RecordAttachment {
        var attachmentID: UUID = UUID()
        var createdAt: Date
        var sortOrder: Int
        var kind: String = AttachmentKind.document.rawValue
        var contentType: String
        var displayName: String = ""
        var source: String = AttachmentSource.photoLibrary.rawValue
        var metadataJSON: String = ""

        @Attribute(.externalStorage)
        var imageData: Data

        var record: HealthRecord?

        init(
            attachmentID: UUID = UUID(),
            createdAt: Date = .now,
            sortOrder: Int,
            kind: String = AttachmentKind.document.rawValue,
            contentType: String = "public.jpeg",
            displayName: String = "",
            source: String = AttachmentSource.photoLibrary.rawValue,
            metadataJSON: String = "",
            data: Data,
            record: HealthRecord? = nil
        ) {
            self.attachmentID = attachmentID
            self.createdAt = createdAt
            self.sortOrder = sortOrder
            self.kind = kind
            self.contentType = contentType
            self.displayName = displayName
            self.source = source
            self.metadataJSON = metadataJSON
            self.imageData = data
            self.record = record
        }
    }
}

typealias HealthRecord = GenkiSchemaV1.HealthRecord
typealias RecordAttachment = GenkiSchemaV1.RecordAttachment

/// Ordered SwiftData migration plan for Genki (T-007, D-007).
nonisolated enum GenkiSchemaMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [GenkiSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}
