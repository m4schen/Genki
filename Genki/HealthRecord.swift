import Foundation
import SwiftData

nonisolated enum HealthRecordCategory: String, CaseIterable, Identifiable, Sendable {
    case visit
    case checkup
    case test
    case other

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .visit: "Visit"
        case .checkup: "Checkup"
        case .test: "Test"
        case .other: "Other"
        }
    }
}

nonisolated enum AttachmentKind: String, CaseIterable, Identifiable, Sendable {
    case document
    case medicalImage
    case photo
    case other

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .document: "Document"
        case .medicalImage: "Medical Image"
        case .photo: "Photo"
        case .other: "Other File"
        }
    }

    /// Localized fallback name rendered dynamically from kind and 0-based order,
    /// so default names follow app language changes without mutating SwiftData (D-029).
    func defaultDisplayName(at order: Int) -> String {
        let position = order + 1
        switch self {
        case .document:
            return String(localized: "Document \(position)")
        case .medicalImage:
            return String(localized: "Medical Image \(position)")
        case .photo:
            return String(localized: "Photo \(position)")
        case .other:
            return String(localized: "File \(position)")
        }
    }
}

nonisolated enum AttachmentSource: String, Sendable {
    case scanner
    case photoLibrary
    case fileImport
    case demo
}

extension HealthRecord {
    /// Normalizes a `Locale` into a clean BCP-47 language tag (e.g. `zh-Hans`,
    /// `zh-Hant`, `en-US`, `en`), stripping calendar/clock extensions (D-029).
    nonisolated static func bcp47LanguageTag(for locale: Locale = .current) -> String {
        let language = locale.language
        guard let code = language.languageCode?.identifier, !code.isEmpty else {
            return "und"
        }

        if code == "zh", let script = language.script?.identifier, !script.isEmpty {
            return "\(code)-\(script)"
        }
        if let region = locale.region?.identifier, !region.isEmpty {
            return "\(code)-\(region)"
        }
        return code
    }

    var categoryValue: HealthRecordCategory {
        if let value = HealthRecordCategory(rawValue: category) {
            return value
        }

        switch category {
        case "门诊", "急诊", "住院", "就诊":
            return .visit
        case "体检":
            return .checkup
        case "检查", "检查 / 检验", "检查报告", "检验报告":
            return .test
        default:
            return .other
        }
    }

    var categoryTitle: String {
        String(localized: categoryValue.title)
    }
}

extension RecordAttachment {
    var kindValue: AttachmentKind {
        AttachmentKind(rawValue: kind) ?? .other
    }

    var kindTitle: String {
        String(localized: kindValue.title)
    }

    var sourceValue: AttachmentSource {
        AttachmentSource(rawValue: source) ?? .photoLibrary
    }

    var resolvedDisplayName: String {
        let custom = displayName.trimmed
        return custom.isEmpty ? kindValue.defaultDisplayName(at: sortOrder) : custom
    }
}
