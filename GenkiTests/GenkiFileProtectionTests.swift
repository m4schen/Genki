import Foundation
import SwiftData
import Testing
@testable import Genki

/// Tests for `NSFileProtectionComplete` store-file protection upgrade (T-021, D-012, D-036).
struct GenkiFileProtectionTests {
    @Test("Store, WAL, SHM, and external storage files receive .complete; siblings stay untouched")
    func upgradesEveryStoreRelatedFileToCompleteProtection() throws {
        let directory = try makeTempDirectory(prefix: "GenkiProtectionTest")
        defer { try? FileManager.default.removeItem(at: directory) }

        let storeURL = directory.appendingPathComponent("default.store")
        let walURL = URL(fileURLWithPath: storeURL.path + "-wal")
        let shmURL = URL(fileURLWithPath: storeURL.path + "-shm")
        let supportDir = directory.appendingPathComponent(".default_SUPPORT", isDirectory: true)
        let blobURL = supportDir.appendingPathComponent("blob-1")
        let unrelatedURL = directory.appendingPathComponent("unrelated.txt")
        try FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)

        for url in [storeURL, walURL, shmURL, blobURL, unrelatedURL] {
            try Data([1, 2, 3]).write(to: url)
        }

        var applied: [String: FileProtectionType] = [:]
        try GenkiStore.applyCompleteFileProtection(toStoreAt: storeURL) { url, protection in
            applied[url.lastPathComponent] = protection
        }

        #expect(applied["default.store"] == .complete)
        #expect(applied["default.store-wal"] == .complete)
        #expect(applied["default.store-shm"] == .complete)
        #expect(applied[".default_SUPPORT"] == .complete)
        #expect(applied["blob-1"] == .complete)
        #expect(applied["unrelated.txt"] == nil)
    }

    @Test("A vanished transient sidecar does not abort upgrading remaining store files")
    func ignoresTransientFileMissingErrorWhilePropagatingRealErrors() throws {
        let directory = try makeTempDirectory(prefix: "GenkiTOCTOUTest")
        defer { try? FileManager.default.removeItem(at: directory) }

        let storeURL = directory.appendingPathComponent("default.store")
        let walURL = URL(fileURLWithPath: storeURL.path + "-wal")
        let shmURL = URL(fileURLWithPath: storeURL.path + "-shm")
        for url in [storeURL, walURL, shmURL] {
            try Data([1, 2, 3]).write(to: url)
        }

        var succeeded: Set<String> = []
        try GenkiStore.applyCompleteFileProtection(toStoreAt: storeURL) { url, _ in
            if url == walURL {
                throw CocoaError(.fileNoSuchFile)
            }
            succeeded.insert(url.lastPathComponent)
        }

        #expect(succeeded.contains("default.store"))
        #expect(succeeded.contains("default.store-shm"))

        #expect(throws: CocoaError.self) {
            try GenkiStore.applyCompleteFileProtection(toStoreAt: storeURL) { _, _ in
                throw CocoaError(.fileWriteNoPermission)
            }
        }
    }

    @Test("Opening an existing on-disk store via GenkiStore invokes .complete protection even if inMemory is true")
    func makeContainerProtectsExistingOnDiskStore() throws {
        let directory = try makeTempDirectory(prefix: "GenkiContainerProtection")
        defer { try? FileManager.default.removeItem(at: directory) }

        let storeURL = directory.appendingPathComponent("genki.store")
        do {
            let initial = try GenkiStore.makeContainer(storeURL: storeURL)
            let record = HealthRecord(hospitalName: "Sample Hospital")
            let largeBlob = Data(repeating: 0xAA, count: 200_000)
            let attachment = RecordAttachment(sortOrder: 0, data: largeBlob, record: record)
            initial.mainContext.insert(record)
            initial.mainContext.insert(attachment)
            try initial.mainContext.save()
        }

        var protectedPaths: [String: FileProtectionType] = [:]
        _ = try GenkiStore.makeContainer(inMemory: true, storeURL: storeURL) { url, protection in
            protectedPaths[url.lastPathComponent] = protection
        }

        #expect(protectedPaths["genki.store"] == .complete)
        #expect(protectedPaths[".genki_SUPPORT"] == .complete)

#if !targetEnvironment(simulator)
        let realContainer = try GenkiStore.makeContainer(storeURL: storeURL)
        #expect(try realContainer.mainContext.fetchCount(FetchDescriptor<HealthRecord>()) == 1)
        let attributes = try FileManager.default.attributesOfItem(atPath: storeURL.path)
        #expect(attributes[.protectionKey] as? FileProtectionType == .complete)
#endif
    }

    private func makeTempDirectory(prefix: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
