import Foundation
import Testing
@testable import Genki

/// Unit tests for Apple Encrypted Archive (`hkdf_sha256_aesctr_hmac__scrypt__none`)
/// wrapping, magic-byte detection, and protected temporary workspace cleanup (D-023, D-032, D-036).
struct EncryptedArchiveCodecTests {
    @Test("Magic-byte detection distinguishes AEA, ZIP, and unknown formats")
    func detectsFormatsByMagicBytes() throws {
        let zipData = try StandardZipArchive.encode([
            ZipEntry(path: "manifest.json", data: Data("{}".utf8), compress: false),
        ])
        let aeaData = try EncryptedArchiveCodec.encrypt(zipData, password: "sample-password-123")

        #expect(EncryptedArchiveCodec.detectFormat(of: zipData) == .plainZip)
        #expect(EncryptedArchiveCodec.detectFormat(of: aeaData) == .encryptedAEA)
        #expect(EncryptedArchiveCodec.detectFormat(of: Data("hello".utf8)) == nil)
        #expect(EncryptedArchiveCodec.detectFormat(of: Data([0x00, 0x01])) == nil)
    }

    @Test("AEA encrypt and decrypt round-trips ZIP bytes with an 8-character password")
    func roundTripsEncryptedArchive() throws {
        let zipBytes = try StandardZipArchive.encode([
            ZipEntry(path: "records.json", data: Data("{\"demo\":true}".utf8), compress: true),
            ZipEntry(path: "assets/1.jpg", data: Data([0xFF, 0xD8, 0x01, 0x02]), compress: false),
        ])

        let encrypted = try EncryptedArchiveCodec.encrypt(zipBytes, password: "Genki123")
        let decrypted = try EncryptedArchiveCodec.decrypt(encrypted, password: "Genki123")

        #expect(decrypted == zipBytes)
    }

    @Test("Decrypting with the wrong password fails with wrongPasswordOrCorrupted")
    func wrongPasswordFailsClearly() throws {
        let encrypted = try EncryptedArchiveCodec.encrypt(Data("fictional-backup".utf8), password: "right-password-1")

        #expect(throws: EncryptedArchiveError.wrongPasswordOrCorrupted) {
            _ = try EncryptedArchiveCodec.decrypt(encrypted, password: "wrong-password-2")
        }
    }

    @Test("Tampered ciphertext fails authenticated decryption")
    func tamperedCiphertextFails() throws {
        var encrypted = try EncryptedArchiveCodec.encrypt(
            Data(repeating: 0x42, count: 2048),
            password: "right-password-1"
        )
        let tailIndex = encrypted.count - 16
        encrypted[tailIndex] ^= 0xFF

        #expect(throws: EncryptedArchiveError.wrongPasswordOrCorrupted) {
            _ = try EncryptedArchiveCodec.decrypt(encrypted, password: "right-password-1")
        }
    }

    @Test("ProtectedTempWorkspace always deletes its temporary directory on return and on throw")
    func tempWorkspaceCleansUp() throws {
        var normalDir: URL?
        try ProtectedTempWorkspace.withDirectory(prefix: "GenkiCleanTest") { dir in
            normalDir = dir
            try ProtectedTempWorkspace.writeProtected(Data([1, 2, 3]), to: dir.appendingPathComponent("a.bin"))
            #expect(FileManager.default.fileExists(atPath: dir.path))
        }
        let capturedNormal = try #require(normalDir)
        #expect(!FileManager.default.fileExists(atPath: capturedNormal.path))

        var failingDir: URL?
        #expect(throws: EncryptedArchiveError.encryptionFailed) {
            try ProtectedTempWorkspace.withDirectory(prefix: "GenkiFailTest") { dir in
                failingDir = dir
                try ProtectedTempWorkspace.writeProtected(Data([4, 5]), to: dir.appendingPathComponent("b.bin"))
                throw EncryptedArchiveError.encryptionFailed
            }
        }
        let capturedFailing = try #require(failingDir)
        #expect(!FileManager.default.fileExists(atPath: capturedFailing.path))
    }
}
