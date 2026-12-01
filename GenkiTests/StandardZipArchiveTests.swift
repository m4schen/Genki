import Foundation
import Testing
@testable import Genki

/// Unit tests for pure-Swift standard `.zip` encoding/decoding (D-032, D-036).
struct StandardZipArchiveTests {
    @Test("DEFLATE JSON and STORE binary assets round-trip byte-for-byte")
    func roundTripsDeflateAndStoreEntries() throws {
        let jsonBytes = Data(String(repeating: "{\"key\":\"value\",}\n", count: 200).utf8)
        let imageBytes = Data((0..<4096).map { UInt8(($0 * 37) & 0xFF) })
        let entries = [
            ZipEntry(path: "manifest.json", data: jsonBytes, compress: true),
            ZipEntry(path: "assets/demo-1.jpg", data: imageBytes, compress: false),
            ZipEntry(path: "empty.txt", data: Data(), compress: true),
        ]

        let archive = try StandardZipArchive.encode(entries)
        // Archive should be significantly smaller than raw JSON + image because JSON is deflated.
        #expect(archive.count < jsonBytes.count + imageBytes.count)

        let decoded = try StandardZipArchive.decode(archive)
        #expect(decoded["manifest.json"] == jsonBytes)
        #expect(decoded["assets/demo-1.jpg"] == imageBytes)
        #expect(decoded["empty.txt"] == Data())
    }

    @Test("A flipped byte inside a compressed or stored entry fails CRC-32 verification")
    func detectsBitFlipCorruption() throws {
        let payload = Data("{\"record\":\"fictional\"}".utf8)
        var archive = try StandardZipArchive.encode([
            ZipEntry(path: "records.json", data: payload, compress: false),
        ])

        // Flip a byte inside the stored payload right after the 30-byte local header + filename.
        let payloadOffset = 30 + "records.json".utf8.count
        archive[payloadOffset] ^= 0xFF

        #expect(throws: ZipArchiveError.crcMismatch("records.json")) {
            _ = try StandardZipArchive.decode(archive)
        }
    }

    @Test(
        "Zip Slip and unsafe entry paths are rejected on encode",
        arguments: ["../evil.json", "/etc/passwd", "assets/../secret.jpg", "dir\\file.txt", ""]
    )
    func rejectsUnsafePathsOnEncode(badPath: String) {
        #expect(throws: ZipArchiveError.unsafePath(badPath)) {
            _ = try StandardZipArchive.encode([ZipEntry(path: badPath, data: Data([1]), compress: false)])
        }
    }

    @Test("Zip Slip entry crafted in a raw archive is rejected on decode")
    func rejectsZipSlipOnDecode() throws {
        var archive = try StandardZipArchive.encode([
            ZipEntry(path: "aaaa/bbbb.txt", data: Data("hello".utf8), compress: false),
        ])
        // Patch the valid 13-byte filename to a 13-byte traversal path in both headers.
        let safeBytes = Data("aaaa/bbbb.txt".utf8)
        let evilBytes = Data("../a/bbbb.txt".utf8)
        while let range = archive.range(of: safeBytes) {
            archive.replaceSubrange(range, with: evilBytes)
        }

        #expect(throws: ZipArchiveError.unsafePath("../a/bbbb.txt")) {
            _ = try StandardZipArchive.decode(archive)
        }
    }

    @Test("Size caps reject oversized entries, maxTotalSize, and spoofed DEFLATE zip bombs")
    func rejectsOversizedEntry() throws {
        let archive = try StandardZipArchive.encode([
            ZipEntry(path: "big.json", data: Data(repeating: 0x41, count: 4096), compress: true),
        ])

        #expect(throws: ZipArchiveError.sizeLimitExceeded("big.json")) {
            _ = try StandardZipArchive.decode(archive, maxEntrySize: 1024)
        }

        let twoEntries = try StandardZipArchive.encode([
            ZipEntry(path: "a.bin", data: Data(repeating: 1, count: 600), compress: false),
            ZipEntry(path: "b.bin", data: Data(repeating: 2, count: 600), compress: false),
        ])
        #expect(throws: ZipArchiveError.sizeLimitExceeded("b.bin")) {
            _ = try StandardZipArchive.decode(twoEntries, maxEntrySize: 1000, maxTotalSize: 1000)
        }

        // Spoofed central-directory uncompressedSize (100) on a 20 KB deflated stream triggers drainStream guard.
        var bomb = try StandardZipArchive.encode([
            ZipEntry(path: "bomb.json", data: Data(repeating: 0x42, count: 20_480), compress: true),
        ])
        let cdOffset = try #require(bomb.range(of: Data([0x50, 0x4B, 0x01, 0x02]))?.lowerBound)
        var spoofedSize = UInt32(100).littleEndian
        withUnsafeBytes(of: &spoofedSize) { bytes in
            bomb.replaceSubrange((cdOffset + 24)..<(cdOffset + 28), with: bytes)
        }
        #expect(throws: ZipArchiveError.sizeLimitExceeded("deflate")) {
            _ = try StandardZipArchive.decode(bomb)
        }
    }

    @Test("Unsupported compression method fails and 0-byte directory entries are skipped safely")
    func handlesUnsupportedMethodAndDirectoryEntries() throws {
        var unsupported = try StandardZipArchive.encode([
            ZipEntry(path: "file.txt", data: Data("hello".utf8), compress: false),
        ])
        let cdOffset = try #require(unsupported.range(of: Data([0x50, 0x4B, 0x01, 0x02]))?.lowerBound)
        var badMethod = UInt16(99).littleEndian
        withUnsafeBytes(of: &badMethod) { bytes in
            unsupported.replaceSubrange((cdOffset + 10)..<(cdOffset + 12), with: bytes)
        }
        #expect(throws: ZipArchiveError.unsupportedCompressionMethod(99)) {
            _ = try StandardZipArchive.decode(unsupported)
        }

        // Simulate a plain ZIP created by `zip -r` containing a 0-byte "assets/" directory entry.
        var withDir = try StandardZipArchive.encode([
            ZipEntry(path: "assetsX", data: Data(), compress: false),
            ZipEntry(path: "assets/img.jpg", data: Data([0xFF, 0xD8]), compress: false),
        ])
        let placeholder = Data("assetsX".utf8)
        let dirName = Data("assets/".utf8)
        while let range = withDir.range(of: placeholder) {
            withDir.replaceSubrange(range, with: dirName)
        }
        let decoded = try StandardZipArchive.decode(withDir)
        #expect(decoded.count == 1)
        #expect(decoded["assets/img.jpg"] == Data([0xFF, 0xD8]))
    }

    @Test("Corrupt DEFLATE stream bytes fail with decompressionFailed")
    func rejectsCorruptDeflateStream() {
        // RFC 1951 block type 3 (reserved/invalid) forces COMPRESSION_STATUS_ERROR immediately.
        let invalidDeflate = Data([0x06, 0xFF, 0xFF, 0xFF])
        #expect(throws: ZipArchiveError.decompressionFailed) {
            _ = try ZipDeflate.decompress(invalidDeflate, maxOutputSize: 1024)
        }
    }

    @Test("Non-ZIP garbage bytes fail with invalidArchive")
    func rejectsNonZipBytes() {
        #expect(throws: ZipArchiveError.invalidArchive) {
            _ = try StandardZipArchive.decode(Data("not a zip archive at all".utf8))
        }
    }
}
