import Compression
import Foundation

/// Raw DEFLATE codec (RFC 1951) backed by Apple's `Compression` framework
/// (`COMPRESSION_ZLIB`), matching ZIP compression method 8 without third-party
/// dependencies (D-032, D-036).
nonisolated enum ZipDeflate {
    static func compress(_ input: Data) throws -> Data {
        try process(
            input,
            operation: COMPRESSION_STREAM_ENCODE,
            maxOutputSize: max(input.count + input.count / 100 + 1024, 4096)
        )
    }

    static func decompress(_ input: Data, maxOutputSize: Int) throws -> Data {
        try process(input, operation: COMPRESSION_STREAM_DECODE, maxOutputSize: maxOutputSize)
    }

    private static func streamError(for operation: compression_stream_operation) -> ZipArchiveError {
        operation == COMPRESSION_STREAM_ENCODE
            ? .compressionFailed
            : .decompressionFailed
    }

    private static func process(
        _ input: Data,
        operation: compression_stream_operation,
        maxOutputSize: Int
    ) throws -> Data {
        let dummy = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        defer { dummy.deallocate() }
        var stream = compression_stream(
            dst_ptr: dummy,
            dst_size: 0,
            src_ptr: UnsafePointer(dummy),
            src_size: 0,
            state: nil
        )
        let initStatus = compression_stream_init(&stream, operation, COMPRESSION_ZLIB)
        guard initStatus == COMPRESSION_STATUS_OK else {
            throw streamError(for: operation)
        }
        defer { compression_stream_destroy(&stream) }

        return try input.withUnsafeBytes { rawBuffer -> Data in
            stream.src_ptr = rawBuffer.bindMemory(to: UInt8.self).baseAddress ?? UnsafePointer(dummy)
            stream.src_size = input.count
            return try drainStream(&stream, operation: operation, maxOutputSize: maxOutputSize)
        }
    }

    private static func drainStream(
        _ stream: inout compression_stream,
        operation: compression_stream_operation,
        maxOutputSize: Int
    ) throws -> Data {
        let chunkSize = 64 * 1024
        let dstBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: chunkSize)
        defer { dstBuffer.deallocate() }

        var output = Data()
        let flags = Int32(COMPRESSION_STREAM_FINALIZE.rawValue)

        while true {
            stream.dst_ptr = dstBuffer
            stream.dst_size = chunkSize
            let status = compression_stream_process(&stream, flags)
            let produced = chunkSize - stream.dst_size
            if produced > 0 {
                if output.count + produced > maxOutputSize {
                    throw ZipArchiveError.sizeLimitExceeded("deflate")
                }
                output.append(dstBuffer, count: produced)
            }
            if status == COMPRESSION_STATUS_END {
                return output
            }
            if status != COMPRESSION_STATUS_OK {
                throw streamError(for: operation)
            }
        }
    }
}

/// Standard IEEE 802.3 CRC-32 used by ZIP headers.
nonisolated enum ZipCRC32 {
    static let table: [UInt32] = (0..<256).map { index -> UInt32 in
        var value = UInt32(index)
        for _ in 0..<8 {
            value = (value & 1) != 0 ? (0xEDB88320 ^ (value >> 1)) : (value >> 1)
        }
        return value
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            let lookup = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = table[lookup] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }
}

extension Data {
    nonisolated mutating func appendUInt16LE(_ value: UInt16) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }

    nonisolated mutating func appendUInt32LE(_ value: UInt32) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }

    nonisolated func readUInt16LE(at offset: Int) throws -> UInt16 {
        guard offset >= 0, offset + 2 <= count else { throw ZipArchiveError.invalidArchive }
        return UInt16(self[offset]) | (UInt16(self[offset + 1]) << 8)
    }

    nonisolated func readUInt32LE(at offset: Int) throws -> UInt32 {
        guard offset >= 0, offset + 4 <= count else { throw ZipArchiveError.invalidArchive }
        let byte0 = UInt32(self[offset])
        let byte1 = UInt32(self[offset + 1]) << 8
        let byte2 = UInt32(self[offset + 2]) << 16
        let byte3 = UInt32(self[offset + 3]) << 24
        return byte0 | byte1 | byte2 | byte3
    }
}
