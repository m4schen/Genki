import CryptoKit
import Foundation
import SwiftData
import UniformTypeIdentifiers

// MARK: - Deterministic JSON coding (millisecond ISO-8601)

nonisolated enum BackupJSONCoding {
    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(formatISO8601Milliseconds(date))
        }
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = parseISO8601(string) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Invalid ISO-8601 date string"
                )
            }
            return date
        }
        return decoder
    }

    static func sha256Hex(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func epochMilliseconds(of date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000.0).rounded())
    }

    static func truncatedToMilliseconds(_ date: Date) -> Date {
        Date(timeIntervalSince1970: Double(epochMilliseconds(of: date)) / 1000.0)
    }

    private static func formatISO8601Milliseconds(_ date: Date) -> String {
        let totalMillis = epochMilliseconds(of: date)
        let wholeSeconds = totalMillis >= 0 ? totalMillis / 1000 : (totalMillis - 999) / 1000
        let millis = Int(totalMillis - wholeSeconds * 1000)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let base = formatter.string(from: Date(timeIntervalSince1970: Double(wholeSeconds)))
        let prefix = base.hasSuffix("Z") ? String(base.dropLast()) : base
        return String(format: "%@.%03dZ", prefix, millis)
    }

    private static func parseISO8601(_ string: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: string)
    }
}

// MARK: - AttachmentKind <-> HealthMediaKindIdentifier

extension AttachmentKind {
    nonisolated var transferMediaKind: HealthMediaKindIdentifier {
        switch self {
        case .document: .scannedDocument
        case .medicalImage: .medicalImage
        case .photo: .photo
        case .other: .other
        }
    }

    nonisolated init(transferMediaKind: HealthMediaKindIdentifier) {
        switch transferMediaKind {
        case .scannedDocument, .labReport, .prescription:
            self = .document
        case .medicalImage, .radiologyImage, .ophthalmicImage:
            self = .medicalImage
        case .photo, .clinicalPhoto:
            self = .photo
        default:
            self = .other
        }
    }
}

// MARK: - SwiftData <-> Transfer Mapping

enum BackupMapper {
    static func makePackage(from record: HealthRecord) -> HealthRecordTransferPackage {
        let sortedAttachments = record.attachments.sorted { $0.sortOrder < $1.sortOrder }
        let assets: [HealthMediaAsset] = sortedAttachments.map { attachment in
            let assetPath = assetFilePath(
                attachmentID: attachment.attachmentID.uuidString,
                contentType: attachment.contentType
            )
            let metadata = HealthMediaAttachmentMetadata(
                id: attachment.attachmentID.uuidString,
                sortOrder: attachment.sortOrder,
                kind: attachment.kindValue.transferMediaKind,
                source: attachment.source,
                contentType: attachment.contentType,
                displayName: attachment.displayName,
                fileName: assetPath,
                byteCount: attachment.imageData.count,
                capturedAt: BackupJSONCoding.truncatedToMilliseconds(attachment.createdAt),
                sourceLanguageTag: record.sourceLanguageCode,
                contentHash: BackupJSONCoding.sha256Hex(of: attachment.imageData),
                contentHashAlgorithm: "SHA-256",
                extensionMetadata: attachment.metadataJSON.isEmpty
                    ? [:]
                    : ["genki.metadata-json": attachment.metadataJSON]
            )
            return HealthMediaAsset(metadata: metadata, data: attachment.imageData)
        }

        let transferRecord = HealthRecordTransferRecord(
            id: record.recordID.uuidString,
            createdAt: BackupJSONCoding.truncatedToMilliseconds(record.createdAt),
            updatedAt: BackupJSONCoding.truncatedToMilliseconds(record.updatedAt),
            occurredAt: BackupJSONCoding.truncatedToMilliseconds(record.occurredAt),
            followUpDate: record.followUpDate.map(BackupJSONCoding.truncatedToMilliseconds),
            categoryIdentifier: record.categoryValue.rawValue,
            sourceLanguageTag: record.sourceLanguageCode,
            isDemo: record.isDemo,
            fields: makeFields(from: record),
            attachments: assets.map(\.metadata)
        )
        return HealthRecordTransferPackage(record: transferRecord, assets: assets)
    }

    static func makeRecord(
        from transfer: HealthRecordTransferRecord,
        assetsByID: [String: Data]
    ) -> (HealthRecord, [RecordAttachment]) {
        let recordID = UUID(uuidString: transfer.id) ?? UUID()
        let record = HealthRecord(
            recordID: recordID,
            schemaVersion: transfer.schemaVersion,
            createdAt: transfer.createdAt,
            updatedAt: transfer.updatedAt,
            sourceLanguageCode: transfer.sourceLanguageTag ?? "und",
            isDemo: transfer.isDemo,
            occurredAt: transfer.occurredAt,
            hospitalName: fieldText(.institutionName, in: transfer),
            department: fieldText(.departmentName, in: transfer),
            doctorName: fieldText(.clinicianName, in: transfer),
            category: HealthRecordCategory(rawValue: transfer.categoryIdentifier)?.rawValue
                ?? transfer.categoryIdentifier,
            medicalRecordNumber: fieldText(.medicalRecordNumber, in: transfer),
            visitReason: fieldText(.visitReason, in: transfer),
            diagnosisOrConclusion: fieldText(.diagnosisConclusion, in: transfer),
            examinationResults: fieldText(.examinationResults, in: transfer),
            medications: fieldText(.medications, in: transfer),
            doctorAdvice: fieldText(.clinicianAdvice, in: transfer),
            followUpDate: transfer.followUpDate,
            notes: fieldText(.personalNotes, in: transfer),
            rawOCRText: fieldText(.rawOCRText, in: transfer)
        )

        let attachments = makeAttachments(for: record, from: transfer, assetsByID: assetsByID)
        return (record, attachments)
    }

    static func overwrite(
        _ existing: HealthRecord,
        with transfer: HealthRecordTransferRecord,
        assetsByID: [String: Data],
        in context: ModelContext
    ) {
        existing.schemaVersion = transfer.schemaVersion
        existing.createdAt = transfer.createdAt
        existing.updatedAt = transfer.updatedAt
        existing.sourceLanguageCode = transfer.sourceLanguageTag ?? "und"
        existing.isDemo = transfer.isDemo
        existing.occurredAt = transfer.occurredAt
        existing.hospitalName = fieldText(.institutionName, in: transfer)
        existing.department = fieldText(.departmentName, in: transfer)
        existing.doctorName = fieldText(.clinicianName, in: transfer)
        existing.category = HealthRecordCategory(rawValue: transfer.categoryIdentifier)?.rawValue
            ?? transfer.categoryIdentifier
        existing.medicalRecordNumber = fieldText(.medicalRecordNumber, in: transfer)
        existing.visitReason = fieldText(.visitReason, in: transfer)
        existing.diagnosisOrConclusion = fieldText(.diagnosisConclusion, in: transfer)
        existing.examinationResults = fieldText(.examinationResults, in: transfer)
        existing.medications = fieldText(.medications, in: transfer)
        existing.doctorAdvice = fieldText(.clinicianAdvice, in: transfer)
        existing.followUpDate = transfer.followUpDate
        existing.notes = fieldText(.personalNotes, in: transfer)
        existing.rawOCRText = fieldText(.rawOCRText, in: transfer)

        let oldAttachments = existing.attachments
        existing.attachments = []
        for old in oldAttachments {
            old.record = nil
            context.delete(old)
        }

        let replacement = makeAttachments(for: nil, from: transfer, assetsByID: assetsByID)
        for attachment in replacement {
            context.insert(attachment)
            attachment.record = existing
        }
        existing.attachments = replacement
    }

    /// Semantic business equality used by restore conflict detection (D-031, D-036).
    /// Compares all clinical fields, dates at millisecond precision, and ordered
    /// attachment metadata + content hashes, ignoring `createdAt`/`updatedAt`.
    nonisolated static func isSemanticallyEqual(
        _ lhs: HealthRecordTransferRecord,
        _ rhs: HealthRecordTransferRecord
    ) -> Bool {
        guard
            BackupJSONCoding.epochMilliseconds(of: lhs.occurredAt)
                == BackupJSONCoding.epochMilliseconds(of: rhs.occurredAt),
            lhs.followUpDate.map(BackupJSONCoding.epochMilliseconds(of:))
                == rhs.followUpDate.map(BackupJSONCoding.epochMilliseconds(of:)),
            lhs.categoryIdentifier == rhs.categoryIdentifier,
            lhs.isDemo == rhs.isDemo,
            (lhs.sourceLanguageTag ?? "und") == (rhs.sourceLanguageTag ?? "und")
        else {
            return false
        }

        if normalizedFields(of: lhs) != normalizedFields(of: rhs) {
            return false
        }

        return normalizedAttachments(of: lhs) == normalizedAttachments(of: rhs)
    }

    nonisolated static func assetFilePath(attachmentID: String, contentType: String) -> String {
        let ext = UTType(contentType)?.preferredFilenameExtension ?? "bin"
        return "assets/\(attachmentID).\(ext)"
    }

    nonisolated static func fieldText(
        _ identifier: HealthRecordFieldIdentifier,
        in record: HealthRecordTransferRecord
    ) -> String {
        record.fields.first { $0.identifier == identifier }?.values.first?.text ?? ""
    }

    /// Validates and normalizes `record.id` and every `attachment.id` to canonical
    /// uppercase UUID strings, returning `nil` if any identifier is not a valid UUID.
    nonisolated static func canonicalized(_ record: HealthRecordTransferRecord) -> HealthRecordTransferRecord? {
        guard let recordUUID = UUID(uuidString: record.id) else {
            return nil
        }
        var normalizedAttachments: [HealthMediaAttachmentMetadata] = []
        normalizedAttachments.reserveCapacity(record.attachments.count)
        for meta in record.attachments {
            guard let attachmentUUID = UUID(uuidString: meta.id) else {
                return nil
            }
            normalizedAttachments.append(
                HealthMediaAttachmentMetadata(
                    id: attachmentUUID.uuidString,
                    sortOrder: meta.sortOrder,
                    kind: meta.kind,
                    source: meta.source,
                    contentType: meta.contentType,
                    displayName: meta.displayName,
                    fileName: meta.fileName,
                    byteCount: meta.byteCount,
                    capturedAt: meta.capturedAt,
                    sourceLanguageTag: meta.sourceLanguageTag,
                    contentHash: meta.contentHash,
                    contentHashAlgorithm: meta.contentHashAlgorithm,
                    extensionMetadata: meta.extensionMetadata
                )
            )
        }
        return HealthRecordTransferRecord(
            schemaVersion: record.schemaVersion,
            id: recordUUID.uuidString,
            createdAt: record.createdAt,
            updatedAt: record.updatedAt,
            occurredAt: record.occurredAt,
            followUpDate: record.followUpDate,
            categoryIdentifier: record.categoryIdentifier,
            sourceLanguageTag: record.sourceLanguageTag,
            isDemo: record.isDemo,
            fields: record.fields,
            attachments: normalizedAttachments
        )
    }
}

// MARK: - Mapper Helpers

extension BackupMapper {
    private struct FieldSpec {
        let id: HealthRecordFieldIdentifier
        let value: String
        let source: HealthTextSourceIdentifier
    }

    private static func makeFields(from record: HealthRecord) -> [HealthRecordFieldValue] {
        let lang = record.sourceLanguageCode
        let specs: [FieldSpec] = [
            FieldSpec(id: .institutionName, value: record.hospitalName, source: .manual),
            FieldSpec(id: .departmentName, value: record.department, source: .manual),
            FieldSpec(id: .clinicianName, value: record.doctorName, source: .manual),
            FieldSpec(id: .medicalRecordNumber, value: record.medicalRecordNumber, source: .manual),
            FieldSpec(id: .visitReason, value: record.visitReason, source: .manual),
            FieldSpec(id: .diagnosisConclusion, value: record.diagnosisOrConclusion, source: .manual),
            FieldSpec(id: .examinationResults, value: record.examinationResults, source: .manual),
            FieldSpec(id: .medications, value: record.medications, source: .manual),
            FieldSpec(id: .clinicianAdvice, value: record.doctorAdvice, source: .manual),
            FieldSpec(id: .personalNotes, value: record.notes, source: .manual),
            FieldSpec(id: .rawOCRText, value: record.rawOCRText, source: .ocr),
        ]
        return specs.compactMap { spec in
            guard !spec.value.isEmpty else { return nil }
            return HealthRecordFieldValue(
                identifier: spec.id,
                values: [LocalizedHealthText(text: spec.value, languageTag: lang, source: spec.source)]
            )
        }
    }

    private static func makeAttachments(
        for record: HealthRecord?,
        from transfer: HealthRecordTransferRecord,
        assetsByID: [String: Data]
    ) -> [RecordAttachment] {
        transfer.attachments
            .sorted { $0.sortOrder < $1.sortOrder }
            .compactMap { meta in
                guard let data = assetsByID[meta.id] else { return nil }
                return RecordAttachment(
                    attachmentID: UUID(uuidString: meta.id) ?? UUID(),
                    createdAt: meta.capturedAt ?? transfer.createdAt,
                    sortOrder: meta.sortOrder,
                    kind: AttachmentKind(transferMediaKind: meta.kind).rawValue,
                    contentType: meta.contentType,
                    displayName: meta.displayName ?? "",
                    source: meta.source ?? AttachmentSource.photoLibrary.rawValue,
                    metadataJSON: meta.extensionMetadata["genki.metadata-json"] ?? "",
                    data: data,
                    record: record
                )
            }
    }

    private nonisolated static func normalizedFields(
        of record: HealthRecordTransferRecord
    ) -> [String: String] {
        var map: [String: String] = [:]
        for field in record.fields {
            if let text = field.values.first?.text, !text.isEmpty {
                map[field.identifier.rawValue] = text
            }
        }
        return map
    }

    private nonisolated struct AttachmentFingerprint: Equatable {
        let id: String
        let sortOrder: Int
        let kind: String
        let source: String
        let contentType: String
        let displayName: String
        let contentHash: String
    }

    private nonisolated static func normalizedAttachments(
        of record: HealthRecordTransferRecord
    ) -> [AttachmentFingerprint] {
        record.attachments
            .sorted { $0.sortOrder < $1.sortOrder }
            .map { meta in
                AttachmentFingerprint(
                    id: meta.id,
                    sortOrder: meta.sortOrder,
                    kind: AttachmentKind(transferMediaKind: meta.kind).rawValue,
                    source: meta.source ?? AttachmentSource.photoLibrary.rawValue,
                    contentType: meta.contentType,
                    displayName: meta.displayName ?? "",
                    contentHash: meta.contentHash ?? ""
                )
            }
    }
}
