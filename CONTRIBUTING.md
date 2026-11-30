# Contributing to Genki

English | [简体中文](CONTRIBUTING.zh-CN.md)

Thank you for your interest in contributing to Genki! Before writing code or opening a pull request, please read [AGENTS.md](AGENTS.md) and the project documentation starting at [docs/en/README.md](docs/en/README.md).

## Non-negotiables

Please respect these hard boundaries in every contribution:

1. **No real patient data anywhere.** Never include real patient names, medical record numbers, hospital scans, or personal health data in issues, tests, fixtures, screenshots, logs, or commit messages.
2. **Local-first and zero third-party dependencies.** Do not add network calls, telemetry, crash reporters, CloudKit, HealthKit, or third-party packages without an accepted entry in [docs/en/DECISIONS.md](docs/en/DECISIONS.md).
3. **Never log health content.** Do not use `print`/`debugPrint`/`dump` in `Genki/`. Mark any `os.Logger` values with `privacy: .private`.
4. **No medical interpretation.** Keep UI copy neutral and factual—never label results normal/abnormal or offer medical advice.
5. **Protect existing user data.** SwiftData model changes require a migration plan and a test opening the previous schema version.

## Local environment

- macOS with Xcode 26.5+
- `swiftlint` (`brew install swiftlint`)
- Python 3 + `lizard` from PyPI (`pip install lizard`) for the CRAP complexity/coverage gate

## Workflow

1. Check [docs/TODO.md](docs/TODO.md) for current-milestone tasks and claim your item (`[~] @your-handle`).
2. Create a feature branch from `main` (never commit directly to `main`).
3. Follow TDD with Swift Testing (`GenkiTests/`) for new rules and bug fixes.
4. Keep UI copy in English (`en`) as source and add matching Simplified Chinese (`zh-Hans`) translations in `Genki/Localizable.xcstrings` and `Genki/InfoPlist.xcstrings`, aligned with [docs/GLOSSARY.md](docs/GLOSSARY.md).
5. If you edit any mirrored documentation under `docs/en/` or root bilingual docs, update its `zh-CN` counterpart in the same PR.
6. Use Conventional Commits: `type(scope): summary (T-xxx)` (for example, `feat(backup): add encrypted archive export (T-014)`), describing why, what changed, and how it was verified.

## Required local checks

Run `scripts/verify.sh` (or `scripts/verify.sh --fast` for static checks + lint only) before opening a PR. Agent-authored non-trivial PRs must also pass a clean-context independent review (D-035).

```bash
scripts/verify.sh --fast
scripts/verify.sh
```

Under the hood, `scripts/verify.sh` runs:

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

For UI changes, attach before/after screenshots from both **iPhone** and **iPad** simulators (in both English and Simplified Chinese if copy changed) using fictional demo data only.

## License

By contributing, you agree that your contributions will be licensed under the Apache License 2.0 ([LICENSE](LICENSE)).
