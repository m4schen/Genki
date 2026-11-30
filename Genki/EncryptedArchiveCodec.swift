import AppleArchive
import Foundation
import System

nonisolated enum BackupContainerFormat: Equatable, Sendable {
    case encryptedAEA
    case plainZip
}

nonisolated enum EncryptedArchiveError: Error, Equatable {
    case emptyPassword
    case encryptionFailed
    case invalidEncryptedArchive
    case wrongPasswordOrCorrupted
}

/// Manages temporary files created during backup export, restore, or sharing.
/// Every directory and file uses `NSFileProtectionComplete` and is deleted
/// automatically via `defer` so plaintext health data never lingers in `tmp/`
/// (D-032, D-036, non-negotiable 1).
nonisolated enum ProtectedTempWorkspace {
    static func withDirectory<Result>(
        prefix: String = "GenkiBackup",
        _ body: (URL) throws -> Result
    ) throws -> Result {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete]
        )
        defer { try? FileManager.default.removeItem(at: directory) }
        return try body(directory)
    }

    static func writeProtected(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: [.atomic, .completeFileProtection])
    }
}

/// Wraps and unwraps standard `.zip` backups with Apple Encrypted Archive using
/// the scrypt password profile `hkdf_sha256_aesctr_hmac__scrypt__none` (D-023, D-036).
nonisolated enum EncryptedArchiveCodec {
    /// Fixed 20-byte domain prefix prepended before passing user passwords to
    /// `ArchiveEncryptionContext.setPassword`. Apple's AEA implementation enforces
    /// an internal minimum of 20 UTF-8 bytes (measured on iOS/macOS 26 SDK), while
    /// Genki allows >=8-character user passwords (D-036). macOS `aa decrypt` can
    /// still decrypt offline with password `genki-health-backup:<user-password>`.
    static let passwordDomainPrefix = "genki-health-backup:"

    private static let aeaMagic: [UInt8] = [0x41, 0x45, 0x41, 0x31] // "AEA1"
    private static let zipMagic: [UInt8] = [0x50, 0x4B, 0x03, 0x04] // "PK\x03\x04"
    private static let emptyZipMagic: [UInt8] = [0x50, 0x4B, 0x05, 0x06]

    /// Detects backup format strictly from file magic bytes rather than filename
    /// extension (D-036).
    static func detectFormat(of data: Data) -> BackupContainerFormat? {
        guard data.count >= 4 else { return nil }
        let prefix = Array(data.prefix(4))
        if prefix == aeaMagic { return .encryptedAEA }
        if prefix == zipMagic || prefix == emptyZipMagic { return .plainZip }
        return nil
    }

    static func encrypt(_ plaintext: Data, password: String) throws -> Data {
        guard !password.isEmpty else {
            throw EncryptedArchiveError.emptyPassword
        }
        return try ProtectedTempWorkspace.withDirectory { dir in
            let plainURL = dir.appendingPathComponent("payload.zip")
            let encryptedURL = dir.appendingPathComponent("backup.genkibackup")
            try ProtectedTempWorkspace.writeProtected(plaintext, to: plainURL)
            try encryptFile(from: plainURL, to: encryptedURL, password: password)
            try FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.complete],
                ofItemAtPath: encryptedURL.path
            )
            return try Data(contentsOf: encryptedURL)
        }
    }

    static func decrypt(_ encryptedData: Data, password: String) throws -> Data {
        guard !password.isEmpty else {
            throw EncryptedArchiveError.emptyPassword
        }
        guard detectFormat(of: encryptedData) == .encryptedAEA else {
            throw EncryptedArchiveError.invalidEncryptedArchive
        }
        return try ProtectedTempWorkspace.withDirectory { dir in
            let encryptedURL = dir.appendingPathComponent("input.genkibackup")
            let plainURL = dir.appendingPathComponent("decrypted.zip")
            try ProtectedTempWorkspace.writeProtected(encryptedData, to: encryptedURL)
            try decryptFile(from: encryptedURL, to: plainURL, password: password)
            try FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.complete],
                ofItemAtPath: plainURL.path
            )
            return try Data(contentsOf: plainURL)
        }
    }

    private static func encryptFile(from plainURL: URL, to encryptedURL: URL, password: String) throws {
        let context = ArchiveEncryptionContext(
            profile: .hkdf_sha256_aesctr_hmac__scrypt__none,
            compressionAlgorithm: .none
        )
        try context.setPassword(passwordDomainPrefix + password)

        try ArchiveByteStream.withFileStream(
            path: FilePath(plainURL.path),
            mode: .readOnly,
            options: [],
            permissions: []
        ) { inputStream in
            try ArchiveByteStream.withFileStream(
                path: FilePath(encryptedURL.path),
                mode: .writeOnly,
                options: [.create, .truncate],
                permissions: [.ownerReadWrite]
            ) { outputStream in
                guard let encStream = ArchiveByteStream.encryptionStream(
                    writingTo: outputStream,
                    encryptionContext: context
                ) else {
                    throw EncryptedArchiveError.encryptionFailed
                }
                do {
                    _ = try ArchiveByteStream.process(readingFrom: inputStream, writingTo: encStream)
                    try encStream.close()
                } catch {
                    try? encStream.close()
                    throw error
                }
            }
        }
    }

    private static func decryptFile(from encryptedURL: URL, to plainURL: URL, password: String) throws {
        do {
            try ArchiveByteStream.withFileStream(
                path: FilePath(encryptedURL.path),
                mode: .readOnly,
                options: [],
                permissions: []
            ) { inputStream in
                guard let context = ArchiveEncryptionContext(from: inputStream) else {
                    throw EncryptedArchiveError.invalidEncryptedArchive
                }
                try context.setPassword(passwordDomainPrefix + password)
                guard let decStream = ArchiveByteStream.decryptionStream(
                    readingFrom: inputStream,
                    encryptionContext: context
                ) else {
                    throw EncryptedArchiveError.wrongPasswordOrCorrupted
                }
                do {
                    try ArchiveByteStream.withFileStream(
                        path: FilePath(plainURL.path),
                        mode: .writeOnly,
                        options: [.create, .truncate],
                        permissions: [.ownerReadWrite]
                    ) { outputStream in
                        _ = try ArchiveByteStream.process(readingFrom: decStream, writingTo: outputStream)
                    }
                    try decStream.close()
                } catch {
                    try? decStream.close()
                    throw error
                }
            }
        } catch let error as EncryptedArchiveError {
            throw error
        } catch {
            throw EncryptedArchiveError.wrongPasswordOrCorrupted
        }
    }
}
