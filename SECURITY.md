# Security Policy

English | [简体中文](SECURITY.zh-CN.md)

## Scope

Genki stores sensitive personal health records locally on iOS and iPadOS devices. Security issues we care most about include:

- Unintended data exfiltration or network activity
- Sensitive health content leaking into logs, crash reports, pasteboard, snapshots, or uncleaned temporary files
- Weaknesses in backup encryption, key derivation, archive verification, or restore validation
- Bypasses of the opt-in app lock or file-protection boundaries

## Reporting a vulnerability

**Please do not report security vulnerabilities in public GitHub issues.**

1. Use GitHub's **Private Vulnerability Reporting** ("Report a vulnerability" under the repository's **Security** tab) whenever available.
2. Include clear reproduction steps, affected versions/commits, and potential impact.
3. **Never attach real patient records, real medical images, or personally identifiable health data**—use synthetic/fictional fixtures only.

We aim to acknowledge reports promptly and coordinate a fix before public disclosure.
