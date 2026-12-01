# Feature map

English | [简体中文](../zh-CN/FEATURE_MAP.md)

What Genki does today, what v1 needs, and where each piece lives. Change statuses in both `docs/en/FEATURE_MAP.md` and `docs/zh-CN/FEATURE_MAP.md` whenever a feature changes. Backlog items in [../TODO.md](../TODO.md) point here by feature ID.

**Status:** `shipped` works end to end · `partial` works with known gaps · `planned` agreed but not built · `deferred` agreed not now
**v1:** `yes` must ship in the first App Store release · `post` after v1 (D-006)

Last verified against code: 2026-12-01, branch `feat/m1-backup-restore`.

## F1 Records

| ID | Feature | Status | v1 | Where | Notes |
|---|---|---|---|---|---|
| F1.1 | Create a record by hand | shipped | yes | `NewHealthRecordView.swift`, `RecordFormSections.swift`, `RecordDraft.swift` | Date, institution, department, conclusion; more fields under "More Information" |
| F1.2 | Categories: visit / checkup / test / other | shipped | yes | `HealthRecord.swift` `HealthRecordCategory` | Stored as a raw string (D-002). `categoryValue` maps legacy Chinese values |
| F1.3 | Edit an existing record | planned | yes | — | Includes editing fields and adding/removing attachments (T-010) |
| F1.4 | Delete a record | shipped | yes | `ContentView.swift` `delete(_:)` | Swipe action, then a confirmation dialog; saves explicitly and rolls back on failure (T-008) |
| F1.5 | Follow-up date | partial | yes | `HealthRecord.followUpDate` | Stored and shown. Reminders come after v1 (T-015) |
| F1.6 | Save reliability | shipped | yes | `RecordDraft.save(in:)` | Explicit `save()`; failure shows an alert, keeps the form open, and removes only its own inserts (T-009) |
| F1.7 | Several people per install (family) | deferred | post | — | v1 is one person per install (D-005, T-037) |

## F2 Capture

| ID | Feature | Status | v1 | Where | Notes |
|---|---|---|---|---|---|
| F2.1 | Scan paper documents | shipped | yes | `DocumentScannerView.swift` | Device only; reports pages, cancel, or failure |
| F2.2 | Import photos and medical images | shipped | yes | `NewHealthRecordView.importPhotos` | Up to 20 per pick, images only |
| F2.3 | Import PDFs and files | planned | yes | — | `AttachmentSource.fileImport` exists but nothing uses it yet (T-013) |
| F2.4 | Attachment kinds: document / medical image / photo / other | shipped | yes | `AttachmentKind` | Bytes use `.externalStorage`; default names localize dynamically at render time (D-029) |

## F3 OCR and field extraction

| ID | Feature | Status | v1 | Where | Notes |
|---|---|---|---|---|---|
| F3.1 | On-device OCR (zh-Hans, zh-Hant, en-US) | shipped | yes | `OCRService.recognize` | Vision `.accurate`, runs detached; language-neutral page separator (D-029) |
| F3.2 | Extract fields from OCR text | shipped | yes | `OCRService.swift` `HealthFieldExtractor` | Chinese labels in v1 (T-002, T-042 fixed empty-label bleed, full-width dates, doctor-advice guard); English report extraction deferred to Post-v1 (T-045, D-029) |
| F3.3 | Fill only empty fields | shipped | yes | `RecordDraft.swift` `DraftField.suggest` | OCR writes only to fields still at their default, including date and category (T-038, ARCHITECTURE.md §4) |
| F3.4 | Guess category from text | shipped | yes | `HealthFieldExtractor.category(in:)` | Keyword match; a chosen category is never overwritten |
| F3.5 | Mark OCR-filled fields "From OCR" | planned | yes | — | Origin is already tracked (`FieldOrigin.suggestedByOCR`); the marker UI is T-022 (D-014) |

## F4 Browse and search

| ID | Feature | Status | v1 | Where | Notes |
|---|---|---|---|---|---|
| F4.1 | Timeline grouped by month | shipped | yes | `RecordTimeline.monthSections(of:calendar:)` | Tested |
| F4.2 | Full-text search incl. OCR text | shipped | yes | `RecordTimeline.filter(_:matching:)` | In-memory filter, tested; perf check is T-018 |
| F4.3 | Filter by category / institution / date range | deferred | post | — | (T-016) |
| F4.4 | iPad layout (sidebar + detail) | planned | yes | — | `NavigationStack` only, no `NavigationSplitView` yet (T-012) |

## F5 View and share

| ID | Feature | Status | v1 | Where | Notes |
|---|---|---|---|---|---|
| F5.1 | Record detail | shipped | yes | `HealthRecordDetailView.swift` | |
| F5.2 | Attachment viewer | shipped | yes | `HealthRecordDetailView.swift` `AttachmentViewer` | |
| F5.3 | Share a record's original images via the share sheet | planned | yes | — | User-initiated only (non-negotiable 1, D-032, T-023) |
| F5.4 | Formatted PDF summary of a record | deferred | post | — | (T-036) |

## F6 Data safety and privacy

| ID | Feature | Status | v1 | Where | Notes |
|---|---|---|---|---|---|
| F6.1 | Local-only store, CloudKit off | shipped | yes | `GenkiStore.swift` `cloudKitDatabase: .none` | D-001 |
| F6.2 | Data unreadable while the device is locked | partial | yes | `Genki/Genki.entitlements`, `GenkiStore.swift` | `NSFileProtectionComplete` entitlement + startup store-file upgrade landed (D-012, D-036, T-021); awaiting physical-device `.complete` verification |
| F6.3 | Opt-in app lock (Face ID / passcode) and app-switcher cover | planned | yes | — | Off by default (D-013, T-024) |
| F6.4 | Full backup export and restore | shipped | yes | `BackupArchive.swift`, `BackupRestoreEngine.swift`, `EncryptedArchiveCodec.swift`, `StandardZipArchive.swift`, `BackupExportSheet.swift`, `BackupRestoreSheet.swift` | Encrypted `.genkibackup` (AEA scrypt, default) or plain `.zip` (`Compression`); SHA-256 verification; D-031 Q-1 conflict picker & Q-2 fail-closed/rescue; Home `...` menu + UTType open-in (T-014) |
| F6.5 | Schema versioning and migration | shipped | yes | `GenkiSchema.swift`, `GenkiStore.swift` | `GenkiSchemaV1` (1.0.0) + `GenkiSchemaMigrationPlan` with on-disk upgrade test (T-007) and recovery screen (T-041) |
| F6.6 | No health content in logs | shipped | yes | `scripts/check_guardrails.py` | Enforced statically in CI (non-negotiable 5, D-034) |

## F7 Integrations

| ID | Feature | Status | v1 | Where | Notes |
|---|---|---|---|---|---|
| F7.1 | Transfer types (`HealthRecordTransferRecord` and friends) | shipped | yes | `HealthRecordTransfer.swift`, `HealthRecordTransferMapper.swift` | Frozen v1 transfer types (`schemaVersion = 1`) with full clinical fields, attachment metadata, lossless `AttachmentKind` mapping, and deterministic ISO-8601 ms coding (D-018, D-032, D-036, T-014) |
| F7.2 | Sync/Health adapter scaffold | deferred | no | — | Removed in dc4b287 (T-025); a new boundary comes with T-034/T-035 |
| F7.3 | Personal iCloud sync | deferred | post | — | Private database only; needs a new decision (T-034) |
| F7.4 | Write to Apple Health / Medications | deferred | post | — | HealthKit clinical records are read-only (T-035) |

## F8 Platform and quality

| ID | Feature | Status | v1 | Where | Notes |
|---|---|---|---|---|---|
| F8.1 | iPhone + iPad, both first-class (iOS 26.0+) | partial | yes | `Genki.xcodeproj` | Deployment target 26.0 (D-033); iPad split layout is T-012 (D-008) |
| F8.2 | Localization: English source, Simplified Chinese translation | shipped | yes | `Genki/Localizable.xcstrings`, `Genki/InfoPlist.xcstrings` | `en` source + `zh-Hans`, verified by `check_i18n.py` (D-029, T-011) |
| F8.3 | Accessibility | partial | yes | row & form views | Labels and combined rows exist; full VoiceOver & AX5 audit after M4 redesign (T-017) |
| F8.4 | Unit tests (Swift Testing) | shipped | yes | `GenkiTests/` | Swift Testing suite including real Vision OCR on rendered text (T-001, T-004) |
| F8.5 | Quality gates: lint, CRAP, guardrails, docs sync, I18N, duplication, mutation | partial | yes | `.swiftlint.yml`, `scripts/` | Lint, CRAP, guardrails, docs sync, and I18N live; duplication (T-005) and mutation spike (T-006) pending (D-026, D-027, D-034) |
| F8.6 | CI on GitHub Actions | shipped | yes | `.github/workflows/ci.yml`, `scripts/ci_simulator.py` | Guardrails, docs sync, I18N, lint, build + test (warnings as errors), CRAP on `macos-26` (T-020, T-043) |
| F8.7 | Swift 6 language mode | shipped | yes | build settings | Fixed at the cause with `nonisolated` value types (T-019, D-016) |
| F8.8 | UI smoke test | planned | yes | — | One XCUITest flow (D-020, T-026) |
| F8.9 | Apache-2.0 license | shipped | yes | `LICENSE` | (T-027, D-017) |

## F9 Developer support

| ID | Feature | Status | v1 | Where | Notes |
|---|---|---|---|---|---|
| F9.1 | Demo data (DEBUG) | shipped | yes | `DemoDataSeeder.swift` | Locale-aware `en` and `zh-Hans` fictional records + two AI-generated images with C2PA provenance (D-030) |

## F10 Design and UX (M4)

| ID | Feature | Status | v1 | Where | Notes |
|---|---|---|---|---|---|
| F10.1 | Visual direction, chosen from 2–3 mockups | planned | yes | — | D-025 (T-028) |
| F10.2 | Design system: tokens and shared components | planned | yes | `Genki/DesignSystem/`, `docs/{en,zh-CN}/DESIGN.md` | (T-029) |
| F10.3 | Redesigned screens | planned | yes | — | Visual parity per screen (T-030) |
| F10.4 | First-launch onboarding | planned | yes | — | (T-031) |
