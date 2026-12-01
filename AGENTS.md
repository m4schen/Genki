# Genki: instructions for agents and contributors

Read this file before you change anything. It is the source of truth for how work happens in this repo. `CLAUDE.md` imports it. Other agents (Codex, Cursor, Copilot) read it directly. Humans should follow it too. Decision IDs (D-xxx) point to `docs/en/DECISIONS.md` (Chinese mirror: `docs/zh-CN/DECISIONS.md`).

## What Genki is

Genki is a personal health archive for iPhone and iPad. The patient owns it. It collects visit records, checkup reports, test results and medical images from different hospitals in one place on the device.

- **Audience:** a public App Store app, one person per install (D-005). The license is Apache-2.0 (D-017).
- **Current phase:** making v1 work, milestones M0–M3. Next, M4 redesigns the UI and M5 releases. The scope and order are in `docs/TODO.md` (D-006, D-019).
- **Stack:** SwiftUI, SwiftData, Vision (on-device OCR), VisionKit (document scanner). No third-party dependencies.
- **Targets:** iOS/iPadOS 26.0+ (D-033). iPhone and iPad are both first-class (D-008). Built with Xcode 26.5+ (verified on Xcode 27.2).
- **Build settings that matter:** `SWIFT_VERSION = 6.0` (D-016), `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`. The project uses file-system-synchronized groups, so new files under `Genki/` are picked up without editing `project.pbxproj`.
- **Languages (D-028, D-029):**
  - Code, comments, commits, and high-frequency workflow files (`AGENTS.md`, `CLAUDE.md`, `docs/TODO.md`) are single-language **English**.
  - User-facing and stable project documentation are **bilingual mirrors** in English and Simplified Chinese: `README.md` / `README.zh-CN.md`, `CONTRIBUTING.md` / `CONTRIBUTING.zh-CN.md`, `PRIVACY.md` / `PRIVACY.zh-CN.md`, `SECURITY.md` / `SECURITY.zh-CN.md`, and `docs/en/` ↔ `docs/zh-CN/`. `docs/GLOSSARY.md` is a single multi-language table.
  - The app UI's development source language is **English (`en`)**, with **Simplified Chinese (`zh-Hans`)** maintained in `Localizable.xcstrings` and `InfoPlist.xcstrings`.

## Non-negotiables

Stop and ask the human before you cross any of these lines. A "yes" goes into `docs/en/DECISIONS.md` and `docs/zh-CN/DECISIONS.md`.

1. **Health data stays on the device** unless the user takes an explicit action, such as exporting or sharing. Do not add network calls, analytics, crash reporters, or third-party SDKs. The App Store privacy label says "Data Not Collected", and that must stay true.
2. **No CloudKit or HealthKit in v1, and no new entitlement or permission string without a decision.** Approved so far: camera (`NSCameraUsageDescription`), `NSFileProtectionComplete` data protection (D-012), and Face ID for the opt-in app lock (D-013). iCloud sync and Apple Health writes come after v1. Adding either one needs a decision that also defines its adapter boundary (D-018).
3. **Do not lose user data.** Existing stores hold real records, and they must survive every update (D-007). Every SwiftData schema change ships with a migration and a test that opens a store from the previous version. Destructive actions need confirmation or undo. A backup restore is idempotent (D-022, D-031).
4. **Never commit real patient data.** That covers tests, fixtures, screenshots, issues, commit messages, and logs. Demo data is fictional and sets `isDemo = true` (D-030).
5. **Do not log health content.** Never `print` field values. If you must log with `os.Logger`, mark the values `privacy: .private`.
6. **OCR is a suggestion.** Extracted values reach the form only through `DraftField.suggest`, which writes only to fields still at their default value, so OCR never overwrites what the user typed or picked (`Genki/RecordDraft.swift`). A field OCR filled shows a "From OCR" marker until the user edits or confirms it (D-014). The original image is always kept.
7. **No medical interpretation.** The app does not judge results as normal or abnormal, diagnose, or recommend treatment. Never use diagnostic or prescriptive UI copy.

## How to work: pstack routes, ub-mode executes

This repo combines two agent skill stacks:

- **pstack**: Lauren Tan's (poteto) workflow stack. Its entry skill, `poteto-mode`, sends each task to a *playbook* and a set of *principles*.
- **ub-mode**: Robert C. Martin's (Uncle Bob) discipline. Every change goes through **First Make it Work → Then Make it Right → Practice**.

The two stacks share principle names. ub-mode is the reduced set. This repo does not include either skill (D-003). You can install them yourself if you want, but this file is complete on its own, and it wins where they disagree. The overrides are marked **[Genki]**.

**[Genki] Functional first.** In M0–M3, use standard SwiftUI components and system styling, with no custom visual design. This overrides pstack's "Experience First" for those milestones. From M4 on, UI code uses only the tokens and components in `Genki/DesignSystem/` (D-024).

### Start every non-trivial task like this

1. In your first message, state the goal, the problem, and the smallest change you expect to make. Then proceed without waiting, unless a non-negotiable is involved. If the evidence rules out the requested change, show the evidence and stop.
2. Find the item in `docs/TODO.md`, or add one. Set it to `[~]` with your name or agent ID. Work the current milestone before you start a later one.
3. Pick a playbook from the table below and copy its steps into your task list. If you skip a step, keep it in the list as `skip: <reason>`.

| Playbook | Use when | Steps |
|---|---|---|
| Session pickup | Starting a session | Read `docs/TODO.md` (the `[~]` items first) → `git log --oneline -15` → `git status` → continue the oldest `[~]` you own |
| Feature | New user-visible behavior | Find its use case in `docs/en/USE_CASES.md` → read the code path (*how*) → design the boundary first if the change crosses files/modules (*architect*) → failing test → smallest change → Make it Right → prove in the simulator → update both mirrors of `FEATURE_MAP.md` + `docs/TODO.md` |
| Bug fix | Something is wrong | Reproduce with a failing test → find the first place it went wrong → fix there → Make it Right → prove |
| Refactoring | Same behavior, better structure | Pin the behavior with tests → change the structure → prove the behavior is unchanged → delete what became dead |
| Investigation | A question, with no code change | Stay read-only. Report findings labeled **measured** / **inferred** / **guess**, with file:line evidence |
| Perf issue | Slow, hot, or heavy | Measure first (Instruments or a timed test) → explain what limits the number → change → measure again |
| Design direction | Starting M4, or a new visual area | Build 2–3 distinct clickable mockups of the list, record and add-record screens → the human picks one → write `docs/{en,zh-CN}/DESIGN.md` + `Genki/DesignSystem/` → rebuild each screen with Visual parity (D-025) |
| Visual parity | Matching a design or screenshot | Simulator screenshot before → change → screenshot after on iPhone and iPad → compare |
| Prototype | Exploring an idea | Throwaway branch, no gates. Then delete it or rebuild it through Feature |
| PR review | Before requesting push / PR on non-trivial work | Spawn a fresh, read-only clean-context reviewer with only `AGENTS.md`, `TODO.md` `Done when`, and `git diff main...HEAD` → audit the 6-point checklist → fix `Blocker`/`Major` findings (max 2 rounds; escalate disagreements) → attach review summary to report (D-035) |
| Pause safely | Stopping mid-task | Leave the tree building. Update the `TODO.md` item with what is done, what is left, and the next command |

### Phase 1: First make it work

- **Laziness Protocol.** Ship the smallest complete edit. One decision lives in one place.
- **Foundational Thinking.** Get the data shape right before writing logic. In Genki, settle the SwiftData model and transfer types before views.
- **TDD.** Write the failing test first with Swift Testing (`import Testing`, `@Test`, `#expect`). Watch it fail for the expected reason, then make the smallest change that passes. If an honest test is impractical, as with pure layout, do not write a bad one. Prove it in the simulator instead.
- **Redesign from First Principles.** Do not bolt a new requirement onto the old design. Ask what you would have built if you had known about the requirement from the start, then deliver that in pieces.
- **Attack the Premise.** If two fixes based on the same premise fail the same check, write the premise down in one sentence and test it before you try a third fix.
- **Subtract Before You Add.** Remove the obsolete path before you build its replacement.
- **Outcome-Oriented Execution.** Aim at an end state you can check. Do not keep compatibility shims for code that never shipped. Persisted user data is the exception (see non-negotiable 3).
- **Build the Lever.** For repeated non-trivial work, do one unit by hand, then build the script or check that does the rest.
- **Architecture, in Swift terms:**
  - *Model the Domain.* Use the terms in `docs/GLOSSARY.md`. Add new terms there.
  - *Boundary Discipline.* Parse external input once, where it enters. OCR text becomes `ExtractedHealthFields`. Scanner, photo and file bytes become `AttachmentDraft`. Backups become `HealthRecordTransferRecord`. Keep business logic out of `View` bodies by moving it into plain types that can be tested without SwiftUI.
  - *Type System Discipline.* New code uses enums, not strings. SwiftData stores raw strings, such as `category` and `kind`, which convert at the model edge (`categoryValue`, `kindValue`). No `try!`, and no force unwraps outside tests and previews. Do not use `@unchecked Sendable` or `nonisolated(unsafe)` unless a comment names the external constraint that requires it.
  - *Make Operations Idempotent.* Seeding, import, migration and backup restore key on stable IDs (`recordID`, `attachmentID`). Running twice gives the same result.
  - *Separate Before Serializing Shared State.* Use one `ModelContext` per actor. Never pass `@Model` objects across actors. Pass IDs or `HealthRecordTransferRecord` instead.

### Phase 2: Then make it right

- **Fix Root Causes.** A guard that only hides the crash is not a fix.
- **Sequence Work into Verifiable Units.** Every unit ends with a passing build and passing tests before the next one starts.
- **Test Behavior, Not Implementation.** Call the code the way its user does and check what that user would see. If the test would still pass when every function returned nothing, delete it.
- **Quality gates.** Uncle Bob's `crapper`, `dryer` and `mutator` do not support Swift, so this repo uses equivalents (D-004, D-034). A gate blocks merging once its tool exists:

  | Gate | Genki tool | Threshold | Blocking |
  |---|---|---|---|
  | Build | `xcodebuild build` | no new warnings (`SWIFT_TREAT_WARNINGS_AS_ERRORS=YES`) | now |
  | Tests | `xcodebuild test` | all pass | now |
  | Lint | `swiftlint lint --strict` | zero violations (D-026) | now |
  | Crapper | `scripts/crap.sh`: `lizard` complexity + `xccov` coverage | CRAP < 10 per function outside `View` types (D-027) | now |
  | Guardrails | `python3 scripts/check_guardrails.py` | zero privacy/network/logging violations (D-034) | now |
  | Docs sync | `python3 scripts/check_docs_sync.py` | EN/ZH mirrors 1:1 with matching IDs and Mermaid counts (D-028) | now |
  | I18N | `python3 scripts/check_i18n.py` | 100% `en` + `zh-Hans` coverage in `.xcstrings` (D-029) | now |
  | Dryer | PMD CPD (`--language swift`) | no clone ≥ 50 tokens in `Genki/` | once T-005 lands |
  | Mutator | `muter` (or spike fallback, D-034) | no surviving mutants in changed non-View files | once T-006 lands |
  | UI smoke | XCUITest smoke flow | passes | once T-026 lands |

  CI (`.github/workflows/ci.yml`) runs Guardrails, Docs sync, I18N, Lint, Build + Tests (with warnings treated as errors) and Crapper on every PR and on `main`.

  If a gate cannot run locally, say so in your report, for example "Crapper: not run, lizard not installed". Never claim a gate passed when it did not run.
- **Refactoring.** Pin what the code does, change the structure, then prove the behavior did not change.

### Phase 3: Practice

- **Keep a Log.** Your final report lists what you did, why, and the evidence. Commit messages carry the same three things.
- **Guard the Context Window.** Send broad searches to subagents and keep only their summaries. Never delegate the playbook itself. Verify what a subagent says it did before you repeat it.
- **Worktree Cleanup.** Remove worktrees and branches you created once they are merged or abandoned. Uncommitted work waits for a human decision.
- **Independent Review (D-035).** **[Genki]** An author agent must never self-approve a non-trivial branch. Before asking the human to push or open a PR, spawn a fresh, read-only clean-context review agent (with zero author conversation history) given only `AGENTS.md`, the relevant `docs/TODO.md` `Done when` items, and `git diff main...HEAD` (plus test/screenshot evidence). The reviewer audits 6 mandatory checks and reports `Blocker / Major / Minor / Pass` with `file:line` evidence:
  1. *Privacy & non-negotiables:* no network calls, unredacted logs, committed secrets/databases, lingering plaintext temp files, or diagnostic copy.
  2. *Data safety:* schema changes ship with migrations and tests; destructive/restore flows confirm and preserve user data idempotently.
  3. *Test honesty:* tests verify user-visible behavior and would fail if core logic regressed.
  4. *Bilingual & I18N quality:* EN/ZH mirrors agree semantically; UI copy is natural in both languages and matches `docs/GLOSSARY.md`.
  5. *Architecture & boundaries:* no business logic in `View.body`; no `try!`, silent catches, or gate bypasses.
  6. *`Done when` verification:* every `docs/TODO.md` criterion is backed by measured evidence.
  Cap fix-and-recheck iterations at 2 rounds; escalate unresolved disagreements to the human. Trivial single-line typo edits may skip with `skip: trivial`.
- **Commit, then push.** **[Genki]** Commit to a feature branch after each verified unit, without asking. Follow Conventional Commits: `type(scope): summary (T-xxx)` (e.g., `feat(i18n): migrate UI to English source with zh-Hans catalog (T-011)`), with Why, What, and Proof in the body for non-trivial commits (D-034). Never commit directly to `main`, which changes only through PRs. Pushing, opening PRs, merging, tagging and releasing need explicit human approval (D-010). This overrides ub-mode's "push to the main line".

## Definition of done

- [ ] Every blocking gate in the table above passes. Every non-blocking gate passed, or the report names it as "not run" with the reason.
- [ ] New behavior has a test that failed before the change.
- [ ] UI changes were run in the simulator on iPhone and on iPad (and checked in both `en` and `zh-Hans` when text changed), with screenshots verified. If the layout changed, also check the largest Dynamic Type size and dark mode.
- [ ] For non-trivial changes, an independent clean-context read-only review agent audited `git diff main...HEAD` against the 6-point checklist, and all `Blocker`/`Major` findings are resolved or escalated (D-035).
- [ ] CI is green on the PR.
- [ ] `docs/TODO.md` item set to `[x]` with the commit hash. Both `docs/en/FEATURE_MAP.md` and `docs/zh-CN/FEATURE_MAP.md` updated. Both `docs/en/DECISIONS.md` and `docs/zh-CN/DECISIONS.md` updated if a decision was made.
- [ ] If a use-case flow or a diagrammed design changed, both `en` and `zh-CN` mirrors of `USE_CASES.md` or `ARCHITECTURE.md` are updated in the same PR.
- [ ] The final report cites only the principles that actually shaped a decision, and labels claims measured / inferred / guess.

## Commands

If `xcodebuild` reports "requires Xcode, but active developer directory … is a command line tools instance", run `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`, or run `sudo xcode-select -s /Applications/Xcode.app` once.

```bash
# One-command local verification (--fast skips xcodebuild and CRAP)
scripts/verify.sh --fast
scripts/verify.sh

# Build (verified working)
xcodebuild -project Genki.xcodeproj -scheme Genki \
  -destination 'platform=iOS Simulator,name=iPhone 17' build | xcbeautify

# Test: GenkiTests via the shared Genki scheme
xcodebuild -project Genki.xcodeproj -scheme Genki \
  -destination 'platform=iOS Simulator,name=iPhone 17' test | xcbeautify

# Lint (config: .swiftlint.yml, verified: 0 violations)
swiftlint lint --strict

# Repo guardrails, bilingual docs sync, and I18N coverage
python3 scripts/check_guardrails.py
python3 scripts/check_docs_sync.py
python3 scripts/check_i18n.py

# CRAP gate: runs the tests with coverage, then scores every function (D-027)
# Needs lizard from PyPI (`pip install lizard`), not the Homebrew formula of that name
scripts/crap.sh
```

CI runs the same commands on GitHub's `macos-26` runner with Xcode 26.6 and the lowest available iOS 26.0+ simulator (`scripts/ci_simulator.py`).

The document scanner needs a real device camera. Photo import and manual entry work in the simulator. Debug builds seed three fictional demo records matching the active locale on first launch (D-030).

## Releases

- **Only the human** signs, archives, and uploads to TestFlight and App Store Connect. Agents never touch certificates, provisioning profiles, or App Store Connect (D-021).
- **Agents prepare:** the version and build number bump, bilingual release notes, a check that the privacy label is still "Data Not Collected" (non-negotiable 1), and the `vX.Y.Z` tag. The tag is pushed only after approval.

## Code map

| File | Owns |
|---|---|
| `Genki/GenkiApp.swift` | App entry: opens the store, or shows `StoreUnavailableView` |
| `Genki/GenkiStore.swift` | The one place the schema, `cloudKitDatabase: .none`, migration plan, and `.complete` file-protection upgrade live; `StoreUnavailableView` |
| `Genki/GenkiSchema.swift` | `GenkiSchemaV1` (`VersionedSchema` 1.0.0), `HealthRecord`/`RecordAttachment` models and typealiases, `GenkiSchemaMigrationPlan` |
| `Genki/Genki.entitlements` | `com.apple.developer.default-data-protection = NSFileProtectionComplete` (D-012) |
| `Genki/Info.plist` | Exported UTType `com.yikmingchen.genki.backup` (`.genkibackup`), document type, open-in-place (D-023, D-036) |
| `Genki/HealthRecord.swift` | `HealthRecordCategory`, `AttachmentKind`, `AttachmentSource`; model extensions and dynamic attachment display names |
| `Genki/HealthRecordTransfer.swift` | Frozen v1 versioned, store-independent transfer types for backup/restore (D-022, D-032) |
| `Genki/HealthRecordTransferMapper.swift` | SwiftData ↔ Transfer snapshot mapping, ISO-8601 ms coding, SHA-256, lossless `AttachmentKind`, semantic equality |
| `Genki/ZipCompression.swift`, `Genki/StandardZipArchive.swift` | Pure-Swift `.zip` encoder/decoder (`Compression` DEFLATE + STORE, CRC-32, Zip Slip & size guards) |
| `Genki/EncryptedArchiveCodec.swift` | Apple Encrypted Archive (`.genkibackup` scrypt) codec, magic-byte detection, `ProtectedTempWorkspace` |
| `Genki/BackupArchive.swift`, `Genki/BackupRestoreEngine.swift` | `BackupManifest`, `BackupExporter`, `BackupRestoreEngine` (SHA-256 verification, D-031 Q-1/Q-2) |
| `Genki/BackupFileDocument.swift`, `Genki/BackupExportFormState.swift` | `.genkibackup` `UTType`/`FileDocument`, coordinated `BackupFileReader`, pure export form validation |
| `Genki/BackupExportSheet.swift`, `Genki/BackupRestoreSheet.swift`, `Genki/BackupRestoreSubviews.swift` | Backup export and restore sheets (encrypted/plain modes, password unlock, Q-1 conflicts, Q-2 fail-closed/rescue) |
| `Genki/ContentView.swift` | Record list, search box, swipe-to-delete with confirmation, Home `...` backup/restore menu, `.onOpenURL` |
| `Genki/RecordTimeline.swift` | Search filter and month grouping (pure, tested); `searchableFields` |
| `Genki/NewHealthRecordView.swift` | Add-record form: attachments, scanner/photo import, OCR trigger, save |
| `Genki/RecordFormSections.swift` | The form's text sections; `Binding<RecordDraft>.field(_:)` |
| `Genki/RecordDraft.swift` | `RecordDraft`, `DraftField`, `FieldOrigin`, `AttachmentDraft`: every form rule (tested) |
| `Genki/RecordFormField.swift` | Keyboard focus order (pure, tested) |
| `Genki/AttachmentDraftThumbnail.swift` | Thumbnail of an unsaved attachment |
| `Genki/HealthRecordDetailView.swift` | Read-only detail, attachment viewer |
| `Genki/OCRService.swift` | Vision OCR; `HealthFieldExtractor` (pure, tested) and `FieldPattern` |
| `Genki/DocumentScannerView.swift` | VisionKit scanner adapter (pages, cancel, failure) |
| `Genki/DemoDataSeeder.swift` | DEBUG-only locale-aware fictional records (`en` / `zh-Hans`) and AI-generated demo images |
| `Genki/HealthRecordStyle.swift` | SF Symbols and tints per category/kind |
| `Genki/Localizable.xcstrings`, `Genki/InfoPlist.xcstrings` | String Catalogs (`en` source, `zh-Hans` translations) |
| `Genki/String+Trimmed.swift`, `Genki/Binding+IsPresenting.swift` | Small shared helpers |
| `GenkiTests/` | Swift Testing unit tests; `TestStore` gives each test an in-memory store |
| `scripts/crap.sh`, `scripts/crap.py` | The CRAP gate |
| `scripts/check_guardrails.py`, `scripts/check_docs_sync.py`, `scripts/check_i18n.py` | CI gates for privacy/network/file guardrails, bilingual doc parity, and I18N coverage |
| `scripts/test_gates.py`, `scripts/verify.sh` | Unit tests for CI gate scripts and unified local verification runner (`--fast` or full) |
| `.github/workflows/ci.yml`, `scripts/ci_simulator.py` | CI pipeline and simulator selector |
| `Genki/DesignSystem/` | Starting in M4: color, type and spacing tokens, and shared components (T-029) |

## Conventions

- **Tests:** use Swift Testing for unit tests. The only UI test is one XCUITest smoke flow: create → search → edit → delete with confirmation (T-026, D-020). Tests use an in-memory `ModelContainer` and never use the real store.
- **Strings & I18N (D-029):**
  - English (`en`) is the development source language; Simplified Chinese (`zh-Hans`) translations live in `Genki/Localizable.xcstrings` and `Genki/InfoPlist.xcstrings`.
  - User-facing text uses `LocalizedStringResource`, `String(localized:)`, or a SwiftUI `LocalizedStringKey` literal. Never pass raw `String` for static titles into custom `View` helpers (`DetailRow`, `DetailBlock`, etc.).
  - Never concatenate UI text or persist translated default strings into SwiftData. Use String Catalog plural variations for counts and proper interpolation placeholders for accessibility labels.
  - Keep terminology aligned with `docs/GLOSSARY.md` across forms, detail views, and docs. Never write diagnostic or prescriptive copy (non-negotiable 7).
  - Keep layout direction-neutral (`.leading`/`.trailing`, never `.left`/`.right`).
- **Styling:** use system styling until M4. After M4, use only `Genki/DesignSystem/` (D-024).
- **Accessibility:** every control has a label. Decorative images use `.accessibilityHidden(true)`. Rows combine their children (`.accessibilityElement(children: .combine)`).
- **Comments:** write one only for a non-obvious constraint that comes from outside the code, such as an OS limitation, a privacy rule, or a data-format promise. The doc comments in `HealthRecordTransfer.swift` and `RecordDraft.swift` are the model.
- **Dependencies:** none. Adding a Swift package needs a `DECISIONS.md` entry.
- **Previews:** use in-memory containers with fictional data only.

## Tracking docs

| File | Purpose | Mirror? | Who updates it |
|---|---|---|---|
| `README.md`, `README.zh-CN.md` | Project overview for users and open-source readers | Yes (EN / ZH) | Whoever changes user-facing scope or setup |
| `CONTRIBUTING.md`, `CONTRIBUTING.zh-CN.md` | Contributor setup, workflow, and PR rules | Yes (EN / ZH) | Whoever changes contributor workflow |
| `PRIVACY.md`, `PRIVACY.zh-CN.md` | Public privacy policy ("Data Not Collected") | Yes (EN / ZH) | Whoever changes privacy posture or permissions |
| `SECURITY.md`, `SECURITY.zh-CN.md` | Private vulnerability reporting policy | Yes (EN / ZH) | Maintainers |
| `docs/README.md` | Bilingual entry index to `docs/` | Bilingual hub | Whoever adds a doc |
| `docs/{en,zh-CN}/USE_CASES.md` | Actors and use cases (requirements model). Alternate flows become tests | Yes (EN / ZH) | Whoever changes a use case's behavior |
| `docs/{en,zh-CN}/ARCHITECTURE.md` | Layers, domain model, capture flow, and field-origin state machine (Mermaid) | Yes (EN / ZH) | Whoever changes a diagrammed design |
| `docs/{en,zh-CN}/FEATURE_MAP.md` | What the app does, by area, with status, v1 scope and code pointers | Yes (EN / ZH) | Whoever changes a feature's status |
| `docs/{en,zh-CN}/DECISIONS.md` | Decisions with reasons. Append-only; supersede an entry instead of editing it | Yes (EN / ZH) | Whoever makes or records a decision |
| `docs/TODO.md` | The single backlog, ordered by milestone (D-011). Claim `[~]`, finish `[x]` + hash | Single EN | Everyone, every task |
| `docs/GLOSSARY.md` | Domain terms in en / zh-Hans / code | Single multi-lang | Whoever introduces a term |
| `docs/{en,zh-CN}/DESIGN.md` | Starting in M4: chosen visual direction and design system rules | Yes (EN / ZH) | Whoever changes the design system |

## Authority

- **Proceed without asking:** reversible local work. That covers reading, editing, building, testing, simulator runs, local branches and worktrees, and commits to feature branches.
- **Ask first:** pushing, PRs, merging, tags, releases, adding dependencies, entitlements or permission strings, deleting a user-visible feature, and anything that touches a non-negotiable.
- **Never:** commit to `main`, handle signing material, or use App Store Connect.
- **Never block on the human for reversible in-scope work.** Make the reasonable choice, note it in the report, and keep going.
