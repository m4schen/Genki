import Foundation
import SwiftData
import Testing
@testable import Genki

/// Tests for `NSFileProtectionComplete` store-file protection upgrade (T-021, D-012, D-036).
struct GenkiFileProtectionTests {
    @Test("Store, WAL, SHM, and external storage files receive .complete; siblings stay untouched")
    func upgradesEveryStoreRelatedFileToCompleteProtection() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GenkiProtectionTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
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

    @Test("Opening an on-disk store via GenkiStore applies file protection without errors")
    func makeContainerProtectsOnDiskStore() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GenkiContainerProtection-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let storeURL = directory.appendingPathComponent("genki.store")
        let container = try GenkiStore.makeContainer(storeURL: storeURL)
        container.mainContext.insert(HealthRecord(hospitalName: "Sample Hospital"))
        try container.mainContext.save()

        #expect(FileManager.default.fileExists(atPath: storeURL.path))
#if !targetEnvironment(simulator)
        let attributes = try FileManager.default.attributesOfItem(atPath: storeURL.path)
        #expect(attributes[.protectionKey] as? FileProtectionType == .complete)
#endif
    }
}
