# Genki

[English](README.md) | 简体中文

Genki 是一个由患者自主掌控的 iPhone / iPad 个人健康档案应用，用来将来自不同医院、体检机构和检查项目的就诊记录、体检报告、检查检验结果与医学影像集中保存在你的设备本地。

所有数据均通过 SwiftData 保存在设备本地。应用不会主动把病历、图片或 OCR 原文上传到任何服务器，不包含任何第三方 SDK 或埋点分析，v1 也不启用 CloudKit 或 HealthKit。

## 当前功能

- 记录就诊、体检、检查和其他健康资料
- 保存医院或体检机构、日期、科室、医生、记录编号、诊断或结论、检查或检验结果、处方或用药、医生建议、复查日期和个人备注
- 使用系统 VisionKit 文档扫描器扫描纸质资料
- 从相册导入病历照片以及胸片、眼底照相等医学影像附件
- 使用 Apple Vision 在设备本地进行中英文 OCR（`zh-Hans`、`zh-Hant`、`en-US`）
- 按医院、诊断、检查结果、药名及 OCR 原文全文搜索
- 删除记录前必须二次确认；OCR 只填充仍处于默认值的空白字段，绝不覆盖你手动填写或选择的内容
- 支持英文与简体中文双语界面（英文源语言 + 简体中文本地化）
- Debug 构建首次启动时根据当前系统语言提供三条虚构演示记录
- 已定义与存储层解耦的版本化传输类型，为即将落地的加密备份与恢复做准备

演示记录均为虚构内容；其中的胸片和眼底照相为带有 C2PA 来源信息的 AI 生成示意素材，不对应任何真实患者，也不能用于医学判断。

## 运行要求

- macOS 与 Xcode 26.5 或更高版本
- iOS / iPadOS 26.0 或更高版本的模拟器或真机设备

## 开始运行

1. 使用 Xcode 打开 `Genki.xcodeproj`。
2. 选择一个 iPhone 或 iPad 模拟器（或已连接真机）。
3. 执行 **Product > Run**。

文档扫描依赖设备摄像头，在模拟器上不可用；照片导入和手动录入均可在模拟器上正常测试。

## 文档导航

从 [docs/README.md](docs/README.md) 开始阅读（[中文文档](docs/zh-CN/README.md) · [English Docs](docs/en/README.md)）。

- 隐私政策：[PRIVACY.zh-CN.md](PRIVACY.zh-CN.md)（[English](PRIVACY.md)）
- 贡献指南：[CONTRIBUTING.zh-CN.md](CONTRIBUTING.zh-CN.md)（[English](CONTRIBUTING.md)）
- 安全策略：[SECURITY.zh-CN.md](SECURITY.zh-CN.md)（[English](SECURITY.md)）

## 隐私与医疗免责声明

Genki 正处于面向 v1 的持续开发中。OCR 识别结果可能存在错误，重要医疗信息请务必对照原始报告核对。本应用不对结果做正常/异常判断，不提供医学诊断或治疗建议。

提交 Issue、Pull Request 或示例数据时，**严禁上传真实患者姓名、病历号、报告图片或其他敏感医疗信息**。

## 许可证

本项目以 Apache License 2.0 授权，详见 [LICENSE](LICENSE)。
