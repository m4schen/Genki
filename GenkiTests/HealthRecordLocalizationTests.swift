import Foundation
import SwiftData
import Testing
@testable import Genki

/// Tests for BCP-47 language tagging and dynamic attachment display names (D-029, T-011).
struct HealthRecordLocalizationTests {
    @Test(
        "Locale converts to a clean BCP-47 tag",
        arguments: [
            ("zh_CN", "zh-Hans"),
            ("zh-Hans-CN", "zh-Hans"),
            ("zh_TW", "zh-Hant"),
            ("en_US", "en-US"),
            ("en", "en"),
            ("", "und"),
        ]
    )
    func bcp47LanguageTag(localeID: String, expected: String) {
        let locale = Locale(identifier: localeID)

        #expect(HealthRecord.bcp47LanguageTag(for: locale) == expected)
    }

    @Test("Empty attachment display name resolves dynamically by kind and sortOrder")
    func attachmentFallbackDisplayName() throws {
        let container = try TestStore.makeContainer()
        let document = RecordAttachment(
            sortOrder: 0,
            kind: AttachmentKind.document.rawValue,
            displayName: "",
            data: Data([1])
        )
        let custom = RecordAttachment(
            sortOrder: 1,
            kind: AttachmentKind.medicalImage.rawValue,
            displayName: "Chest X-Ray (Custom)",
            data: Data([2])
        )
        [document, custom].forEach(container.mainContext.insert)

        #expect(document.resolvedDisplayName == AttachmentKind.document.defaultDisplayName(at: 0))
        #expect(custom.resolvedDisplayName == "Chest X-Ray (Custom)")
        for kind in AttachmentKind.allCases {
            #expect(kind.defaultDisplayName(at: 2).contains("3"))
        }
    }
}
