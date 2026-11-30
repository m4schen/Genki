import Foundation
import SwiftData
import Testing
@testable import Genki

/// Tests for BCP-47 language tagging and dynamic attachment display names (D-029, T-011).
struct HealthRecordLocalizationTests {
    @Test(
        "Locale converts to a clean BCP-47 tag, stripping calendar and clock extensions",
        arguments: [
            ("zh_CN", "zh-Hans"),
            ("zh-Hans-CN", "zh-Hans"),
            ("zh_CN@calendar=chinese;hours=h24", "zh-Hans"),
            ("zh_TW", "zh-Hant"),
            ("en_US", "en-US"),
            ("en_US@calendar=japanese", "en-US"),
            ("en", "en"),
            ("", "und"),
        ]
    )
    func bcp47LanguageTag(localeID: String, expected: String) {
        let locale = Locale(identifier: localeID)

        #expect(HealthRecord.bcp47LanguageTag(for: locale) == expected)
    }

    @Test("Empty or whitespace attachment display names resolve dynamically by kind and sortOrder")
    func attachmentFallbackDisplayName() throws {
        let container = try TestStore.makeContainer()
        let document = RecordAttachment(
            sortOrder: 0,
            kind: AttachmentKind.document.rawValue,
            displayName: "",
            data: Data([1])
        )
        let whitespace = RecordAttachment(
            sortOrder: 1,
            kind: AttachmentKind.photo.rawValue,
            displayName: "   \n ",
            data: Data([2])
        )
        let custom = RecordAttachment(
            sortOrder: 2,
            kind: AttachmentKind.medicalImage.rawValue,
            displayName: "Chest X-Ray (Custom)",
            data: Data([3])
        )
        [document, whitespace, custom].forEach(container.mainContext.insert)

        #expect(document.resolvedDisplayName == AttachmentKind.document.defaultDisplayName(at: 0))
        #expect(whitespace.resolvedDisplayName == AttachmentKind.photo.defaultDisplayName(at: 1))
        #expect(custom.resolvedDisplayName == "Chest X-Ray (Custom)")

        let namesAtThree = AttachmentKind.allCases.map { $0.defaultDisplayName(at: 2) }
        #expect(namesAtThree.allSatisfy { $0.contains("3") })
        #expect(Set(namesAtThree).count == AttachmentKind.allCases.count)
    }
}
