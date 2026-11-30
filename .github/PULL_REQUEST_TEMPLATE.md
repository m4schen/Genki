## Summary / 变更摘要

<!-- State what changed and why. Reference task IDs (T-xxx) and decision IDs (D-xxx). -->
<!-- 说明做了什么及为什么。关联任务编号（T-xxx）和决策编号（D-xxx）。 -->

- Task / 任务: `T-xxx`
- Why / 原因:
- What / 改动:

## Verification / 验证记录

<!-- Mark measured / inferred, and note any gate not run with reason. -->
<!-- 标明实测结果；若有未运行的门禁，请写明原因。 -->

- [ ] `python3 scripts/check_guardrails.py`
- [ ] `python3 scripts/check_docs_sync.py`
- [ ] `python3 scripts/check_i18n.py`
- [ ] `swiftlint lint --strict`
- [ ] `xcodebuild … SWIFT_TREAT_WARNINGS_AS_ERRORS=YES test`
- [ ] `scripts/crap.sh` (CRAP < 10)

## Checklist / 合并前核对

- [ ] **No real patient data** in code, tests, fixtures, logs, commits, or screenshots. / 确认不含任何真实患者数据。
- [ ] New behavior or bug fix has a unit test that failed before the change. / 新行为或修复均有先红后绿的单元测试。
- [ ] UI changes verified with screenshots on **iPhone** and **iPad** (and in both `en` and `zh-Hans` when text changed). / 涉及 UI 已核对 iPhone 与 iPad 截图（文案变更覆盖中英双语）。
- [ ] `docs/TODO.md` updated; mirrored `docs/en/` and `docs/zh-CN/` docs updated together when behavior, features, architecture, or decisions changed. / `TODO.md` 与中英双语镜像文档已同步更新。
