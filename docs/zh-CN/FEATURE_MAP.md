# 功能地图

[English](../en/FEATURE_MAP.md) | 简体中文

记录 Genki 当前已实现的功能、v1 必做范围及对应代码位置。功能状态变动时，须同步更新 `docs/en/FEATURE_MAP.md` 与 `docs/zh-CN/FEATURE_MAP.md`。[../TODO.md](../TODO.md) 中的任务通过功能 ID（如 `F6.4`）关联到本文。

**状态说明**：`shipped` 端到端已交付 · `partial` 部分完成（存在已知缺口） · `planned` 已确认待开发 · `deferred` 延后至 v1 之后
**v1 范围**：`yes` 首个 App Store 版本必做 · `post` v1 之后再做（D-006）

最近一次对照代码核验：2026-12-01，分支 `feat/m1-backup-restore`。

## F1 健康记录

| ID | 功能 | 状态 | v1 | 代码位置 | 说明 |
|---|---|---|---|---|---|
| F1.1 | 手动创建记录 | shipped | yes | `NewHealthRecordView.swift`, `RecordFormSections.swift`, `RecordDraft.swift` | 支持日期、机构、科室、结论；更多字段收折在“更多信息”下 |
| F1.2 | 记录分类：就诊 / 体检 / 检查 / 其他 | shipped | yes | `HealthRecord.swift` `HealthRecordCategory` | 以原始字符串持久化（D-002）；`categoryValue` 兼容历史中文值 |
| F1.3 | 编辑已有记录 | planned | yes | — | 包括编辑字段与增删附件（T-010） |
| F1.4 | 删除记录 | shipped | yes | `ContentView.swift` `delete(_:)` | 左滑操作后弹二次确认；显式保存，失败自动回滚（T-008） |
| F1.5 | 复查日期 | partial | yes | `HealthRecord.followUpDate` | 已保存并展示；本地提醒通知延至 v1 后（T-015） |
| F1.6 | 保存可靠性 | shipped | yes | `RecordDraft.save(in:)` | 显式 `save()`；失败弹窗提示、保持表单打开并只撤销本次插入（T-009） |
| F1.7 | 单应用多人档案（家庭成员） | deferred | post | — | v1 为单人每安装（D-005、T-037） |

## F2 资料采集

| ID | 功能 | 状态 | v1 | 代码位置 | 说明 |
|---|---|---|---|---|---|
| F2.1 | 扫描纸质文档 | shipped | yes | `DocumentScannerView.swift` | 仅真机可用；完整回调页面、取消与失败 |
| F2.2 | 导入照片与医学影像 | shipped | yes | `NewHealthRecordView.importPhotos` | 单次最多 20 张，仅图片 |
| F2.3 | 导入 PDF 与文件 | planned | yes | — | `AttachmentSource.fileImport` 已定义，导入入口与 PDF OCR 待做（T-013） |
| F2.4 | 附件类型：文档 / 医学影像 / 照片 / 其他资料 | shipped | yes | `AttachmentKind` | 字节存 `.externalStorage`；默认显示名在展示层动态本地化（D-029） |

## F3 OCR 与字段提取

| ID | 功能 | 状态 | v1 | 代码位置 | 说明 |
|---|---|---|---|---|---|
| F3.1 | 端侧 OCR（zh-Hans、zh-Hant、en-US） | shipped | yes | `OCRService.recognize` | Vision `.accurate`，后台线程执行；语言无关分页符（D-029） |
| F3.2 | 从 OCR 文本提取结构化字段 | shipped | yes | `OCRService.swift` `HealthFieldExtractor` | v1 覆盖中文报告标签（T-002、T-042 已修复空标签误吞、全角数字日期与医生建议误识别）；英文报告提取排入 Post-v1（T-045、D-029） |
| F3.3 | 仅填充空白默认字段 | shipped | yes | `RecordDraft.swift` `DraftField.suggest` | 仅写入处于默认值的字段，含日期与分类（T-038、ARCHITECTURE.md §4） |
| F3.4 | 按正文猜测记录类型 | shipped | yes | `HealthFieldExtractor.category(in:)` | 关键词匹配；用户手选分类绝不被覆盖 |
| F3.5 | 为 OCR 填入字段显示“来自 OCR”角标 | planned | yes | — | 字段来源已跟踪（`FieldOrigin.suggestedByOCR`）；角标 UI 见 T-022（D-014） |

## F4 浏览与搜索

| ID | 功能 | 状态 | v1 | 代码位置 | 说明 |
|---|---|---|---|---|---|
| F4.1 | 按月份分组的时间线 | shipped | yes | `RecordTimeline.monthSections(of:calendar:)` | 已有单元测试 |
| F4.2 | 全文搜索（含 OCR 原文） | shipped | yes | `RecordTimeline.filter(_:matching:)` | 内存过滤，已有单元测试；千条压测见 T-018 |
| F4.3 | 按分类 / 机构 / 时间范围筛选 | deferred | post | — | （T-016） |
| F4.4 | iPad 双栏布局（侧栏 + 详情） | planned | yes | — | 当前仍为 `NavigationStack`，待改 `NavigationSplitView`（T-012） |

## F5 查看与分享

| ID | 功能 | 状态 | v1 | 代码位置 | 说明 |
|---|---|---|---|---|---|
| F5.1 | 记录详情页 | shipped | yes | `HealthRecordDetailView.swift` | |
| F5.2 | 附件原图查看器 | shipped | yes | `HealthRecordDetailView.swift` `AttachmentViewer` | |
| F5.3 | 通过系统分享面板分享原始图片 | planned | yes | — | 仅用户主动触发（红线 #1、D-032、T-023） |
| F5.4 | 导出排版精美的单条 PDF 摘要 | deferred | post | — | （T-036） |

## F6 数据安全与隐私

| ID | 功能 | 状态 | v1 | 代码位置 | 说明 |
|---|---|---|---|---|---|
| F6.1 | 纯本地存储，关闭 CloudKit | shipped | yes | `GenkiStore.swift` `cloudKitDatabase: .none` | D-001 |
| F6.2 | 锁屏期间数据不可读 | partial | yes | `Genki/Genki.entitlements`, `GenkiStore.swift` | `NSFileProtectionComplete` 权限与启动升级既有库文件已落地（D-012、D-036、T-021），待真机实测验证 `.complete` |
| F6.3 | 可选应用锁（面容 ID / 密码）与后台遮罩 | planned | yes | — | 默认关闭（D-013、T-024） |
| F6.4 | 全量备份导出与幂等恢复 | shipped | yes | `BackupArchive.swift`, `BackupRestoreEngine.swift`, `EncryptedArchiveCodec.swift`, `StandardZipArchive.swift`, `BackupExportSheet.swift`, `BackupRestoreSheet.swift` | 支持默认加密 `.genkibackup`（AEA scrypt）与明文 `.zip`（`Compression`）；SHA-256 校验；D-031 Q-1 冲突选择与 Q-2 损坏中止/救援；首页 `...` 菜单与 UTType 打开（T-014） |
| F6.5 | Schema 版本管理与迁移 | shipped | yes | `GenkiSchema.swift`, `GenkiStore.swift` | `GenkiSchemaV1`（1.0.0）+ `GenkiSchemaMigrationPlan` 含磁盘旧库升级测试（T-007）及异常恢复页（T-041） |
| F6.6 | 日志不泄露任何健康内容 | shipped | yes | `scripts/check_guardrails.py` | 已通过 CI 静态门禁强制校验（红线 #5、D-034） |

## F7 集成与传输

| ID | 功能 | 状态 | v1 | 代码位置 | 说明 |
|---|---|---|---|---|---|
| F7.1 | 传输类型（`HealthRecordTransferRecord` 等） | shipped | yes | `HealthRecordTransfer.swift`, `HealthRecordTransferMapper.swift` | 已冻结 v1 传输类型（`schemaVersion = 1`），完整覆盖全部业务字段、附件元数据、无损 `AttachmentKind` 映射与毫秒精度 ISO-8601 编解码（D-018、D-032、D-036、T-014） |
| F7.2 | 同步 / Apple Health 适配脚手架 | deferred | no | — | 已在 dc4b287 移除（T-025）；新边界随 T-034/T-035 重建 |
| F7.3 | 个人 iCloud 同步 | deferred | post | — | 仅私有数据库，须另立决策（T-034） |
| F7.4 | 写入 Apple 健康 / 用药 | deferred | post | — | HealthKit 临床记录接口仅只读（T-035） |

## F8 平台与工程质量

| ID | 功能 | 状态 | v1 | 代码位置 | 说明 |
|---|---|---|---|---|---|
| F8.1 | iPhone + iPad 双端一等公民（iOS 26.0+） | partial | yes | `Genki.xcodeproj` | 最低系统 26.0（D-033）；iPad 分栏待做（T-012、D-008） |
| F8.2 | 本地化：英文源语言 + 简体中文翻译 | shipped | yes | `Genki/Localizable.xcstrings`, `Genki/InfoPlist.xcstrings` | `en` 源 + `zh-Hans`，由 `check_i18n.py` 守门（D-029、T-011） |
| F8.3 | 无障碍支持 | partial | yes | 列表行与表单视图 | 已有标签与合并朗读；M4 重构后做全量 VoiceOver 与 AX5 审计（T-017） |
| F8.4 | 单元测试（Swift Testing） | shipped | yes | `GenkiTests/` | 含真实 Vision OCR 渲染图测试（T-001、T-004） |
| F8.5 | 质量门禁：Lint、CRAP、红线、文档同步、I18N、重复度、变异测试 | partial | yes | `.swiftlint.yml`, `scripts/` | Lint、CRAP、红线、文档同步、I18N 已上线；重复度（T-005）与变异测试 Spike（T-006）待做（D-026、D-027、D-034） |
| F8.6 | GitHub Actions CI | shipped | yes | `.github/workflows/ci.yml`, `scripts/ci_simulator.py` | 在 `macos-26` 上运行红线、文档同步、I18N、Lint、构建测试（警告即错误）与 CRAP（T-020、T-043） |
| F8.7 | Swift 6 语言模式 | shipped | yes | 构建配置 | 通过 `nonisolated` 值类型从根因修复（T-019、D-016） |
| F8.8 | UI 冒烟测试 | planned | yes | — | 1 条 XCUITest 主链路（D-020、T-026） |
| F8.9 | Apache-2.0 开源协议 | shipped | yes | `LICENSE` | （T-027、D-017） |

## F9 开发支持

| ID | 功能 | 状态 | v1 | 代码位置 | 说明 |
|---|---|---|---|---|---|
| F9.1 | 演示数据（仅 DEBUG） | shipped | yes | `DemoDataSeeder.swift` | 随语言切换的 `en` / `zh-Hans` 虚构演示病历与两张带 C2PA 来源信息的 AI 示意影像（D-030） |

## F10 视觉设计与体验（M4）

| ID | 功能 | 状态 | v1 | 代码位置 | 说明 |
|---|---|---|---|---|---|
| F10.1 | 从 2–3 套可点击原型中选定视觉方向 | planned | yes | — | D-025（T-028） |
| F10.2 | 设计系统：Token 与共享组件 | planned | yes | `Genki/DesignSystem/`, `docs/{en,zh-CN}/DESIGN.md` | （T-029） |
| F10.3 | 全量页面重构 | planned | yes | — | 逐屏视觉对齐（T-030） |
| F10.4 | 首次启动引导 | planned | yes | — | （T-031） |
