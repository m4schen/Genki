import Foundation
import UniformTypeIdentifiers

/// User-selectable backup format in `BackupExportSheet` (UC7, D-023, D-032).
nonisolated enum BackupFormatOption: String, CaseIterable, Identifiable, Sendable {
    case encrypted
    case plain

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .encrypted: "Encrypted (Recommended)"
        case .plain: "Plain (.zip)"
        }
    }
}

/// Pure, unit-testable form state and validation rules for backup export (UC7, D-036).
nonisolated struct BackupExportFormState: Equatable, Sendable {
    enum ValidationIssue: Equatable, Sendable {
        case passwordTooShort
        case passwordsDoNotMatch
        case plainRiskNotAcknowledged
    }

    var format: BackupFormatOption = .encrypted
    var password = ""
    var confirmPassword = ""
    var acknowledgedPlainRisk = false

    var validationIssue: ValidationIssue? {
        switch format {
        case .encrypted:
            if password.count < BackupExporter.minimumPasswordLength {
                return .passwordTooShort
            }
            if password != confirmPassword {
                return .passwordsDoNotMatch
            }
            return nil
        case .plain:
            return acknowledgedPlainRisk ? nil : .plainRiskNotAcknowledged
        }
    }

    var canExport: Bool {
        validationIssue == nil
    }

    var exportMode: BackupExportMode {
        switch format {
        case .encrypted: .encrypted(password: password)
        case .plain: .plain
        }
    }

    var contentType: UTType {
        switch format {
        case .encrypted: .genkiBackup
        case .plain: .zip
        }
    }

    func defaultFileName(now: Date = .now) -> String {
        BackupExporter.defaultFileName(mode: exportMode, now: now)
    }
}
