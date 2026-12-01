# 架构设计

[English](../en/ARCHITECTURE.md) | 简体中文

本文面向人类读者说明 Genki 的代码组织方式，包含六张 Mermaid 图：分层结构、领域模型、采集时序、字段来源状态机、Schema 迁移与备份恢复流程（GitHub 原生渲染）。代码设计变动时，必须在同一个 PR 中同步更新 `docs/en/ARCHITECTURE.md` 与 `docs/zh-CN/ARCHITECTURE.md`——过时的架构图比没有图更有害。

## 1. 三层架构：Boundary / Control / Entity

每个类型只承担以下三种职责之一（Jacobson 分析模型）：

- **Boundary（边界层）**：负责与外部交互——面向患者的 SwiftUI 视图，以及对接 iOS 相机、Vision 与文件系统的薄适配器。
- **Control（控制层）**：承载用例的业务规则与决策，纯 Swift 无 UI 依赖，全部通过单元测试验证。
- **Entity（实体层）**：负责持久化与版本化传输的数据模型。

```mermaid
flowchart LR
  subgraph Boundary
    CV[ContentView]
    NV["NewHealthRecordView<br/>+ RecordFormSections"]
    DV[HealthRecordDetailView]
    SV[DocumentScannerView]
    OS[OCRService]
  end
  subgraph Control
    TL[RecordTimeline]
    RD["RecordDraft<br/>(DraftField, FieldOrigin)"]
    FX[HealthFieldExtractor]
    FF[RecordFormField]
    DS[DemoDataSeeder]
  end
  subgraph Entity
    HR[HealthRecord]
    RA[RecordAttachment]
    TR[HealthRecordTransfer types]
  end
  CV --> TL
  NV --> SV
  NV --> OS
  NV --> RD
  NV --> FF
  RD --> FX
  RD --> HR
  DS --> HR
  DV --> HR
  HR --> RA
```

目前所有控制逻辑均已拆分为独立的纯 Swift 类型并在 `GenkiTests/` 下具备单元测试；视图只负责布局与转发交互。`HealthRecordTransfer` 承载与存储解耦的版本化结构，将作为 M1 备份格式的基础（T-014、D-032）。

**新代码放置约定**

| 你要新增的内容… | 应该放在… |
|---|---|
| 规则、计算或状态决策 | `Genki/` 下的纯 `struct` 或 `enum`，并配 Swift Testing 单元测试 |
| 患者可见界面 | 调用上述规则的 `View`，不在 `body` 里塞业务逻辑 |
| 接入新的 iOS 能力（文件、面容 ID 等） | 类似 `OCRService` 的薄适配器类型 |
| 新的持久化字段 | `HealthRecord`，同时配 Schema 迁移方案与迁移测试（红线 #3） |

## 2. 领域模型

以下展示核心业务概念及关系。由于 v1 为单人每安装（D-005），当前不设 `Patient` 实体；医院或体检机构目前以纯文本保存。

```mermaid
classDiagram
  direction LR
  class HealthRecord {
    recordID: UUID
    occurredAt: Date
    category: HealthRecordCategory
    hospitalName: String
    diagnosisOrConclusion: String
    examinationResults: String
    medications: String
    followUpDate: Date optional
    rawOCRText: String
    isDemo: Bool
  }
  class RecordAttachment {
    attachmentID: UUID
    sortOrder: Int
    kind: AttachmentKind
    source: AttachmentSource
    imageData: Data
  }
  class HealthRecordCategory {
    <<enumeration>>
    visit
    checkup
    test
    other
  }
  class AttachmentKind {
    <<enumeration>>
    document
    medicalImage
    photo
    other
  }
  class AttachmentSource {
    <<enumeration>>
    scanner
    photoLibrary
    fileImport
    demo
  }
  class ExtractedHealthFields {
    <<value>>
    从 OCR 文本解析出的建议字段
  }
  HealthRecord "1" *-- "0..*" RecordAttachment : attachments
  HealthRecord --> HealthRecordCategory
  RecordAttachment --> AttachmentKind
  RecordAttachment --> AttachmentSource
  ExtractedHealthFields ..> HealthRecord : 仅填充空白默认字段
```

读图说明：

- **`*--` 表示组合关系**：删除一条记录会级联删除其全部附件（`@Relationship(deleteRule: .cascade)`）。
- **枚举以原始字符串持久化**（D-002）。
- **图中仅列核心字段**：完整定义见 `Genki/GenkiSchema.swift`，术语对照见 [../GLOSSARY.md](../GLOSSARY.md)。

## 3. 采集流程（UC1）

患者扫描纸质报告时的完整调用链路如下：

```mermaid
sequenceDiagram
  actor P as 患者
  participant F as NewHealthRecordView
  participant S as DocumentScannerView
  participant O as OCRService
  participant D as RecordDraft
  participant X as HealthFieldExtractor
  participant DB as ModelContext
  P->>F: 点击添加，选择扫描
  F->>S: 弹出文档扫描器
  S-->>F: 返回页面图片、取消或报错
  F->>D: addScannedPage(data)
  F->>O: recognize(imageData)
  Note over O: Vision 在设备本地后台线程运行
  O-->>F: 返回 OCR 原文
  F->>D: applyRecognizedText(text)
  D->>X: extract(from: text)
  X-->>D: ExtractedHealthFields
  D->>D: suggest() 仅写入仍处默认值的字段
  P->>F: 核对、修改并点击保存
  F->>D: save(in: context)
  D->>DB: 插入记录与附件，显式 save()
  Note over D,DB: 若失败则回滚本次插入并保持表单打开
```

在点击“保存”之前，任何数据都不会写入数据库；取消只会丢弃内存中的草稿。

## 4. 字段来源状态机（对应 T-038 与 T-022）

OCR 绝不允许覆盖患者手动输入或选定的值（红线 #6）。为此每个表单字段都会记录自身值的来源；当字段处于 `SuggestedByOCR` 状态时，界面展示“来自 OCR”角标。

```mermaid
stateDiagram-v2
  [*] --> DefaultValue: 打开表单（空白、今天或就诊）
  DefaultValue --> SuggestedByOCR: OCR 提取到候选值
  DefaultValue --> UserOwned: 患者手动输入或选择
  SuggestedByOCR --> UserOwned: 患者编辑或确认
  SuggestedByOCR --> DefaultValue: 患者清空内容
  UserOwned --> DefaultValue: 患者清空内容
  UserOwned --> UserOwned: OCR 再次给出候选值（忽略）
```

核心不变量：**OCR 只能写入处于 `DefaultValue` 状态的字段。** 该规则封装在 `Genki/RecordDraft.swift` 的 `DraftField<Value>` 中，值与 `FieldOrigin` 只能通过以下两个方法变更，确保来源状态永不失真：

```swift
mutating func setByUser(_ newValue: Value)  // → userOwned（若清空则回到 defaultValue）
mutating func suggest(_ suggestion: Value?)  // 仅当 origin == .defaultValue 时写入
```

表单绑定全部经由 `setByUser`，OCR 全部经由 `suggest`。`RecordDraftTests` 覆盖每条状态转移；人工变异测试（移除 origin 检查）会让其中 4 个测试直接失败。

## 5. Schema 版本管理与迁移（T-007）

既有数据库保存着真实患者记录（红线 #3、D-007）。`GenkiStore` 始终通过 `GenkiSchemaMigrationPlan` 从 `GenkiSchemaV1`（`1.0.0`）打开 SwiftData 存储，其持久化列定义与早期未版本化存储逐字段一致（D-036）。未来调整模型时，只追加 `GenkiSchemaV2` 与对应 `MigrationStage`，永不改动 `GenkiSchemaV1`。

```mermaid
flowchart LR
  Launch[应用启动] --> Protect["将数据库文件升级为<br/>.complete 保护级别 (T-021)"]
  Protect --> Open["GenkiStore.makeContainer<br/>(GenkiSchemaV1 + MigrationPlan)"]
  Open -->|成功| App[ContentView]
  Open -->|失败| Recover["StoreUnavailableView<br/>(不触碰磁盘数据)"]
  V1["GenkiSchemaV1 (1.0.0)<br/>HealthRecord, RecordAttachment"] -.->|未来 MigrationStage| V2["GenkiSchemaV2 (未来版本)"]
```

## 6. 备份格式与恢复流程（T-014）

导出阶段先在 `MainActor` 生成与 SwiftData 解耦的 `Sendable` 快照，再在后台线程完成标准 `.zip` 打包、SHA-256 哈希与可选 Apple Encrypted Archive 加密；所有临时文件均开启 `.complete` 保护并通过 `defer` 立即删除（D-022、D-023、D-032、D-036）。恢复阶段在写库前校验全部哈希：发现损坏资产默认严格中止并给出显式救援选项（D-031 Q-2），仅当存在实质内容差异时才展示批量冲突策略选择器（D-031 Q-1）。

```mermaid
flowchart TD
  subgraph 导出流程
    DB1[SwiftData 健康记录] -->|MainActor 快照| SNAP["Sendable 传输包"]
    SNAP -->|后台线程| ZIP["标准 .zip<br/>JSON 用 DEFLATE + assets/* 用 STORE<br/>manifest.json 含全部 SHA-256"]
    ZIP -->|明文模式 + 安全警示| PLAIN[".zip 文件"]
    ZIP -->|加密模式 默认 >=8位密码| AEA["Apple Encrypted Archive<br/>hkdf_sha256_aesctr_hmac__scrypt__none<br/>.genkibackup"]
  end
  subgraph 恢复流程
    IN[备份文件] --> MAGIC["按魔数识别格式<br/>AEA1 或 PK\\x03\\x04"]
    MAGIC -->|AEA1| DEC["密码解密<br/>(受保护临时文件 + defer 清理)"]
    MAGIC -->|ZIP| UNZIP["解压 .zip<br/>(CRC-32 / Zip Slip / 体积上限)"]
    DEC --> UNZIP
    UNZIP --> VERIFY["校验格式版本、<br/>records.json 与全部资产 SHA-256"]
    VERIFY -->|存在损坏资产| Q2["默认严格中止<br/>列出受损项；可选仅救援完好记录"]
    VERIFY -->|全部完好| DIFF["按 recordID 比对<br/>新增 / 一致跳过 / 冲突"]
    Q2 -->|用户确认救援| DIFF
    DIFF -->|冲突 > 0| Q1["批量策略三选一 (D-031)<br/>保留本机 / 备份覆盖 / 保留较新"]
    DIFF -->|冲突 == 0| APPLY["幂等写入 SwiftData"]
    Q1 --> APPLY
  end
```

## 何时新增架构图

仅当某项设计风险较高或难以回退时，在动手写代码前先补图：

- 应用锁状态机（T-024）

其余细节交由代码、测试与 [../../AGENTS.md](../../AGENTS.md) 承载。
