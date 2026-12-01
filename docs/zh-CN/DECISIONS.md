# 架构决策记录

[English](../en/DECISIONS.md) | 简体中文

本记录为只追加（append-only）日志。如需变更某项决策，请新增一条新条目取代旧条目，并在旧条目状态中注明 `superseded by D-xxx`。`docs/en/DECISIONS.md` 与 `docs/zh-CN/DECISIONS.md` 必须在同一个 PR 中保持同步（D-028）。

**状态说明**：`accepted`（已采纳） · `proposed`（待人类批准） · `superseded`（已被取代）

模板：

```
## D-xxx 标题
- Date: YYYY-MM-DD · Status: proposed | accepted | superseded by D-yyy
- Decision: 我们怎么做
- Why: 背后的原因
- Consequences: 代价或排除了什么选项
```

---

## D-001 默认本地优先、零网络请求
- Date: 2026-08-19 · Status: accepted（由既有代码与 README 补录）
- Decision: SwiftData 数据库保存在设备本地并关闭云同步（`cloudKitDatabase: .none`）。应用不引入 CloudKit 或 HealthKit，也不申请任何健康权限。
- Why: 个人健康记录高度敏感，且应用完全由患者自主掌控。
- Consequences: 不做导出则设备丢失后无法找回数据，因此本地备份成为 v1 必做项（D-022）。

## D-002 持久化枚举以原始字符串存储
- Date: 2026-08-19 · Status: accepted（由既有代码补录）
- Decision: `HealthRecord.category` 及 `RecordAttachment.kind` / `.source` 均以 `String` 存储；类型安全访问经由 `categoryValue` / `kindValue`，遇到未知值回退到 `.other`。
- Why: 保障 SwiftData 迁移安全，并兼容早期遗留的中文分类字符串。
- Consequences: 异常值不会导致闪退，但理论上可被写入；新代码必须通过枚举的 `rawValue` 写入。

## D-003 工作流：pstack 路由、ub-mode 执行；仓库不内置技能文件
- Date: 2026-11-05 · Status: accepted
- Decision: `AGENTS.md` 直接沉淀 pstack 的 Playbook 与原则以及 ub-mode 的 Work → Right → Practice 三阶段。仓库不拷贝外部技能文件，贡献者可自行安装；发生冲突时一律以 `AGENTS.md` 为准。
- Why: 复制进仓库的技能会与上游漂移，也可能与 Genki 的定制规则冲突。
- Consequences: 所有规则变更集中在 `AGENTS.md` 一处维护。

## D-004 面向 Swift 的 ub-mode 质量门禁替代工具，分阶段启用
- Date: 2026-11-05 · Status: accepted（由 D-034 补充细化）
- Decision: CRAP 由 `lizard` + `xccov` 经 `scripts/crap.sh` 计算（非 View 函数阈值 < 10）；重复检测用 PMD CPD（50 tokens）；变异测试使用 `muter`（见 D-034 的 Spike 策略）；代码检查用 SwiftLint `--strict`。构建、测试、Lint 立即阻断合并；CRAP、重复度、变异测试在各自工具落地后阻断，此前在报告中如实注明“未运行”。
- Why: `crapper`、`dryer` 与 `mutator` 原生不支持 Swift；若首日全量硬阻断会导致无法推进开发。
- Consequences: 贡献者本地需安装 `lizard` 与 `pmd`。

## D-005 目标受众：公开上架 App Store，单应用单人档案
- Date: 2026-11-05 · Status: accepted
- Decision: Genki 按公开上架 App Store 的标准打造；v1 每个安装实例只管理一个人的健康记录。
- Why: 这决定了隐私与数据安全的高标准；家庭多成员档案会改变所有数据结构，因此延后至 v1 之后。
- Consequences: 须严格满足 App Store 审核与隐私标签要求；家庭档案留到 Post-v1（T-037）。

## D-006 v1 范围
- Date: 2026-11-05 · Status: accepted
- Decision:
  - v1 必做：新建、编辑与带确认的删除记录；文档扫描、相册与 PDF/文件导入；端侧 OCR 辅助填表；搜索；iPad 分栏布局；备份与恢复；英/中双语 UI；分享原图；M4 视觉重构与首次引导。
  - v1 之后：英文报告 OCR 字段提取、iCloud 同步、写入 Apple 健康、复查提醒、多维筛选、排版 PDF 摘要、家庭档案。
- Why: 这是让用户能放心托付真实病历的最小安全闭环——能纠错、不会误删、且能完整导出带走。
- Consequences: 范围之外的需求统一放进 `docs/TODO.md` → Post-v1。

## D-007 视所有既有数据库为真实用户数据
- Date: 2026-11-05 · Status: accepted
- Decision: 默认所有既有本地数据库里都存有真实健康记录，任何版本更新都必须完整保留。
- Why: 升级就丢数据的健康档案应用比没有应用更糟糕。
- Consequences: Schema 迁移（T-007）为 P0，每次模型变更都必须自带迁移测试。

## D-008 iPhone 与 iPad 同为一等公民
- Date: 2026-11-05 · Status: accepted
- Decision: 每次 UI 改动都必须在 iPhone 与 iPad 上验证；iPad 分栏布局纳入 v1。
- Why: 工程已同时勾选 iPad 目标；若不强制检查，iPad 只会一直跑放大的手机布局。
- Consequences: Definition of Done 要求同时核对双端截图。

## D-009 语言策略
- Date: 2026-11-05 · Status: superseded by D-028, D-029
- Decision: 文档、代码、注释与提交信息用英文；UI 源语言为简体中文、英文为第二语言；README 保持中文。
- Why: 英文利于贡献者与 Agent 协作，中文面向主要用户群。
- Consequences: 已被取代——文档现改为中英镜像双语（D-028），UI 开发源语言现改为英文并配简体中文翻译（D-029）。

## D-010 Git 协作流
- Date: 2026-11-05 · Status: accepted
- Decision: Agent 在每个验证通过的单元完成后无需询问，直接提交到特性分支；`main` 分支仅允许通过 PR 合并；推送、提 PR、合并、打 Tag 与发布均须人类明确批准。
- Why: 小步本地提交撤销成本极低，PR 则为公开仓库提供审查与 CI 屏障。
- Consequences: 覆盖了 ub-mode“直接推送主干”的习惯。

## D-011 唯一任务看板设在 `docs/TODO.md`
- Date: 2026-11-05 · Status: accepted
- Decision: `docs/TODO.md` 是唯一规划看板，不使用外部 Linear 或 GitHub Projects 管理迭代。
- Why: Agent 能在与代码相同的提交里同步更新任务状态，且可完全离线工作。
- Consequences: GitHub Issues 仅用于外部用户反馈 Bug；经采纳的问题由 Agent 转录至 `docs/TODO.md`。

## D-012 设备锁屏时数据不可读
- Date: 2026-11-05 · Status: accepted
- Decision: 启用 Entitlement `com.apple.developer.default-data-protection = NSFileProtectionComplete`。
- Why: iOS 默认仅保护至重启后首次解锁，对医疗健康档案而言强度不足。
- Consequences: 锁屏状态下任何后台任务都无法读取数据库；未来后台功能（提醒、同步等）设计时不得依赖锁屏读库。

## D-013 可选应用锁
- Date: 2026-11-05 · Status: accepted
- Decision: 提供可选的面容 ID / 密码锁（默认关闭）及应用切换器隐私遮罩，并添加 `NSFaceIDUsageDescription`。
- Why: 人们有时会把已解锁的手机递给他人查看；若默认强制开启则会拖慢不需要该功能的用户的首次体验。
- Consequences: 新增一项系统权限说明及设置页面。

## D-014 标记 OCR 填充字段
- Date: 2026-11-05 · Status: accepted
- Decision: OCR 自动填充的字段展示“来自 OCR”角标，直到用户编辑或确认后消失；不设额外弹窗审核步骤。
- Why: 表单本身就在眼前，每次多弹一层审核弹窗只会让用户习惯性盲点跳过。
- Consequences: 表单状态需逐字段记录数据来源。

## D-015 基于 GitHub Actions 的 CI
- Date: 2026-11-05 · Status: accepted
- Decision: 在 `macos-26` Runner 上对每个 PR 运行构建、测试与 SwiftLint，在 T-001 后立即搭建。
- Why: 公开仓库可免费使用 macOS Runner，且环境里的 Xcode 26.x 能提前暴露超出目标 SDK 的新 API 调用。
- Consequences: CI 的 Xcode 版本可能低于本地开发环境（27.2）。

## D-016 切换至 Swift 6 语言模式
- Date: 2026-11-05 · Status: accepted
- Decision: 在 T-001 之后以 P1 优先级尽早启用 Swift 6。
- Why: 试编仅发现 2 处并发报错（`HealthRecord.swift:182`、`:196`，2026-11-05 实测）；越晚迁移成本越高。
- Consequences: 并发数据竞争在编译期即被拦截。

## D-017 许可证：Apache-2.0
- Date: 2026-11-05 · Status: accepted
- Decision: 仓库采用 Apache License 2.0 协议。
- Why: 公开仓库若无许可证他人无法合法复用或贡献；Apache-2.0 宽松且含专利授权，且不像 GPL 与 App Store 条款冲突。
- Consequences: 所有社区贡献均按 Apache-2.0 授权进入仓库。

## D-018 移除同步/健康脚手架，保留传输类型
- Date: 2026-11-05 · Status: accepted
- Decision: 保留原 `HealthDataIntegration.swift` 第 29–316 行的版本化传输类型（移除变更集/删除类型及 `SystemHealthDataTypeIdentifier`），删除无人调用的 iCloud 与系统健康协议、适配器及环境注入。
- Why: 先减法后加法——约 270 行死代码无任何调用方，保留下来的传输类型正好复用为备份格式。
- Consequences: v1 之后做同步或写入 Apple 健康时需分别新立决策明确边界；旧代码保留在 Git 历史中。

## D-019 里程碑划分
- Date: 2026-11-05 · Status: accepted
- Decision: 按 M0 基础建设 → M1 数据安全 → M2 核心功能 → M3 平台体验 → M4 UI/UX 设计 → M5 发布依次推进，细项见 `docs/TODO.md`。
- Why: 真实数据必须先保证不丢（D-007），视觉重构则等到行为稳定后再集中展开（D-024）。
- Consequences: Agent 须优先完成当前里程碑再开启后续阶段。

## D-020 UI 测试：仅保留一条核心冒烟流
- Date: 2026-11-05 · Status: accepted
- Decision: CI 中只维护一条 XCUITest 主路径（新建 → 搜索 → 编辑 → 确认删除），其余界面检查依靠模拟器截图。
- Why: 表单到存储的闭环是最容易丢数据的路径，而庞大的 UI 测试套件既慢又脆弱。
- Consequences: 布局回归校验依赖 Definition of Done 中的双端截图步骤。

## D-021 发布边界：仅人类负责签名与上传
- Date: 2026-11-05 · Status: accepted
- Decision: 签名、Archive 及上传 TestFlight / App Store Connect 仅由人类执行；Agent 仅在批准后准备版本号、发布说明、隐私标签核查与 Git Tag。
- Why: 签名证书与 App Store Connect 权限不应暴露给 Agent，且线上发布不可逆。
- Consequences: Agent 绝不接触证书、描述文件或 App Store Connect。

## D-022 备份格式
- Date: 2026-11-05 · Status: accepted（由 D-031、D-032 补充细化）
- Decision: 每份备份包含：
  - `manifest.json`：格式版本、应用版本、创建时间、记录总数，以及 `records.json` 和每个资产的 SHA-256 哈希
  - `records.json`：`HealthRecordTransferRecord` 数组
  - `assets/<attachmentID>.<ext>`：未经修改的原始附件字节

  恢复按 `recordID` / `attachmentID` 匹配，严格幂等、不产生重复记录。
- Why: JSON 搭配原始文件使患者脱离 Genki 也能阅读自己的病历；哈希校验保证数据完整还原。
- Consequences: 后续调整格式必须递增版本号并保留对所有旧版本的读取器。

## D-023 默认加密备份
- Date: 2026-11-05 · Status: accepted（由 D-032 补充细化）
- Decision: 导出提供**加密备份**（默认）与**明文备份**两种选项。加密采用 Apple Encrypted Archive 的 `hkdf_sha256_aesctr_hmac__scrypt__none` 密码配置；明文导出为 zip 并弹出醒目警示；界面明确提示忘记密码将无法找回备份。
- Why: 备份文件会离开受保护的应用沙盒；Apple Encrypted Archive 为系统原生能力无需第三方依赖，明文选项则保留通用可移植性。
- Consequences: 该加密配置在 iOS 端的可用性将在 T-014 中实测验证；密码遗失无法找回。

## D-024 先做通功能，M4 再统一建设设计系统
- Date: 2026-11-05 · Status: accepted
- Decision: M0–M3 仅使用标准 SwiftUI 组件与系统默认样式；M4 在首次上架前集中完成易用且精致的 UI/UX 重构、首次引导与无障碍审计；自 M4 起，UI 代码只能使用 `Genki/DesignSystem/`。
- Why: 在功能频繁变动的阶段精修界面纯属返工，而在视觉重构前先上架又会迫使早期用户重新适应。
- Consequences: 在 M0–M3 阶段覆盖 pstack 的“Experience First”，此前界面保持朴素原生风格。

## D-025 M4 视觉方向选型方式
- Date: 2026-11-05 · Status: accepted
- Decision: Agent 制作 2–3 套风格迥异的可点击原型（覆盖列表、详情与添加页），由人类择一拍板；选定方案沉淀为 `docs/{en,zh-CN}/DESIGN.md` 与 `Genki/DesignSystem/`，再按 Visual parity 逐屏重构。
- Why: 面对真实可交互方案做选择远比凭空描述审美更快更准（对高回退成本决策充分探索设计空间）。
- Consequences: 设计系统目录确保每项视觉 Token 仅在一处定义。

## D-026 SwiftLint 配置
- Date: 2026-11-06 · Status: accepted
- Decision: `.swiftlint.yml` 保留 SwiftLint 默认规则，仅额外开启一项：`trailing_comma: mandatory_comma: true`。扫描 `Genki/` 与 `GenkiTests/`，门禁命令为 `swiftlint lint --strict`，禁止使用 `swiftlint:disable`。
- Why: 既有代码已遵循多行尾逗号风格（与 Airbnb Swift 规范一致），默认的长度阈值也确实帮我们揪出了 533 行超大表单等代码异味并通过重构根治。
- Consequences: `--strict` 下任何警告都会令门禁失败（例如超过 250 行的类型体必须拆分）。

## D-027 CRAP 门禁范围
- Date: 2026-11-07 · Status: accepted（落实 D-004）
- Decision: `scripts/crap.sh` 对 `lizard` 在 `Genki/` 下识别出的每个函数打分，但排除遵循 `View` 协议的类型体内声明的函数；任何函数 CRAP ≥ 10 即失败；CI 在每个 PR 强制执行。
- Why: 按 D-020 设计布局代码不写单元测试，若对 View 打分只会产出无意义的“未覆盖”噪音；其余全部代码（含 `OCRService` 等适配器）则必须保持低复杂度、高覆盖或两者兼备。
- Consequences: `lizard` 不统计计算属性（如 `categoryValue`），因此核心逻辑应放在函数中或对属性直接编写测试。

## D-028 中英镜像双语文档与高频文件英文单一真源
- Date: 2026-11-30 · Status: accepted（在文档部分取代 D-009）
- Decision: 面向用户与相对稳定的工程文档采用中英镜像双语维护：`README.md`（默认英文）+ `README.zh-CN.md`、`CONTRIBUTING.md` + `CONTRIBUTING.zh-CN.md`、`PRIVACY.md` + `PRIVACY.zh-CN.md`、`SECURITY.md` + `SECURITY.zh-CN.md`，以及镜像目录 `docs/en/` ↔ `docs/zh-CN/`（含 `README.md`、`USE_CASES.md`、`ARCHITECTURE.md`、`FEATURE_MAP.md`、`DECISIONS.md` 与未来 `DESIGN.md`）。高频变动的协作与任务文件（`AGENTS.md`、`CLAUDE.md`、`docs/TODO.md`）保持英文单语真源；`docs/GLOSSARY.md` 保持单文件多语对照表。`scripts/check_docs_sync.py` 在 CI 中校验镜像文件齐备性、稳定 ID（`D-xxx`、`UCx`、`Fx.y`）及 Mermaid 图数量一致。
- Why: 让中文与国际开发者、用户都能无障碍阅读文档，同时避免高频修改任务勾选状态或 Agent 指令时反复产生双语同步冲突。
- Consequences: 每次修改任一镜像文档时，必须在同一个 PR 中同步更新另一语言镜像。

## D-029 以英文为 UI 开发源语言并配简体中文本地化
- Date: 2026-11-30 · Status: accepted（在 UI 部分取代 D-009）
- Decision: 应用 UI 开发源语言设为英文（`en`），简体中文（`zh-Hans`）翻译统一维护在 `Genki/Localizable.xcstrings` 与 `Genki/InfoPlist.xcstrings` 中。将 T-011 从 M3 前置到 M1，避免后续页面继续累积本地化债。同步修复实测 I18N 隐患：自定义视图标题参数统一使用 `LocalizedStringResource` / `LocalizedStringKey` 禁用裸 `String`；附件默认显示名改为展示层动态本地化，不再将译文固化进 SwiftData；`OCRService.pageSeparator` 改为语言无关分隔符（`\n\n---\n\n`）；`HealthRecord.sourceLanguageCode` 存储完整 BCP-47 标签。`scripts/check_i18n.py` 在 CI 中强制校验 `en` 与 `zh-Hans` 100% 覆盖。英文医疗报告的 OCR 字段提取排入 Post-v1（T-045）。
- Why: 与 `project.pbxproj` 的 `developmentRegion = en`、开源惯例及 Xcode String Catalog 符号生成保持一致，并从根源消除未本地化隐患。
- Consequences: 此后每新增任何用户可见文案或权限说明，都必须在同一提交补齐 `zh-Hans` 翻译，否则 CI 拦截。

## D-030 DEBUG 构建按语言提供独立虚构演示数据
- Date: 2026-11-30 · Status: accepted
- Decision: `DemoDataSeeder`（仅 `#if DEBUG`）内置英文与简体中文两套独立虚构演示病历，共用既有带 C2PA 来源信息的 AI 示意影像；空库首次启动时按当前 `Locale` 自动选取对应语言（函数支持注入 `locale` 便于单测）。演示病历正文留在 `#if DEBUG` 代码内，绝不写入 `Localizable.xcstrings`。
- Why: 方便中英双语 UI 验收、英文搜索测试与 App Store 英文预览截图，同时避免演示文案污染正式包的翻译目录。
- Consequences: 演示数据按首次写入时的语言落库；英文演示记录全部使用纯虚构医院名称。

## D-031 备份恢复冲突策略与损坏资产处理
- Date: 2026-11-30 · Status: accepted（敲定 Q-1 与 Q-2；细化 D-022）
- Decision:
  - **冲突解决（Q-1）**：与本机同 `recordID` 且字段和附件哈希完全一致的记录自动跳过；仅当存在实质差异时，在恢复确认页呈现批量策略三选一——**保留本机版本（默认）**、**使用备份覆盖**或**保留较新修改（按 `updatedAt`）**。绝不删除仅本机存在的记录，且所有策略重复恢复均保持幂等。
  - **资产缺失或损坏（Q-2）**：默认严格中止（Fail-Closed）——不写入任何数据，列出受影响的记录与附件，建议取消并尝试其他备份；若仍有完好记录，提供带明确二次警示的救援入口：彻底跳过受损记录，仅恢复其余完好记录，绝不写入缺图的半残记录。
- Why: 盲目按 `updatedAt` 覆盖会令用户无法用旧备份回滚误改且可能静默丢数据；单纯全盘拒收则在唯一备份仅坏一张图时锁死其余全部完好病历。
- Consequences: 恢复校验须在写库前先划分完好、一致、新增、冲突与受损记录集合。

## D-032 备份传输字段补齐、明文标准 ZIP 与临时文件安全
- Date: 2026-11-30 · Status: accepted（细化 D-022 与 D-023）
- Decision: 在 T-014 冻结备份 `schemaVersion = 1` 之前，为 `HealthRecordTransfer` 补齐 `medicalRecordNumber`、`followUpDate` 及附件的 `sortOrder` / `source` / `displayName`。`manifest.json` 同时记录 `records.json` 与每个资产的 SHA-256 哈希。明文导出采用基于 Apple 原生 `Compression` 框架实现的轻量纯 Swift 标准 `.zip`（零第三方依赖），而非 `.aar`，保证跨平台脱离 Genki 可读；加密导出注册专属 `.genkibackup` UTType。导出、恢复及原图分享（T-023）产生的临时文件一律使用 `.completeFileProtection` 并通过 `defer` 立即删除。
- Why: 当前传输类型漏掉了若干已落库字段；`.aar` 在非 Apple 平台不易直接打开；临时明文病历绝不能残留在 `tmp/` 目录。
- Consequences: T-014 需包含基于 `Compression` 的纯 Swift ZIP 模块及全字段往返测试。

## D-033 最低部署版本降至 iOS/iPadOS 26.0
- Date: 2026-11-30 · Status: accepted
- Decision: 将 `IPHONEOS_DEPLOYMENT_TARGET` 由 `26.5` 降至 `26.0`（并同步将 `scripts/ci_simulator.py` 中的 `MINIMUM_IOS` 调整为 `(26, 0)`）。
- Why: 现有代码未依赖任何 iOS 26.5 独占 API；卡在 `.5` 小版本会无故将仍停留在 iOS 26.0–26.4 的 App Store 用户拒之门外（D-005）。
- Consequences: CI 继续在 `macos-26` 上选择可用的最低 26.0+ 模拟器运行（当前为 26.5+）。

## D-034 自动化红线门禁、提交规范与变异测试 Spike
- Date: 2026-11-30 · Status: accepted（细化 D-004）
- Decision:
  - 在 CI 接入 `scripts/check_guardrails.py`，静态守卫红线 #1、#2、#5：禁止 `Genki/` 下出现 `print`/`debugPrint`/`dump`、`import CloudKit`/`HealthKit`、`URLSession`/`URLRequest` 以及未标 `privacy: .private` 的 `Logger` 插值。
  - 统一采用 Conventional Commits 提交格式（`type(scope): summary (T-xxx)`），非琐碎提交正文说明 Why / What / Proof。
  - 将 T-006（`muter`）限定为针对 Xcode 26+、Swift Testing 与文件系统同步组的限时兼容性 Spike；若不兼容或在模拟器上耗时不可接受，则通过新决策改为抽取本地 `GenkiCore` Swift Package 或采用轻量定向变异脚本。
- Why: 将隐私与零网络红线自动化能杜绝无意回退；`muter` 对 Swift Testing 与 Xcode 26 同步组的兼容性尚未验证。
- Consequences: CI 在编译前增加毫秒级静态拦截；T-006 不会因工具链兼容问题拖住 M1–M2 进度。

## D-035 禁止 Agent 自我验收，PR 须经干净上下文独立审查
- Date: 2026-11-30 · Status: accepted
- Decision: 编写非琐碎改动的 Agent 禁止自我验收通过。在提请人类批准 push 或发起 PR 之前（D-010），必须派发一个不继承编写上下文的全新只读审查 Agent，仅提供 `AGENTS.md`（7 条红线、6 点审查清单、DoD）、`docs/TODO.md` 中对应任务的 `Done when` 条件以及 `git diff main...HEAD`（附测试与截图证据）。审查结论按 `Blocker / Major / Minor / Pass` 分级并附 `file:line` 证据；修复-复审最多 2 轮，仍有分歧直接升级给人类拍板。仅修改单行错别字等纯琐碎改动可标注 `skip: trivial`。同时扩展 `scripts/check_guardrails.py` 拦截误提交的签名/密钥/数据库文件，并提供 `scripts/verify.sh` 作为统一本地自检入口。
- Why: 作者 Agent 带有编写意图与确认偏误，容易忽略前提错误、弱测试或隐蔽的隐私与双语疏漏；独立审查作为第一道防线补充（且绝不替代）人类最终审批（D-010）。
- Consequences: 所有非琐碎 Agent 特性分支在提请开 PR 前均须经过干净上下文独立审计，PR 模板同步记录审查结论与整改项。

## D-036 M1 数据安全实施细节（Schema、既有库加密升级、备份容器与 UI 入口）
- Date: 2026-11-30 · Status: accepted（落实 D-007、D-012、D-022、D-023、D-031、D-032）
- Decision:
  - **Schema V1 兼容性（T-007）**：`GenkiSchemaV1` 与现有 SQLite 表列逐字段完全一致，不事后追加 `@Attribute(.unique)`；原有模型名通过 `typealias` 指向 `GenkiSchemaV1`。
  - **既有存储文件保护升级（T-021）**：除签入 `Genki.entitlements`（`NSFileProtectionComplete`）外，应用启动时幂等将既有数据库文件（`default.store`、`-wal`、`-shm` 及外部附件目录）升级为 `.complete`。
  - **备份容器封装（T-014）**：明文导出使用原生 `Compression` 框架生成标准 `.zip`（`manifest.json`/`records.json` 用 `DEFLATE`，二进制 `assets/*` 用 `STORE`；解压同时兼容 `STORE`/`DEFLATE`，校验 CRC-32、拦截 Zip Slip 路径穿越并限制 JSON 元数据上限）。加密导出（`.genkibackup`）使用 Apple Encrypted Archive（`hkdf_sha256_aesctr_hmac__scrypt__none`，已在 iOS SDK 实测存在；在用户密码前拼接 20 字节固定域前缀 `genki-health-backup:`，使 ≥8 位用户密码满足 AEA 实测 20 字节内部下限，同时仍可通过 macOS `aa decrypt` 离线解密）包裹同一份 `.zip`。恢复按文件魔数（`AEA1` / `PK\x03\x04`）识别格式。
  - **传输模型 v1 完备性（T-014）**：冻结 `schemaVersion = 1` 前，为 `HealthRecordTransferRecord` 补齐 `followUpDate: Date?`、`isDemo: Bool`、`attachments: [HealthMediaAttachmentMetadata]`（含 `sortOrder`/`source`/`displayName`），补充 `HealthRecordFieldIdentifier.medicalRecordNumber` 与无损 1:1 `AttachmentKind` 映射；时间戳统一 ISO-8601 毫秒精度。
  - **密码策略与 UI 入口（T-014）**：加密导出要求密码至少 8 位、两次一致并明示忘记密码不可找回。在 M3 建设设置页之前，备份与恢复放在首页右上角 `...` 菜单中（空库时禁用导出，恢复始终可用），同时注册 `.genkibackup` UTType 支持从系统“文件”App 直接点开恢复。
- Why: 用 AEA 包裹同一份标准 ZIP 避免维护两套目录打包器，且 macOS 原生 `aa` 命令可离线解密出通用 ZIP；启动升级既有文件确保老安装也受锁屏保护；暂不提前造设置页可让 M1 保持聚焦。
- Consequences: M3（T-024）新增设置页时，将把备份与恢复整合进设置页并与可选应用锁并列。

