import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Genki

/// Unit tests for backup export form validation, UTType definition, and file reading (T-014).
struct BackupFormAndDocumentTests {
    @Test("Encrypted export form enforces >=8 characters and matching confirmation")
    func encryptedFormValidation() {
        var form = BackupExportFormState()
        #expect(form.format == .encrypted)
        #expect(form.validationIssue == .passwordTooShort)
        #expect(!form.canExport)

        form.password = "Genki12"
        form.confirmPassword = "Genki12"
        #expect(form.validationIssue == .passwordTooShort)

        form.password = "Genki123"
        form.confirmPassword = "Genki124"
        #expect(form.validationIssue == .passwordsDoNotMatch)
        #expect(!form.canExport)

        form.confirmPassword = "Genki123"
        #expect(form.validationIssue == nil)
        #expect(form.canExport)
        #expect(form.exportMode == .encrypted(password: "Genki123"))
        #expect(form.contentType == .genkiBackup)
        #expect(form.defaultFileName().hasSuffix(".genkibackup"))
    }

    @Test("Plain export form requires explicit acknowledgement of unencrypted warning")
    func plainFormValidation() {
        var form = BackupExportFormState(format: .plain)
        #expect(form.validationIssue == .plainRiskNotAcknowledged)
        #expect(!form.canExport)

        form.acknowledgedPlainRisk = true
        #expect(form.validationIssue == nil)
        #expect(form.canExport)
        #expect(form.exportMode == .plain)
        #expect(form.contentType == .zip)
        #expect(form.defaultFileName().hasSuffix(".zip"))
        #expect(BackupFormatOption.allCases.map(\.id) == ["encrypted", "plain"])
        #expect(BackupFormatOption.allCases.map(\.title).count == 2)
        #expect(RestoreConflictStrategy.allCases.map(\.id) == ["keepLocal", "overwriteWithBackup", "keepNewer"])
        #expect(RestoreConflictStrategy.allCases.map(\.title).count == 3)
    }

    @Test("Exported .genkibackup UTType and BackupFileReader work with temporary backup files")
    func utTypeAndFileReader() async throws {
        #expect(UTType.genkiBackup.identifier == "com.yikmingchen.genki.backup")
        #expect(BackupFileDocument.readableContentTypes == [.genkiBackup, .zip])
        #expect(BackupFileDocument.writableContentTypes == [.genkiBackup, .zip])

        let sample = Data([0x41, 0x45, 0x41, 0x31, 0x01, 0x02])
        let doc = BackupFileDocument(data: sample)
        #expect(doc.data == sample)

        let readBytes = try ProtectedTempWorkspace.withDirectory { dir -> Data in
            let fileURL = dir.appendingPathComponent("test.genkibackup")
            try ProtectedTempWorkspace.writeProtected(sample, to: fileURL)
            return try BackupFileReader.readArchiveData(from: fileURL)
        }
        #expect(readBytes == sample)

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GenkiReaderAsync-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let fileURL = dir.appendingPathComponent("async.genkibackup")
        try sample.write(to: fileURL)
        let asyncBytes = try await BackupFileReader.readArchiveDataAsync(from: fileURL)
        #expect(asyncBytes == sample)
    }
}
