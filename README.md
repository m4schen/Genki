# Genki

English | [简体中文](README.zh-CN.md)

Genki is a patient-owned personal health archive for iPhone and iPad. It brings visit records, checkup reports, lab/exam results, and medical images from different hospitals into one private place on your device.

All data stays on the device in a local SwiftData store. Genki never uploads records, images, or OCR text to any server, includes no third-party SDKs or analytics, and does not enable CloudKit or HealthKit in v1.

## Current features

- Record visits, checkups, tests, and other health documents
- Save hospital/clinic name, date, department, doctor, record number, diagnosis or conclusion, examination/lab results, medications, doctor's advice, follow-up date, and personal notes
- Scan paper documents with VisionKit's system document scanner
- Import report photos and medical images (chest X-rays, fundus photos, etc.) from Photos
- Run on-device OCR with Apple Vision (`zh-Hans`, `zh-Hant`, `en-US`)
- Search across hospitals, diagnoses, results, medications, and raw OCR text
- Confirm before deleting records; OCR only fills untouched default fields and never overwrites user input
- Bilingual English and Simplified Chinese interface (`en` source + `zh-Hans` localization)
- Locale-aware fictional demo records on first launch in DEBUG builds
- Versioned, store-independent transfer types ready for upcoming encrypted backup and restore

Demo records are entirely fictional. The included chest X-ray and fundus images are AI-generated illustrations carrying C2PA provenance metadata; they do not represent any real patient and must not be used for medical decisions.

## Requirements

- macOS with Xcode 26.5 or later
- iOS / iPadOS 26.0 or later simulator or device

## Getting started

1. Open `Genki.xcodeproj` in Xcode.
2. Select an iPhone or iPad simulator (or a connected device).
3. Choose **Product > Run**.

The document scanner requires a physical device camera and is unavailable in the simulator. Photo import and manual entry work in the simulator.

## Documentation

Start at [docs/README.md](docs/README.md) ([English docs](docs/en/README.md) · [中文文档](docs/zh-CN/README.md)).

- Privacy Policy: [PRIVACY.md](PRIVACY.md) ([中文](PRIVACY.zh-CN.md))
- Contributing: [CONTRIBUTING.md](CONTRIBUTING.md) ([中文](CONTRIBUTING.zh-CN.md))
- Security Policy: [SECURITY.md](SECURITY.md) ([中文](SECURITY.zh-CN.md))

## Privacy & medical notice

Genki is under active development toward v1. OCR results may contain errors—always verify important medical information against original reports. Genki does not interpret results, diagnose conditions, or provide medical advice.

**Never upload real patient names, medical record numbers, hospital report images, or other sensitive health information** in issues, pull requests, or discussions.

## License

Licensed under the Apache License 2.0. See [LICENSE](LICENSE).
