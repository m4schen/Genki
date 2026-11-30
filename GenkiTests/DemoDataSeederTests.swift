import Foundation
import SwiftData
import Testing
@testable import Genki

/// Demo seeding (DEBUG builds only, D-030). Each test uses its own defaults
/// suite, so it never reads or writes the app's real "already seeded" flag.
struct DemoDataSeederTests {
    private static func freshDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "GenkiTests.\(UUID().uuidString)"))
    }

    @Test("An empty store gets three fictional English records for an English locale")
    func seedsEnglishRecords() throws {
        let container = try TestStore.makeContainer()
        let context = container.mainContext

        let didSeed = try DemoDataSeeder.seedIfNeeded(
            in: context,
            defaults: Self.freshDefaults(),
            locale: Locale(identifier: "en_US")
        )

        let records = try context.fetch(FetchDescriptor<HealthRecord>())
        let attachmentNames = records.flatMap(\.attachments).map(\.displayName).sorted()
        #expect(didSeed)
        #expect(records.count == 3)
        #expect(records.allSatisfy { $0.isDemo && $0.sourceLanguageCode == "en-US" })
        #expect(records.contains { $0.hospitalName == "Harborview General Hospital" })
        #expect(attachmentNames == ["Chest X-Ray (Demo)", "Fundus Photo (Demo)"])
    }

    @Test("An empty store gets three fictional Chinese records for a Chinese locale")
    func seedsChineseRecords() throws {
        let container = try TestStore.makeContainer()
        let context = container.mainContext

        let didSeed = try DemoDataSeeder.seedIfNeeded(
            in: context,
            defaults: Self.freshDefaults(),
            locale: Locale(identifier: "zh_CN")
        )

        let records = try context.fetch(FetchDescriptor<HealthRecord>())
        let attachments = records.flatMap(\.attachments)
        #expect(didSeed)
        #expect(records.count == 3)
        #expect(records.allSatisfy { $0.isDemo && $0.sourceLanguageCode == "zh-Hans" })
        #expect(attachments.map(\.source).sorted() == ["demo", "demo"])
        #expect(attachments.map(\.displayName).sorted() == ["眼底照相（演示）", "胸部 X 线（演示）"])
    }

    @Test("Seeding twice adds nothing the second time")
    func seedingIsIdempotent() throws {
        let container = try TestStore.makeContainer()
        let context = container.mainContext
        let defaults = try Self.freshDefaults()

        try DemoDataSeeder.seedIfNeeded(in: context, defaults: defaults, locale: Locale(identifier: "en_US"))
        let secondRun = try DemoDataSeeder.seedIfNeeded(
            in: context,
            defaults: defaults,
            locale: Locale(identifier: "zh_CN")
        )

        #expect(!secondRun)
        #expect(try context.fetchCount(FetchDescriptor<HealthRecord>()) == 3)
    }

    @Test("A store that already has records is never seeded")
    func leavesExistingStoreAlone() throws {
        let container = try TestStore.makeContainer()
        let context = container.mainContext
        context.insert(HealthRecord(hospitalName: "Sample Hospital"))

        let didSeed = try DemoDataSeeder.seedIfNeeded(
            in: context,
            defaults: Self.freshDefaults(),
            locale: Locale(identifier: "en_US")
        )

        #expect(!didSeed)
        #expect(try context.fetchCount(FetchDescriptor<HealthRecord>()) == 1)
    }
}
