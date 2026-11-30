# Glossary / 术语表

Use these terms consistently across English (`en`) UI copy, Simplified Chinese (`zh-Hans`) translations, code, and bilingual docs (D-028, D-029). Add new domain terms here before introducing them in code or UI.

| English (UI & Docs) | 中文 (UI & 文档) | Code | Meaning / 含义 |
|---|---|---|---|
| Health Record | 健康记录 | `HealthRecord` | One health event: a visit, checkup, test, or other entry with its fields and attachments / 单次健康事件及其字段与附件 |
| Visit | 就诊 | `.visit` | Outpatient, emergency, or inpatient care. Legacy values: 门诊, 急诊, 住院 / 门诊、急诊或住院记录 |
| Checkup | 体检 | `.checkup` | A routine physical or health screening / 常规或年度健康体检 |
| Test | 检查 | `.test` | An exam or lab test report. Legacy values: 检查 / 检验, 检查报告, 检验报告 / 检查或检验报告 |
| Other | 其他 | `.other` | Any record not fitting the three primary categories / 其他类型健康资料 |
| Hospital or Clinic | 医院或体检机构 | `hospitalName` | Hospital, clinic, or checkup center. Transfer ID: `institution.name` / 就诊医院、诊所或体检机构 |
| Department | 科室 | `department` | Clinical department or specialty / 就诊或检查科室 |
| Doctor | 医生 | `doctorName` | Attending or reporting clinician / 接诊或报告医生 |
| Record Number | 记录编号 | `medicalRecordNumber` | Visit, inpatient, or report number from the institution. Sensitive: never log it / 门诊号、住院号或报告编号（敏感信息，禁止记录日志） |
| Reason or Main Symptoms | 就诊原因或主要症状 | `visitReason` | Chief complaint or purpose of visit / 主诉或本次就诊原因 |
| Diagnosis or Conclusion | 诊断或结论 | `diagnosisOrConclusion` | The doctor's diagnosis, or a report's conclusion when nothing was diagnosed / 医生诊断或检查报告结论 |
| Examination or Lab Results | 检查或检验结果 | `examinationResults` | Findings and measured values, kept as free text / 检查所见与检验指标（自由文本） |
| Prescriptions or Medications | 处方或用药 | `medications` | Prescribed or taken medications / 处方药物或用药记录 |
| Doctor's Advice or Next Steps | 医生建议或后续安排 | `doctorAdvice` | Clinician orders and follow-up instructions / 医嘱与后续安排 |
| Follow-Up Date | 复查日期 | `followUpDate` | When the patient should return / 预约或建议复查日期 |
| Personal Notes | 个人备注 | `notes` | Patient's own private notes / 患者自行补充的备注 |
| Documents & Images | 资料与影像 | `RecordAttachment` | Stored bytes (external storage) plus kind, source, and sort order / 病历文档与医学影像附件 |
| Document | 文档 | `.document` | Scanned paper report or imported document / 扫描纸质报告或文档 |
| Medical Image | 医学影像 | `.medicalImage` | X-ray, fundus photo, CT, and similar imaging / 胸片、眼底照相等医学影像 |
| Photo | 照片 | `.photo` | General photo attachment / 普通照片 |
| Other File | 其他资料 | `.other` | Other attached file / 其他格式附件 |
| Source | 来源 | `AttachmentSource` | How bytes arrived: `scanner`, `photoLibrary`, `fileImport`, `demo` / 附件来源 |
| Raw OCR Text | OCR 原文 | `rawOCRText` | Unedited Vision output, kept for search and verification / 未加工的端侧 OCR 原文，用于搜索与核对 |
| Extracted Fields | 提取字段 | `ExtractedHealthFields` | Suggestions parsed from OCR text, including a category guess. Only fills fields still at default / 从 OCR 提取的候选字段，仅填充未修改字段 |
| Record Draft | 记录草稿 | `RecordDraft` | The form's unsaved state. Nothing touches the store until Save / 表单未保存草稿，点击保存前不写库 |
| Field Origin | 字段来源 | `FieldOrigin`, `DraftField` | Where a form value came from: `defaultValue`, `suggestedByOCR`, or `userOwned` / 表单字段状态，保证 OCR 不覆盖人工输入 |
| Demo | 演示 | `isDemo` | Fictional seed data, DEBUG builds only (D-030) / 仅 Debug 提供的虚构演示记录 |
| Transfer Record | 传输记录 | `HealthRecordTransferRecord` | A versioned, `Sendable` snapshot detached from SwiftData; unit of backup (D-022, D-032) / 与 SwiftData 解耦的版本化备份单元 |
| Backup | 备份 | `manifest.json`, `records.json`, `assets/` | Full archive export, encrypted (`.genkibackup`) by default or plain `.zip` (D-022, D-023, D-032) / 全量备份导出（默认加密，可选明文 zip） |
| From OCR | 来自 OCR | — | Marker showing OCR filled a field not yet edited or confirmed by the user (D-014) / 标示该字段由 OCR 辅助填写且待核对 |
| App Lock | 应用锁 | — | Optional Face ID / passcode gate plus app-switcher privacy cover (D-013) / 可选生物识别/密码锁与后台遮罩 |
| Milestone | 里程碑 | M0 … M5 | A stage of the v1 plan (D-019) / v1 开发阶段 |
