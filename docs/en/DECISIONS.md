# Decisions

English | [简体中文](../zh-CN/DECISIONS.md)

This log is append-only. To change a decision, add a new entry that supersedes the old one, and mark the old one `superseded by D-xxx`. Keep `docs/en/DECISIONS.md` and `docs/zh-CN/DECISIONS.md` synchronized in the same PR (D-028).

**Status:** `accepted` · `proposed` (waiting for a human yes) · `superseded`

Template:

```
## D-xxx Title
- Date: YYYY-MM-DD · Status: proposed | accepted | superseded by D-yyy
- Decision: what we do
- Why: the reason
- Consequences: what it costs or rules out
```

---

## D-001 Local-first, with no network by default
- Date: 2026-08-19 · Status: accepted (recorded from existing code and README)
- Decision: The SwiftData store stays on the device with `cloudKitDatabase: .none`. The app imports neither CloudKit nor HealthKit and requests no health permission.
- Why: Health records are sensitive, and the app is patient-owned.
- Consequences: Without an export there is no recovery if the device is lost, so backup becomes a v1 requirement (D-022).

## D-002 Persisted enums are stored as raw strings
- Date: 2026-08-19 · Status: accepted (recorded from existing code)
- Decision: `HealthRecord.category` and `RecordAttachment.kind` / `.source` are `String`s. Typed access goes through `categoryValue` / `kindValue`, which fall back to `.other`.
- Why: SwiftData migration safety, and legacy Chinese category values.
- Consequences: Invalid values can't crash the app, but they can be written. New code must write through the enums' `rawValue`.

## D-003 Workflow: pstack routes, ub-mode executes; skills not included
- Date: 2026-11-05 · Status: accepted
- Decision: `AGENTS.md` encodes pstack's playbooks and principles, plus ub-mode's Work → Right → Practice phases. The repo does not include either skill; contributors can install them for themselves. `AGENTS.md` wins over any skill.
- Why: Copied skills drift from upstream and could contradict the Genki overrides.
- Consequences: Rule changes happen only in `AGENTS.md`.

## D-004 Swift stand-ins for ub-mode's quality tools, phased in
- Date: 2026-11-05 · Status: accepted (refined by D-034)
- Decision: CRAP comes from `lizard` + `xccov` via `scripts/crap.sh` (threshold < 10, non-View code). Duplication comes from PMD CPD (50 tokens). Mutation testing uses `muter` (see D-034 spike policy). Lint uses SwiftLint `--strict`. Build, tests and lint block merging as soon as each exists. CRAP, duplication and mutation block once their tool lands; until then, a report says "not run".
- Why: `crapper`, `dryer` and `mutator` support Clojure, Java, Go, TypeScript, Rust and Python, but not Swift. Making every gate blocking on day one would stop all work.
- Consequences: Contributors need `lizard` and `pmd` installed.

## D-005 Audience: a public App Store app, one person per install
- Date: 2026-11-05 · Status: accepted
- Decision: Genki is built for public App Store release. v1 stores one person's records per install.
- Why: It sets the bar for privacy and data safety. Family profiles would change every record's shape, so they're deferred.
- Consequences: App Store review and privacy-label rules apply. Family profiles come after v1 (T-037).

## D-006 v1 scope
- Date: 2026-11-05 · Status: accepted
- Decision:
  - In v1: create, edit and delete records with confirmation; scan, photo and PDF/file import; on-device OCR with suggestions; search; the iPad split layout; backup and restore; bilingual English & Simplified Chinese UI; sharing original images; the M4 redesign and onboarding.
  - After v1: English report OCR field extraction, iCloud sync, Apple Health writes, reminders, filters, a formatted PDF summary, and family profiles.
- Why: It's the smallest app that's safe to trust with records. Users can fix mistakes, can't lose data by accident, and can get everything back out.
- Consequences: Work outside the v1 list waits in `docs/TODO.md` → Post-v1.

## D-007 Existing stores hold real data
- Date: 2026-11-05 · Status: accepted
- Decision: Treat every existing store as holding real records that must survive every update.
- Why: A health archive that loses data on an update is worse than having no app.
- Consequences: Schema migration (T-007) is P0, and every schema change needs a migration test.

## D-008 iPhone and iPad are both first-class
- Date: 2026-11-05 · Status: accepted
- Decision: Every UI change is checked on iPhone and on iPad. The iPad split layout is in v1.
- Why: The target already includes iPad. Without a check, iPad keeps running the phone layout.
- Consequences: The definition of done needs screenshots on both devices.

## D-009 Languages
- Date: 2026-11-05 · Status: superseded by D-028, D-029
- Decision: Docs, code, comments and commits are in English. The UI's source language is Simplified Chinese, and English is the second UI language. README stays in Chinese for users.
- Why: English suits contributors and agents. Chinese is the primary audience.
- Consequences: Superseded: documentation is now mirrored in English and Simplified Chinese (D-028), and the UI development source language is now English with Simplified Chinese translations (D-029).

## D-010 Git flow
- Date: 2026-11-05 · Status: accepted
- Decision: Agents commit to feature branches after each verified unit, without asking. `main` changes only through PRs. Pushing, PRs, merging, tags and releases need explicit human approval.
- Why: Small commits are cheap to undo. PRs give review and CI a place to run on a public repo.
- Consequences: This overrides ub-mode's "push to the main line".

## D-011 The backlog lives in `docs/TODO.md`
- Date: 2026-11-05 · Status: accepted
- Decision: `docs/TODO.md` is the single backlog. There are no GitHub Issues or Linear boards for planning.
- Why: Agents update the task in the same commit as the code, and it works offline.
- Consequences: GitHub Issues are only for outside bug reports. Agents move any accepted ones into `docs/TODO.md`.

## D-012 Data is unreadable while the device is locked
- Date: 2026-11-05 · Status: accepted
- Decision: Add the entitlement `com.apple.developer.default-data-protection = NSFileProtectionComplete`.
- Why: iOS's default only protects files until the first unlock after a restart, which is too weak for medical records.
- Consequences: Nothing can read the store in the background. Future background work (reminders, sync) must not depend on reading the store while the device is locked.

## D-013 Opt-in app lock
- Date: 2026-11-05 · Status: accepted
- Decision: An optional Face ID or passcode lock, off by default, plus a privacy cover in the app switcher. Add `NSFaceIDUsageDescription`.
- Why: People hand their unlocked phones to others. Turning the lock on by default would make onboarding worse for people who don't want it.
- Consequences: Adds one permission string and a settings screen.

## D-014 Fields filled by OCR are marked
- Date: 2026-11-05 · Status: accepted
- Decision: A field filled by OCR shows a "From OCR" marker until the user edits or confirms it. There is no pop-up review step.
- Why: The form is already on screen. A pop-up adds a step every time, and people learn to tap through it.
- Consequences: The form has to track which fields OCR filled.

## D-015 CI on GitHub Actions
- Date: 2026-11-05 · Status: accepted
- Decision: Run build, tests and SwiftLint on every PR, on `macos-26` runners. Set it up right after T-001.
- Why: macOS runners are free for public repos. The runners have Xcode 26.x, so CI also catches newer-SDK API usage.
- Consequences: CI may run a different Xcode version than local builds (27.2).

## D-016 Swift 6 language mode
- Date: 2026-11-05 · Status: accepted
- Decision: Switch to Swift 6 as a P1 task right after T-001.
- Why: A trial build had only 2 errors (`HealthRecord.swift:182`, `:196`, measured on 2026-11-05). Every feature added first makes the switch bigger.
- Consequences: Concurrency bugs become compile errors.

## D-017 License: Apache-2.0
- Date: 2026-11-05 · Status: accepted
- Decision: Add an Apache-2.0 LICENSE.
- Why: The repo is public. Without a license, nobody can legally reuse or contribute to it. Apache-2.0 is permissive and adds a patent grant. GPL conflicts with App Store terms.
- Consequences: Contributions arrive under Apache-2.0.

## D-018 Delete the sync/Health scaffold, keep the transfer types
- Date: 2026-11-05 · Status: accepted
- Decision: Keep `HealthDataIntegration.swift` lines 29–316 (the transfer types, minus the change-set/deletion types and `SystemHealthDataTypeIdentifier`). Delete the iCloud and system-health protocols, the adapters, the environment key and its injection.
- Why: Subtract Before You Add. About 270 lines have no callers. The transfer types become the backup format.
- Consequences: Sync and Health writes (post-v1) each need a new decision that defines their boundary. The old code stays in git history.

## D-019 Milestones
- Date: 2026-11-05 · Status: accepted
- Decision: M0 Foundation → M1 Data safety → M2 Core features → M3 Platform → M4 UI/UX design → M5 Release. Items for each milestone are in `docs/TODO.md`.
- Why: Data safety comes before features because real data must survive (D-007). Design waits until behavior is stable (D-024).
- Consequences: Agents work the current milestone first.

## D-020 UI tests: one smoke flow
- Date: 2026-11-05 · Status: accepted
- Decision: One XCUITest flow (create → search → edit → delete with confirmation) runs in CI. Other UI checks are simulator screenshots.
- Why: The form-to-store path is where users lose data. A wide UI suite would be slow and break easily.
- Consequences: Layout regressions rely on the screenshot step in the definition of done.

## D-021 Releases: only the human signs and uploads
- Date: 2026-11-05 · Status: accepted
- Decision: Only the human signs, archives, and uploads to TestFlight and the App Store. Agents prepare the version bump, release notes, the privacy-label check and the tag, all after approval.
- Why: Signing material and App Store Connect access shouldn't reach an agent, and a release can't be undone.
- Consequences: Agents never touch certificates, profiles or App Store Connect.

## D-022 Backup format
- Date: 2026-11-05 · Status: accepted (refined by D-031, D-032)
- Decision: A backup contains:
  - `manifest.json`: format version, app version, creation date, record count, and a SHA-256 hash for `records.json` and every asset
  - `records.json`: an array of `HealthRecordTransferRecord`
  - `assets/<attachmentID>.<ext>`: the original bytes, untouched

  Restore matches on `recordID` / `attachmentID`, so it is idempotent and adds no duplicates.
- Why: JSON plus the original files can be read without Genki. The hashes prove a restore came back complete.
- Consequences: Changing the format means bumping its version and keeping a reader for every older version.

## D-023 Backups are encrypted by default
- Date: 2026-11-05 · Status: accepted (refined by D-032)
- Decision: Export offers **Encrypted** (the default) or **Plain**. Encrypted uses Apple Encrypted Archive with the `hkdf_sha256_aesctr_hmac__scrypt__none` password profile. Plain is a zip, shown with a warning. The UI says that a lost password means a lost backup.
- Why: A backup leaves the protected app container. Apple Encrypted Archive is built in, so no dependency is added. The plain option keeps the data portable.
- Consequences: iOS availability of the profile is verified in T-014. A forgotten password can't be recovered.

## D-024 Functional first; design system from M4
- Date: 2026-11-05 · Status: accepted
- Decision: M0–M3 use standard SwiftUI components and system styling. M4 is an easy-to-use, polished UI/UX pass, including onboarding and the accessibility audit, before the first App Store release. From then on, UI code uses only `Genki/DesignSystem/`.
- Why: Polishing screens that are still changing wastes effort. Releasing before the redesign would make early users relearn the app.
- Consequences: This overrides pstack's "Experience First" for M0–M3. The app looks plain until M4.

## D-025 How the M4 design is chosen
- Date: 2026-11-05 · Status: accepted
- Decision: An agent builds 2–3 distinct clickable mockups of the list, record and add-record screens, and the human picks one. The choice becomes `docs/{en,zh-CN}/DESIGN.md` plus `Genki/DesignSystem/`. Each screen is then rebuilt with the Visual parity playbook.
- Why: Choosing between real options is faster than describing a look from scratch (Exhaust the Design Space for a decision that's hard to undo).
- Consequences: The design-system folder means each style choice lives in one place.

## D-026 SwiftLint configuration
- Date: 2026-11-06 · Status: accepted
- Decision: `.swiftlint.yml` keeps SwiftLint's defaults and changes one rule: `trailing_comma: mandatory_comma: true`. It lints `Genki/` and `GenkiTests/`, and the gate is `swiftlint lint --strict`. No `swiftlint:disable` comments.
- Why: The codebase already ends multi-line lists with a comma, as Airbnb's Swift style guide (`#trailing-commas`) requires. The defaults' length limits pointed at real smells, a 533-line form and an oversized struct, which the refactor fixed instead of suppressing.
- Consequences: Under `--strict`, warnings fail the gate too. For example, a type body over 250 lines must be split.

## D-027 CRAP gate scope
- Date: 2026-11-07 · Status: accepted (implements D-004)
- Decision: `scripts/crap.sh` scores every function that `lizard` finds under `Genki/`, except functions declared inside a type that conforms to `View`. A function fails at CRAP ≥ 10. CI runs the gate on every PR.
- Why: Layout code has no unit tests by design (D-020 keeps UI testing to one smoke flow), so a View's CRAP would always be "uncovered" and the number would mean nothing. Everything else, including adapters like `OCRService`, has to be simple, tested, or both.
- Consequences: `lizard` doesn't report computed properties, so their getters (for example `categoryValue`) aren't scored. Keep real logic in functions, or test the property directly.

## D-028 Bilingual documentation mirrors and single-language high-frequency docs
- Date: 2026-11-30 · Status: accepted (supersedes D-009 for documentation)
- Decision: User-facing and stable engineering docs live in English and Simplified Chinese mirrors: `README.md` (default English) + `README.zh-CN.md`, `CONTRIBUTING.md` + `CONTRIBUTING.zh-CN.md`, `PRIVACY.md` + `PRIVACY.zh-CN.md`, `SECURITY.md` + `SECURITY.zh-CN.md`, and mirrored directories `docs/en/` ↔ `docs/zh-CN/` (`README.md`, `USE_CASES.md`, `ARCHITECTURE.md`, `FEATURE_MAP.md`, `DECISIONS.md`, and future `DESIGN.md`). High-frequency workflow and agent instruction files (`AGENTS.md`, `CLAUDE.md`, `docs/TODO.md`) stay single-language English as the single source of truth; `docs/GLOSSARY.md` stays a single multi-language table. `scripts/check_docs_sync.py` blocks CI if mirrors drift in files, stable IDs (`D-xxx`, `UCx`, `Fx.y`), or Mermaid diagram counts.
- Why: Both Chinese and international contributors and users should be able to read the project documentation natively, while avoiding constant merge/sync churn on task markers and agent instructions.
- Consequences: Any change to a mirrored doc requires updating its counterpart in the same PR.

## D-029 English as UI source language with Simplified Chinese localization
- Date: 2026-11-30 · Status: accepted (supersedes D-009 for app UI)
- Decision: Set English (`en`) as the app's development source language and maintain Simplified Chinese (`zh-Hans`) translations in `Genki/Localizable.xcstrings` and `Genki/InfoPlist.xcstrings`. Pull T-011 forward from M3 into M1 so new screens are localized from day one. Fix measured I18N traps: custom view titles take `LocalizedStringResource` / `LocalizedStringKey` instead of raw `String`; default attachment display names are resolved dynamically at presentation time rather than persisted as translated strings; `OCRService.pageSeparator` is language-neutral (`\n\n---\n\n`); `HealthRecord.sourceLanguageCode` stores full BCP-47 tags. `scripts/check_i18n.py` verifies 100% `en` + `zh-Hans` coverage in CI. English medical report OCR field extraction is deferred to Post-v1 (T-045).
- Why: Aligns `project.pbxproj` (`developmentRegion = en`), open-source contributor conventions, and Xcode String Catalog symbols, while preventing localization debt before M1/M2 UI work.
- Consequences: Every new user-facing string and permission prompt must add its `zh-Hans` translation in the same commit or CI fails.

## D-030 Locale-aware fictional demo data in DEBUG builds
- Date: 2026-11-30 · Status: accepted
- Decision: `DemoDataSeeder` (`#if DEBUG` only) includes two independent fictional datasets (`en` and `zh-Hans`) sharing the existing C2PA AI-generated demo images, chosen at initial empty-store launch from the active locale (injectable via `locale` parameter for unit tests). Demo record prose stays inside `#if DEBUG` Swift code and is never added to `Localizable.xcstrings`.
- Why: Enables realistic English and Chinese UI verification, search testing, and App Store preview screenshots without polluting the production String Catalog.
- Consequences: Demo records keep the language chosen when seeded; English demo records use strictly fictional hospital names.

## D-031 Backup restore conflict resolution and corrupt-asset handling
- Date: 2026-11-30 · Status: accepted (settles Q-1 and Q-2; refines D-022)
- Decision:
  - **Conflict resolution (Q-1):** Records matching a local `recordID` with identical fields and attachment hashes skip silently. Only when actual differences exist does the restore confirmation screen show a batch strategy picker: **Keep local (default)**, **Overwrite with backup**, or **Keep newer (`updatedAt`)**. Local-only records are never deleted. Every strategy remains idempotent on repeated restore.
  - **Corrupt or missing assets (Q-2):** Fail closed by default — write nothing, list every affected record and asset, and recommend canceling. When intact records remain, offer an explicitly warned secondary rescue action to skip affected records completely and restore only the intact records. Never write partial or image-missing records.
- Why: Blind Last-Write-Wins blocks rolling back accidental local edits from an older backup and can silently overwrite edits; pure all-or-nothing refusal can lock out hundreds of intact records when a single asset in a user's only backup is damaged.
- Consequences: Restore verification computes intact, identical, new, conflicting, and damaged record sets before touching SwiftData.

## D-032 Backup transfer completeness, plain ZIP, and temporary-file hygiene
- Date: 2026-11-30 · Status: accepted (refines D-022 and D-023)
- Decision: Before freezing backup `schemaVersion = 1` in T-014, extend `HealthRecordTransfer` to include `medicalRecordNumber`, `followUpDate`, and attachment `sortOrder` / `source` / `displayName`. Hash both `records.json` and every asset with SHA-256 in `manifest.json`. Plain export writes a standard `.zip` implemented with Apple's built-in `Compression` framework (zero third-party dependencies) rather than `.aar`, so files remain portable across platforms. Encrypted export registers a `.genkibackup` UTType. All temporary files created during export, restore, or sharing (T-023) use `.completeFileProtection` and are deleted via `defer`.
- Why: `HealthRecordTransfer` currently omits several stored fields; `.aar` is not universally readable outside Apple platforms; temporary plaintext files must never linger in `tmp/`.
- Consequences: T-014 includes a small pure-Swift ZIP module backed by `Compression` and round-trip tests covering every stored field.

## D-033 Minimum deployment target iOS/iPadOS 26.0
- Date: 2026-11-30 · Status: accepted
- Decision: Lower `IPHONEOS_DEPLOYMENT_TARGET` from `26.5` to `26.0` (and update `scripts/ci_simulator.py` `MINIMUM_IOS` to `(26, 0)`).
- Why: No code uses iOS 26.5-only APIs; requiring `.5` needlessly excludes App Store users on iOS 26.0–26.4 (D-005).
- Consequences: CI continues running on the lowest available 26.0+ simulator on `macos-26` (currently 26.5+).

## D-034 Automated guardrails, commit convention, and mutation-testing spike
- Date: 2026-11-30 · Status: accepted (refines D-004)
- Decision:
  - Add `scripts/check_guardrails.py` to CI to enforce non-negotiables 1, 2, and 5 statically: no `print`/`debugPrint`/`dump`, no `import CloudKit`/`HealthKit`, no `URLSession`/`URLRequest`, and no `Logger` interpolation without `privacy: .private` under `Genki/`.
  - Standardize commits on Conventional Commits (`type(scope): summary (T-xxx)`), with Why / What / Proof in the body for non-trivial changes.
  - Time-box T-006 (`muter`) as a compatibility spike against Xcode 26+, Swift Testing, and file-system-synchronized groups; if incompatible or impractically slow on simulator targets, adopt a local `GenkiCore` Swift Package or lightweight targeted mutation runner via a new decision.
- Why: Automating privacy/network non-negotiables prevents accidental regressions; `muter` compatibility with Swift Testing and Xcode 26 synchronized groups is unverified.
- Consequences: CI gains a fast static gate before building; T-006 won't stall M1–M2 on incompatible third-party tooling.

## D-035 No agent self-acceptance; clean-context independent PR review
- Date: 2026-11-30 · Status: accepted
- Decision: An agent that authored a non-trivial change must not self-approve it for PR or merge. Before asking the human to push or open a PR (D-010), launch a fresh, read-only clean-context review agent with no author conversation history, supplying only `AGENTS.md` (non-negotiables, 6-point review checklist, DoD), the relevant `docs/TODO.md` `Done when` criteria, and `git diff main...HEAD` (plus test/screenshot evidence). Findings use `Blocker / Major / Minor / Pass` with `file:line` evidence. Cap fix-and-recheck iterations at 2 rounds and escalate unresolved disagreements to the human. Purely trivial single-line typo edits may skip with `skip: trivial`. Also extend `scripts/check_guardrails.py` to reject committed signing/secret/database files and provide `scripts/verify.sh` as a single local verification entry point.
- Why: Author agents carry confirmation bias and writing context that can mask faulty assumptions, weak tests, or subtle guardrail/I18N gaps. Independent review complements—and never replaces—human approval (D-010).
- Consequences: Every non-trivial agent-authored branch undergoes an independent clean-context audit before PR approval; PRs record the review verdict and resolved findings.

## D-036 M1 data-safety implementation decisions (schema, protection upgrade, backup container and UI entry)
- Date: 2026-11-30 · Status: accepted (implements D-007, D-012, D-022, D-023, D-031, D-032)
- Decision:
  - **Schema V1 compatibility (T-007):** `GenkiSchemaV1` matches the exact existing SQLite column layout without retroactively adding `@Attribute(.unique)`; existing types alias to `GenkiSchemaV1`.
  - **Existing-store protection upgrade (T-021):** In addition to `Genki.entitlements` (`NSFileProtectionComplete`), app startup idempotently upgrades existing store files (`default.store`, `-wal`, `-shm`, external storage) to `.complete`.
  - **Backup container (T-014):** Plain export writes a standard `.zip` using `Compression` (`DEFLATE` for `manifest.json`/`records.json`, `STORE` for binary `assets/*`; reader supports both `STORE` and `DEFLATE`, checks CRC-32, rejects Zip Slip paths, and caps JSON metadata size). Encrypted export (`.genkibackup`) wraps that exact `.zip` in Apple Encrypted Archive (`hkdf_sha256_aesctr_hmac__scrypt__none`, verified in iOS SDK; prepends the 20-byte domain prefix `genki-health-backup:` before the user password so >=8-char passwords satisfy AEA's measured 20-byte internal minimum while remaining decryptable offline via macOS `aa decrypt`). Restore detects format by magic bytes (`AEA1` vs `PK\x03\x04`).
  - **Transfer schema v1 completeness (T-014):** Before freezing `schemaVersion = 1`, `HealthRecordTransferRecord` adds `followUpDate: Date?`, `isDemo: Bool`, and `attachments: [HealthMediaAttachmentMetadata]` (with `sortOrder`, `source`, `displayName`), plus `HealthRecordFieldIdentifier.medicalRecordNumber` and lossless 1:1 `AttachmentKind` mapping. Timestamps serialize with ISO-8601 millisecond precision.
  - **Password and UI entry (T-014):** Encrypted export requires at least 8 characters, confirmation match, and a lost-password warning. Before M3 adds a Settings screen, Backup & Restore live in a top-right `...` menu on the record list (Export disabled when 0 records; Restore always enabled), and `.genkibackup` is registered as an exported UTType so users can open backups directly from the iOS Files app.
- Why: One ZIP packager wrapped by AEA avoids maintaining two directory archivers while keeping `.genkibackup` decryptable via macOS `aa` CLI; upgrading existing store files ensures pre-T-021 installs also get lock-screen protection; avoiding a premature Settings screen keeps M1 focused.
- Consequences: M3 (T-024) will later relocate or mirror Backup & Restore inside Settings alongside the opt-in app lock.

