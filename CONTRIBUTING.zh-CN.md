# 参与贡献 Genki

[English](CONTRIBUTING.md) | 简体中文

感谢你关注并参与 Genki！在编写代码或发起 Pull Request 之前，请先阅读 [AGENTS.md](AGENTS.md) 以及 [docs/zh-CN/README.md](docs/zh-CN/README.md) 中的项目文档。

## 不可妥协红线

每次贡献都必须严格遵守以下底线：

1. **绝不提交真实患者数据。** 禁止在 Issue、测试、样例、截图、日志或提交说明中出现任何真实患者姓名、病历号、医院报告原图或敏感医疗信息。
2. **本地优先且零第三方依赖。** 未在 [docs/zh-CN/DECISIONS.md](docs/zh-CN/DECISIONS.md) 形成正式决策前，不得引入网络请求、统计埋点、崩溃收集、CloudKit、HealthKit 或第三方 Swift Package。
3. **禁止向日志打印健康内容。** `Genki/` 下禁止使用 `print`/`debugPrint`/`dump`；若使用 `os.Logger`，动态插值必须标注 `privacy: .private`。
4. **不做医学解读。** UI 文案保持中性客观，绝不判断指标正常/异常，不提供诊断或治疗建议。
5. **保护既有用户数据。** 任何 SwiftData 模型变更都必须附带迁移方案及打开旧版数据库的迁移测试。

## 本地开发环境

- macOS 与 Xcode 26.5 或更高版本
- `swiftlint`（`brew install swiftlint`）
- Python 3 与 PyPI 版 `lizard`（`pip install lizard`，注意不是 Homebrew 的同名压缩工具），用于 CRAP 门禁

## 开发流程

1. 查看 [docs/TODO.md](docs/TODO.md) 认领当前里程碑的任务（标记为 `[~] @你的ID`）。
2. 从 `main` 切出特性分支（禁止直接向 `main` 提交）。
3. 新规则与 Bug 修复遵循 TDD，使用 Swift Testing 编写单元测试（`GenkiTests/`）。
4. UI 源文案使用英文（`en`），同步在 `Genki/Localizable.xcstrings` 和 `Genki/InfoPlist.xcstrings` 中补齐简体中文（`zh-Hans`）翻译，术语与 [docs/GLOSSARY.md](docs/GLOSSARY.md) 保持一致。
5. 修改 `docs/en/`、`docs/zh-CN/` 或根目录双语文档时，必须在同一个 PR 中同步更新另一语言镜像。
6. 提交信息遵循 Conventional Commits：`type(scope): summary (T-xxx)`（例如 `feat(backup): add encrypted archive export (T-014)`），正文写明原因（Why）、改动（What）与验证方式（Proof）。

## 提交 PR 前必跑门禁

提交 PR 前请运行 `scripts/verify.sh`（仅跑秒级静态检查与 Lint 可用 `scripts/verify.sh --fast`）。由 Agent 编写的非琐碎 PR 还必须先通过干净上下文独立审查（D-035）。

```bash
scripts/verify.sh --fast
scripts/verify.sh
```

`scripts/verify.sh` 依次执行以下门禁：

```bash
python3 scripts/check_guardrails.py
python3 scripts/check_docs_sync.py
python3 scripts/check_i18n.py
swiftlint lint --strict
xcodebuild -project Genki.xcodeproj -scheme Genki \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES test | xcbeautify
scripts/crap.sh
```

涉及 UI 改动时，请在 PR 中附上 **iPhone 与 iPad** 模拟器的前后对比截图（涉及文案变更时覆盖中英文界面），且截图仅允许使用虚构演示数据。

## 许可证

提交贡献即表示你同意以 Apache License 2.0 协议（[LICENSE](LICENSE)）授权你的代码与文档。
