import Foundation
import SwiftData
import UIKit

/// Inserts fictional local sample records for development without touching a
/// non-empty store. Runs only in DEBUG builds and matches the active locale
/// (`en` or `zh-Hans`, D-030).
@MainActor
enum DemoDataSeeder {
    @discardableResult
    static func seedIfNeeded(
        in modelContext: ModelContext,
        defaults: UserDefaults = .standard,
        locale: Locale = .current
    ) throws -> Bool {
#if DEBUG
        let defaultsKey = "didSeedHealthRecordDemoData"
        guard !defaults.bool(forKey: defaultsKey) else {
            return false
        }

        var descriptor = FetchDescriptor<HealthRecord>()
        descriptor.fetchLimit = 1

        guard try modelContext.fetch(descriptor).isEmpty else {
            defaults.set(true, forKey: defaultsKey)
            return false
        }

        let isChinese = locale.language.languageCode?.identifier == "zh"
        let seed = DemoRecordFixtures.makeSeed(isChinese: isChinese)
        seed.records.forEach(modelContext.insert)

        addImageAsset(
            named: "DemoChestXray",
            displayName: seed.chestXrayTitle,
            to: seed.records[0],
            in: modelContext
        )
        addImageAsset(
            named: "DemoFundus",
            displayName: seed.fundusTitle,
            to: seed.records[1],
            in: modelContext
        )

        try modelContext.save()
        defaults.set(true, forKey: defaultsKey)
        return true
#else
        return false
#endif
    }

#if DEBUG
    private static func addImageAsset(
        named assetName: String,
        displayName: String,
        to record: HealthRecord,
        in modelContext: ModelContext
    ) {
        guard
            let image = UIImage(named: assetName),
            let imageData = image.jpegData(compressionQuality: 0.9)
        else {
            return
        }

        let attachment = RecordAttachment(
            sortOrder: record.attachments.count,
            kind: AttachmentKind.medicalImage.rawValue,
            contentType: "public.jpeg",
            displayName: displayName,
            source: AttachmentSource.demo.rawValue,
            data: imageData,
            record: record
        )
        modelContext.insert(attachment)
    }
#endif
}

#if DEBUG
private struct DemoSeedBundle {
    let records: [HealthRecord]
    let chestXrayTitle: String
    let fundusTitle: String
}

/// Separate DEBUG-only fictional datasets for `en` and `zh-Hans` so demo prose
/// never pollutes `Localizable.xcstrings` (D-030).
@MainActor
private enum DemoRecordFixtures {
    static func makeSeed(isChinese: Bool) -> DemoSeedBundle {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let checkupDate = calendar.date(byAdding: .day, value: -18, to: today) ?? today
        let eyeDate = calendar.date(byAdding: .day, value: -46, to: today) ?? today
        let followUp = calendar.date(byAdding: .month, value: 12, to: today)
        let visitDate = calendar.date(byAdding: .day, value: -72, to: today) ?? today

        if isChinese {
            return DemoSeedBundle(
                records: [
                    chineseCheckup(occurredAt: checkupDate),
                    chineseEyeTest(occurredAt: eyeDate, followUpDate: followUp),
                    chineseVisit(occurredAt: visitDate),
                ],
                chestXrayTitle: "胸部 X 线（演示）",
                fundusTitle: "眼底照相（演示）"
            )
        }

        return DemoSeedBundle(
            records: [
                englishCheckup(occurredAt: checkupDate),
                englishEyeTest(occurredAt: eyeDate, followUpDate: followUp),
                englishVisit(occurredAt: visitDate),
            ],
            chestXrayTitle: "Chest X-Ray (Demo)",
            fundusTitle: "Fundus Photo (Demo)"
        )
    }

    private static func englishCheckup(occurredAt: Date) -> HealthRecord {
        HealthRecord(
            sourceLanguageCode: "en-US",
            isDemo: true,
            occurredAt: occurredAt,
            hospitalName: "Harborview General Hospital",
            department: "Health Screening Center",
            doctorName: "Dr. Taylor",
            category: HealthRecordCategory.checkup.rawValue,
            medicalRecordNumber: "DEMO-2026-001",
            visitReason: "Annual health checkup",
            diagnosisOrConclusion: "Overall checkup showed no remarkable findings. Routine annual follow-up advised.",
            examinationResults: """
            Chest X-ray: Clear lung markings bilaterally; no active pulmonary lesion noted.
            CBC & metabolic panel: Key values within laboratory reference ranges.
            """,
            doctorAdvice: "Maintain balanced nutrition and regular exercise; schedule next annual checkup.",
            notes: "Demo record: try searching \"Harborview\", \"checkup\", \"X-ray\", or \"lung\".",
            rawOCRText: """
            Harborview General Hospital — Annual Health Checkup Report
            Exams: Chest X-ray, CBC, Liver & Kidney Panel
            Conclusion: Chest X-ray unremarkable
            """
        )
    }

    private static func englishEyeTest(occurredAt: Date, followUpDate: Date?) -> HealthRecord {
        HealthRecord(
            sourceLanguageCode: "en-US",
            isDemo: true,
            occurredAt: occurredAt,
            hospitalName: "ClearSight Eye Clinic",
            department: "Ophthalmology",
            doctorName: "Dr. Patel",
            category: HealthRecordCategory.test.rawValue,
            medicalRecordNumber: "DEMO-EYE-002",
            visitReason: "Mild eye strain when focusing on distant objects; vision and fundus exam.",
            diagnosisOrConclusion: "Mild bilateral myopia; fundus unremarkable.",
            examinationResults: """
            Visual acuity: Right eye 0.8, Left eye 0.8.
            Fundus photography: Sharp optic disc margins; macula unremarkable.
            """,
            doctorAdvice: "Take regular visual breaks; return promptly if visual distortion or floaters appear.",
            followUpDate: followUpDate,
            notes: "Demo record: try searching \"Ophthalmology\", \"fundus\", \"myopia\", or \"ClearSight\".",
            rawOCRText: """
            ClearSight Eye Clinic — Ophthalmology Exam Report
            Items: Visual Acuity, IOP, Fundus Photography
            Impression: Mild bilateral myopia; fundus unremarkable
            """
        )
    }

    private static func englishVisit(occurredAt: Date) -> HealthRecord {
        HealthRecord(
            sourceLanguageCode: "en-US",
            isDemo: true,
            occurredAt: occurredAt,
            hospitalName: "Riverside Medical Center",
            department: "Internal Medicine",
            doctorName: "Dr. Morgan",
            category: HealthRecordCategory.visit.rawValue,
            medicalRecordNumber: "DEMO-OPD-003",
            visitReason: "Sore throat and nasal congestion for two days, no significant fever.",
            diagnosisOrConclusion: "Acute upper respiratory tract infection.",
            examinationResults: "Mild pharyngeal erythema; lungs clear to auscultation.",
            medications: "Acetaminophen tablets (as directed if needed).",
            doctorAdvice: "Stay hydrated and rest; return for re-evaluation if high fever persists or symptoms worsen.",
            notes: "Demo record: try searching \"Riverside\", \"respiratory\", \"throat\", or \"Acetaminophen\".",
            rawOCRText: """
            Riverside Medical Center — Outpatient Visit Note
            Chief Complaint: Sore throat and nasal congestion for 2 days
            Diagnosis: Acute upper respiratory tract infection
            """
        )
    }

    private static func chineseCheckup(occurredAt: Date) -> HealthRecord {
        HealthRecord(
            sourceLanguageCode: "zh-Hans",
            isDemo: true,
            occurredAt: occurredAt,
            hospitalName: "上海市第一人民医院",
            department: "健康管理中心",
            doctorName: "王医生",
            category: HealthRecordCategory.checkup.rawValue,
            medicalRecordNumber: "DEMO-2026-001",
            visitReason: "年度健康体检",
            diagnosisOrConclusion: "体检总体未见明显异常，建议保持规律作息并按年度复查。",
            examinationResults: """
            胸部 X 线：双肺纹理清晰，未见明显活动性病变。
            血常规、肝肾功能：主要指标在参考范围内。
            """,
            doctorAdvice: "均衡饮食、规律运动，每年复查一次。",
            notes: "演示记录：可搜索“第一人民医院”“体检”“胸片”或“胸部”。",
            rawOCRText: """
            上海市第一人民医院 健康体检报告
            检查项目：胸片、血常规、肝肾功能
            结论：胸部 X 线未见明显异常
            """
        )
    }

    private static func chineseEyeTest(occurredAt: Date, followUpDate: Date?) -> HealthRecord {
        HealthRecord(
            sourceLanguageCode: "zh-Hans",
            isDemo: true,
            occurredAt: occurredAt,
            hospitalName: "复旦大学附属眼耳鼻喉科医院",
            department: "眼科",
            doctorName: "陈医生",
            category: HealthRecordCategory.test.rawValue,
            medicalRecordNumber: "DEMO-EYE-002",
            visitReason: "近期看远处容易疲劳，进行视力和眼底检查。",
            diagnosisOrConclusion: "双眼轻度近视，眼底未见明显异常。",
            examinationResults: """
            视力检查：右眼 0.8，左眼 0.8。
            眼底照相：视盘边界清，黄斑区未见明显异常。
            """,
            doctorAdvice: "注意用眼休息；若出现视物变形或黑影，应及时复诊。",
            followUpDate: followUpDate,
            notes: "演示记录：可搜索“眼科”“眼底”“近视”或“复旦”。",
            rawOCRText: """
            复旦大学附属眼耳鼻喉科医院 眼科检查报告
            项目：视力、眼压、眼底照相
            印象：双眼轻度近视，眼底未见明显异常
            """
        )
    }

    private static func chineseVisit(occurredAt: Date) -> HealthRecord {
        HealthRecord(
            sourceLanguageCode: "zh-Hans",
            isDemo: true,
            occurredAt: occurredAt,
            hospitalName: "上海交通大学医学院附属瑞金医院",
            department: "普通内科",
            doctorName: "李医生",
            category: HealthRecordCategory.visit.rawValue,
            medicalRecordNumber: "DEMO-OPD-003",
            visitReason: "咽痛、鼻塞两天，无明显发热。",
            diagnosisOrConclusion: "急性上呼吸道感染。",
            examinationResults: "咽部轻度充血；肺部听诊未见明显异常。",
            medications: "对乙酰氨基酚片（必要时服用）。",
            doctorAdvice: "多饮水并充分休息；若持续高热或症状加重，及时复诊。",
            notes: "演示记录：可搜索“瑞金医院”“呼吸道感染”“咽痛”或药名。",
            rawOCRText: """
            瑞金医院 门诊病历
            主诉：咽痛、鼻塞两天
            诊断：急性上呼吸道感染
            """
        )
    }
}
#endif
