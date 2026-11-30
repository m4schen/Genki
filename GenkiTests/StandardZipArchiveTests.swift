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

    @Test("Size caps reject oversized entries (zip-bomb defense)")
    func rejectsOversizedEntry() throws {
        let archive = try StandardZipArchive.encode([
            ZipEntry(path: "big.json", data: Data(repeating: 0x41, count: 4096), compress: true),
        ])

        #expect(throws: ZipArchiveError.sizeLimitExceeded("big.json")) {
            _ = try StandardZipArchive.decode(archive, maxEntrySize: 1024)
        }
    }

    @Test("Non-ZIP garbage bytes fail with invalidArchive")
    func rejectsNonZipBytes() {
        #expect(throws: ZipArchiveError.invalidArchive) {
            _ = try StandardZipArchive.decode(Data("not a zip archive at all".utf8))
        }
    }
}
