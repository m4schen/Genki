import Foundation

/// A single file entry inside a standard `.zip` archive.
nonisolated struct ZipEntry: Equatable, Sendable {
    let path: String
    let data: Data
    let compress: Bool
}

nonisolated enum ZipArchiveError: Error, Equatable {
    case invalidArchive
    case unsafePath(String)
    case unsupportedCompressionMethod(UInt16)
    case crcMismatch(String)
    case compressionFailed
    case decompressionFailed
    case sizeLimitExceeded(String)
}

/// Pure-Swift standard `.zip` encoder and decoder backed by Apple's built-in
/// `Compression` framework (zero third-party dependencies, D-032, D-036).
///
/// Writes DEFLATE (`method 8`) for compressible entries (JSON) and STORE
/// (`method 0`) for already-compressed binary assets, and reads both methods.
/// Defends against Zip Slip path traversal, CRC-32 corruption, and zip bombs.
nonisolated enum StandardZipArchive {
    static let defaultMaxEntrySize = 128 * 1024 * 1024
    static let defaultMaxTotalSize = 1024 * 1024 * 1024

    private static let localHeaderSignature: UInt32 = 0x04034B50
    private static let centralHeaderSignature: UInt32 = 0x02014B50
    private static let endOfCentralDirSignature: UInt32 = 0x06054B50
    private static let utf8Flag: UInt16 = 0x0800
    private static let methodStore: UInt16 = 0
    private static let methodDeflate: UInt16 = 8

    static func encode(_ entries: [ZipEntry]) throws -> Data {
        var archive = Data()
        var centralDirectory = Data()

        for entry in entries {
            try validateSafePath(entry.path)
            let nameData = Data(entry.path.utf8)
            let crc = ZipCRC32.checksum(entry.data)
            let (method, payload) = try encodePayload(entry.data, compress: entry.compress)
            let meta = try makeEntryMeta(
                for: entry,
                method: method,
                crc: crc,
                payloadCount: payload.count,
                localOffset: archive.count
            )
            try appendLocalHeader(to: &archive, nameData: nameData, meta: meta, path: entry.path)
            archive.append(payload)
            try appendCentralHeader(to: &centralDirectory, nameData: nameData, meta: meta, path: entry.path)
        }

        let centralOffset = try exactUInt32(archive.count, path: "centralDirectory")
        let entryCount = try exactUInt16(entries.count, path: "entryCount")
        let centralSize = try exactUInt32(centralDirectory.count, path: "centralDirectory")
        archive.append(centralDirectory)
        appendEndOfCentralDirectory(
            to: &archive,
            entryCount: entryCount,
            centralSize: centralSize,
            centralOffset: centralOffset
        )
        return archive
    }

    static func decode(
        _ rawData: Data,
        maxEntrySize: Int = defaultMaxEntrySize,
        maxTotalSize: Int = defaultMaxTotalSize
    ) throws -> [String: Data] {
        let data = rawData.startIndex == 0 ? rawData : Data(rawData)
        let eocdOffset = try findEndOfCentralDirectory(in: data)
        let entryCount = Int(try data.readUInt16LE(at: eocdOffset + 10))
        let centralSize = Int(try data.readUInt32LE(at: eocdOffset + 12))
        let centralOffset = Int(try data.readUInt32LE(at: eocdOffset + 16))

        guard centralOffset >= 0, centralOffset + centralSize <= eocdOffset else {
            throw ZipArchiveError.invalidArchive
        }

        var cursor = centralOffset
        var totalDecoded = 0
        var results: [String: Data] = [:]

        for _ in 0..<entryCount {
            let (entry, nextCursor) = try decodeCentralEntry(
                in: data,
                cursor: cursor,
                maxEntrySize: maxEntrySize
            )
            cursor = nextCursor
            guard let entry else { continue }
            totalDecoded += entry.data.count
            guard totalDecoded <= maxTotalSize else {
                throw ZipArchiveError.sizeLimitExceeded(entry.path)
            }
            results[entry.path] = entry.data
        }
        return results
    }

    // MARK: Validation & Encoding

    private struct EntryMeta {
        let method: UInt16
        let crc: UInt32
        let compressedSize: UInt32
        let uncompressedSize: UInt32
        let localOffset: UInt32
    }

    private static func exactUInt16(_ value: Int, path: String) throws -> UInt16 {
        guard let converted = UInt16(exactly: value) else {
            throw ZipArchiveError.sizeLimitExceeded(path)
        }
        return converted
    }

    private static func exactUInt32(_ value: Int, path: String) throws -> UInt32 {
        guard let converted = UInt32(exactly: value) else {
            throw ZipArchiveError.sizeLimitExceeded(path)
        }
        return converted
    }

    private static func makeEntryMeta(
        for entry: ZipEntry,
        method: UInt16,
        crc: UInt32,
        payloadCount: Int,
        localOffset: Int
    ) throws -> EntryMeta {
        EntryMeta(
            method: method,
            crc: crc,
            compressedSize: try exactUInt32(payloadCount, path: entry.path),
            uncompressedSize: try exactUInt32(entry.data.count, path: entry.path),
            localOffset: try exactUInt32(localOffset, path: entry.path)
        )
    }

    private static func validateSafePath(_ path: String) throws {
        guard
            !path.isEmpty,
            !path.hasPrefix("/"),
            !path.contains("\\"),
            !path.contains("\0")
        else {
            throw ZipArchiveError.unsafePath(path)
        }
        let segments = path.split(separator: "/", omittingEmptySubsequences: false)
        if segments.contains("..") || segments.contains(".") || segments.contains("") {
            throw ZipArchiveError.unsafePath(path)
        }
    }

    private static func encodePayload(_ data: Data, compress: Bool) throws -> (UInt16, Data) {
        guard compress, !data.isEmpty else {
            return (methodStore, data)
        }
        let deflated = try ZipDeflate.compress(data)
        return deflated.count < data.count ? (methodDeflate, deflated) : (methodStore, data)
    }

    private static func appendLocalHeader(
        to buffer: inout Data,
        nameData: Data,
        meta: EntryMeta,
        path: String
    ) throws {
        let nameLen = try exactUInt16(nameData.count, path: path)
        buffer.appendUInt32LE(localHeaderSignature)
        buffer.appendUInt16LE(20)
        buffer.appendUInt16LE(utf8Flag)
        buffer.appendUInt16LE(meta.method)
        buffer.appendUInt16LE(0)
        buffer.appendUInt16LE(0)
        buffer.appendUInt32LE(meta.crc)
        buffer.appendUInt32LE(meta.compressedSize)
        buffer.appendUInt32LE(meta.uncompressedSize)
        buffer.appendUInt16LE(nameLen)
        buffer.appendUInt16LE(0)
        buffer.append(nameData)
    }

    private static func appendCentralHeader(
        to buffer: inout Data,
        nameData: Data,
        meta: EntryMeta,
        path: String
    ) throws {
        let nameLen = try exactUInt16(nameData.count, path: path)
        buffer.appendUInt32LE(centralHeaderSignature)
        buffer.appendUInt16LE(20)
        buffer.appendUInt16LE(20)
        buffer.appendUInt16LE(utf8Flag)
        buffer.appendUInt16LE(meta.method)
        buffer.appendUInt16LE(0)
        buffer.appendUInt16LE(0)
        buffer.appendUInt32LE(meta.crc)
        buffer.appendUInt32LE(meta.compressedSize)
        buffer.appendUInt32LE(meta.uncompressedSize)
        buffer.appendUInt16LE(nameLen)
        buffer.appendUInt16LE(0)
        buffer.appendUInt16LE(0)
        buffer.appendUInt16LE(0)
        buffer.appendUInt16LE(0)
        buffer.appendUInt32LE(0)
        buffer.appendUInt32LE(meta.localOffset)
        buffer.append(nameData)
    }

    private static func appendEndOfCentralDirectory(
        to buffer: inout Data,
        entryCount: UInt16,
        centralSize: UInt32,
        centralOffset: UInt32
    ) {
        buffer.appendUInt32LE(endOfCentralDirSignature)
        buffer.appendUInt16LE(0)
        buffer.appendUInt16LE(0)
        buffer.appendUInt16LE(entryCount)
        buffer.appendUInt16LE(entryCount)
        buffer.appendUInt32LE(centralSize)
        buffer.appendUInt32LE(centralOffset)
        buffer.appendUInt16LE(0)
    }
}

// MARK: - Decoding

extension StandardZipArchive {
    private nonisolated static func findEndOfCentralDirectory(in data: Data) throws -> Int {
        guard data.count >= 22 else { throw ZipArchiveError.invalidArchive }
        let minOffset = max(0, data.count - 65_557)
        var pos = data.count - 22
        while pos >= minOffset {
            if (try? data.readUInt32LE(at: pos)) == endOfCentralDirSignature {
                let commentLength = Int(try data.readUInt16LE(at: pos + 20))
                if pos + 22 + commentLength == data.count {
                    return pos
                }
            }
            pos -= 1
        }
        throw ZipArchiveError.invalidArchive
    }

    private nonisolated static func decodeCentralEntry(
        in data: Data,
        cursor: Int,
        maxEntrySize: Int
    ) throws -> (ZipEntry?, Int) {
        guard try data.readUInt32LE(at: cursor) == centralHeaderSignature else {
            throw ZipArchiveError.invalidArchive
        }
        let method = try data.readUInt16LE(at: cursor + 10)
        let expectedCRC = try data.readUInt32LE(at: cursor + 16)
        let compressedSize = Int(try data.readUInt32LE(at: cursor + 20))
        let uncompressedSize = Int(try data.readUInt32LE(at: cursor + 24))
        let nameLength = Int(try data.readUInt16LE(at: cursor + 28))
        let extraLength = Int(try data.readUInt16LE(at: cursor + 30))
        let commentLength = Int(try data.readUInt16LE(at: cursor + 32))
        let localOffset = Int(try data.readUInt32LE(at: cursor + 42))

        let nameStart = cursor + 46
        let nameEnd = nameStart + nameLength
        guard nameEnd <= data.count, let path = String(data: data[nameStart..<nameEnd], encoding: .utf8) else {
            throw ZipArchiveError.invalidArchive
        }
        let nextCursor = nameEnd + extraLength + commentLength
        if path.hasSuffix("/"), uncompressedSize == 0 {
            try validateSafePath(String(path.dropLast()))
            return (nil, nextCursor)
        }

        try validateSafePath(path)
        guard uncompressedSize <= maxEntrySize else {
            throw ZipArchiveError.sizeLimitExceeded(path)
        }

        let payload = try readLocalPayload(in: data, at: localOffset, compressedSize: compressedSize)
        let decoded = try decodePayload(payload, method: method, expectedSize: uncompressedSize, path: path)
        guard ZipCRC32.checksum(decoded) == expectedCRC else {
            throw ZipArchiveError.crcMismatch(path)
        }

        return (ZipEntry(path: path, data: decoded, compress: method == methodDeflate), nextCursor)
    }

    private nonisolated static func readLocalPayload(
        in data: Data,
        at localOffset: Int,
        compressedSize: Int
    ) throws -> Data {
        guard try data.readUInt32LE(at: localOffset) == localHeaderSignature else {
            throw ZipArchiveError.invalidArchive
        }
        let localNameLen = Int(try data.readUInt16LE(at: localOffset + 26))
        let localExtraLen = Int(try data.readUInt16LE(at: localOffset + 28))
        let dataStart = localOffset + 30 + localNameLen + localExtraLen
        let dataEnd = dataStart + compressedSize
        guard dataEnd <= data.count else { throw ZipArchiveError.invalidArchive }
        return Data(data[dataStart..<dataEnd])
    }

    private nonisolated static func decodePayload(
        _ payload: Data,
        method: UInt16,
        expectedSize: Int,
        path: String
    ) throws -> Data {
        switch method {
        case methodStore:
            guard payload.count == expectedSize else { throw ZipArchiveError.invalidArchive }
            return payload
        case methodDeflate:
            if expectedSize == 0 { return Data() }
            let inflated = try ZipDeflate.decompress(payload, maxOutputSize: expectedSize)
            guard inflated.count == expectedSize else {
                throw ZipArchiveError.sizeLimitExceeded(path)
            }
            return inflated
        default:
            throw ZipArchiveError.unsupportedCompressionMethod(method)
        }
    }
}
