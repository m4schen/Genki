# Privacy Policy

English | [简体中文](PRIVACY.zh-CN.md)

Last updated: 2026-11-30

Genki is designed so that your personal health records belong solely to you and stay on your device.

## Data collection

**Genki collects no data.**

- Genki has no user accounts and operates no backend servers.
- Genki does not collect, transmit, sell, or share any personal information, health records, medical images, OCR text, device identifiers, diagnostics, or usage analytics.
- Genki includes no third-party analytics, advertising, or crash-reporting SDKs.
- App Store Privacy Label: **Data Not Collected**.

## Local storage and on-device processing

- All health records, attachments, and OCR text you enter or import are stored locally on your iPhone or iPad using Apple's SwiftData framework (`cloudKitDatabase: .none`).
- Optical Character Recognition (OCR) runs entirely on your device via Apple Vision. Images and extracted text never leave your device for recognition.
- In v1, Genki does not enable iCloud / CloudKit sync and does not read from or write to Apple Health / HealthKit.

## Permissions

Genki requests system permissions only when you use a feature that requires them:

- **Camera (`NSCameraUsageDescription`):** Used only when you scan paper medical documents with the system document scanner. Scanned images remain on your device.
- **Photo Library (system Photos picker):** Uses iOS's privacy-preserving system picker so Genki only receives the specific photos you choose to import.
- **Face ID (`NSFaceIDUsageDescription`, planned for v1 opt-in app lock):** Used locally by iOS to unlock the app if you turn on the optional app lock. Biometric data is handled exclusively by the operating system and is never accessible to Genki.

## User-initiated export and sharing

Your health data leaves Genki **only** when you explicitly choose to export a backup or share an attachment through iOS system sheets (such as Files or the system share sheet). Once exported or shared, those copies are governed by the destination or service you chose.

## Deleting your data

You can delete individual records at any time inside Genki (with confirmation). Deleting the Genki app from your device removes its local database and stored attachments. Remember to export a backup first if you want to keep a copy.

## Medical disclaimer

Genki is a personal archive tool. It does not interpret test results, diagnose conditions, or recommend treatment. Always verify OCR-extracted fields against your original hospital documents and consult qualified healthcare professionals for medical advice.

## Contact

Because Genki is an open-source project without user accounts, privacy questions can be raised through the repository's public issue tracker—**never include real personal health records or identifying patient details in public issues**. For security-sensitive reports, see [SECURITY.md](SECURITY.md).
