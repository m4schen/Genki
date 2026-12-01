import Foundation
import SwiftData
import Testing
@testable import Genki

/// The transfer types are the future backup format (D-022), so their encoding
/// is a promise. Fictional data only.
struct HealthRecordTransferTests {
    @Test("A transfer package survives a JSON round trip unchanged")
    func roundTrips() throws {
        let package = HealthRecordTransferPackage(
            record: HealthRecordTransferRecord(
                id: "demo-record-1",
                createdAt: Date(timeIntervalSince1970: 1_767_225_600),
                updatedAt: Date(timeIntervalSince1970: 1_767_312_000),
                occurredAt: Date(timeIntervalSince1970: 1_767_139_200),
                categoryIdentifier: HealthRecordCategory.checkup.rawValue,
                fields: [
                    HealthRecordFieldValue(
                        identifier: .diagnosisConclusion,
                        values: [
                            LocalizedHealthText(text: "未见明显异常", languageTag: "zh-Hans", source: .ocr),
                        ]
                    ),
                ],
                codings: [HealthCoding(system: "http://loinc.org", code: "0000-0")]
            ),
            assets: [
                HealthMediaAsset(
                    metadata: HealthMediaAttachmentMetadata(
                        id: "demo-asset-1",
                        kind: .radiologyImage,
                        contentType: "public.jpeg",
                        byteCount: 3
                    ),
                    data: Data([1, 2, 3])
                ),
            ]
        )

        let encoded = try JSONEncoder().encode(package)
        let decoded = try JSONDecoder().decode(HealthRecordTransferPackage.self, from: encoded)

        #expect(decoded == package)
    }

    @Test("Identifiers are stored as their plain string, so new ones don't change the format")
    func identifiersEncodeAsStrings() throws {
        let encoded = try JSONEncoder().encode([HealthRecordFieldIdentifier.rawOCRText])

        #expect(String(bytes: encoded, encoding: .utf8) == #"["source.ocr-text"]"#)
    }

    @Test("The app's store opens with the full schema")
    func storeOpens() throws {
        let container = try GenkiStore.makeContainer(inMemory: true)
        let record = HealthRecord(hospitalName: "示例医院")
        container.mainContext.insert(record)
        try container.mainContext.save()

        let fetched = try container.mainContext.fetch(FetchDescriptor<HealthRecord>())
        #expect(fetched.map(\.hospitalName) == ["示例医院"])
    }

    @Test("BackupMapper preserves every stored record and attachment field losslessly across all AttachmentKinds")
    func mapsAllFieldsAndAttachmentKindsLosslessly() throws {
        let container = try TestStore.makeContainer()
        let context = container.mainContext
        let followUpDate = Date(timeIntervalSince1970: 1_780_444_800.456)
        let original = makeSampleRecord(followUpDate: followUpDate)
        let attachments = AttachmentKind.allCases.enumerated().map { idx, kind in
            RecordAttachment(
                sortOrder: idx,
                kind: kind.rawValue,
                contentType: "public.jpeg",
                displayName: idx == 0 ? "Custom Title" : "",
                source: AttachmentSource.scanner.rawValue,
                metadataJSON: idx == 0 ? "{\"page\":1}" : "",
                data: Data([UInt8(idx + 1), 0xAA, 0xBB]),
                record: original
            )
        }
        context.insert(original)
        attachments.forEach(context.insert)
        try context.save()

        let package = BackupMapper.makePackage(from: original)
        let encoded = try BackupJSONCoding.makeEncoder().encode(package.record)
        let decoded = try BackupJSONCoding.makeDecoder().decode(HealthRecordTransferRecord.self, from: encoded)
        let assetsByID = Dictionary(uniqueKeysWithValues: package.assets.map { ($0.metadata.id, $0.data) })

        #expect(BackupMapper.isSemanticallyEqual(package.record, decoded))

        let (restored, restoredAttachments) = BackupMapper.makeRecord(from: decoded, assetsByID: assetsByID)
        #expect(restored.recordID == original.recordID)
        #expect(restored.medicalRecordNumber == "DEMO-EYE-009")
        #expect(restored.followUpDate == BackupJSONCoding.truncatedToMilliseconds(followUpDate))
        #expect(restored.isDemo)
        #expect(restored.sourceLanguageCode == "en-US")
        #expect(restoredAttachments.map(\.kindValue) == AttachmentKind.allCases)
        #expect(restoredAttachments.map(\.sortOrder) == [0, 1, 2, 3])
        #expect(restoredAttachments.first?.displayName == "Custom Title")
        #expect(restoredAttachments.first?.metadataJSON == "{\"page\":1}")
        #expect(restoredAttachments.allSatisfy { $0.source == AttachmentSource.scanner.rawValue })
    }

    @Test("Historical pre-1985 dates round-trip through ISO-8601 coding with zero millisecond drift")
    func historicalDatesRoundTripWithoutMillisecondDrift() throws {
        let encoder = BackupJSONCoding.makeEncoder()
        let decoder = BackupJSONCoding.makeDecoder()
        let baseTimestamps: [Int64] = [
            157_766_400_000, // 1975-01-01T00:00:00Z
            315_532_800_000, // 1980-01-01T00:00:00Z
        ]
        for base in baseTimestamps {
            for offset in stride(from: Int64(0), to: 1000, by: 7) {
                let expectedMS = base + offset
                let date = Date(timeIntervalSince1970: Double(expectedMS) / 1000.0)
                let encoded = try encoder.encode([date])
                let decoded = try decoder.decode([Date].self, from: encoded)
                let roundTripped = try #require(decoded.first)
                #expect(BackupJSONCoding.epochMilliseconds(of: roundTripped) == expectedMS)
                let truncated = BackupJSONCoding.truncatedToMilliseconds(roundTripped)
                #expect(BackupJSONCoding.epochMilliseconds(of: truncated) == expectedMS)
            }
        }
    }

    private func makeSampleRecord(followUpDate: Date) -> HealthRecord {
        HealthRecord(
            sourceLanguageCode: "en-US",
            isDemo: true,
            occurredAt: Date(timeIntervalSince1970: 1_772_668_800.123),
            hospitalName: "Harborview General Hospital",
            department: "Ophthalmology",
            doctorName: "Dr. Patel",
            category: HealthRecordCategory.test.rawValue,
            medicalRecordNumber: "DEMO-EYE-009",
            visitReason: "Routine vision check",
            diagnosisOrConclusion: "Mild myopia",
            examinationResults: "Visual acuity 0.8 bilaterally",
            medications: "Artificial tears",
            doctorAdvice: "Annual eye exam",
            followUpDate: followUpDate,
            notes: "Fictional mapper test",
            rawOCRText: "Sample OCR"
        )
    }
}
