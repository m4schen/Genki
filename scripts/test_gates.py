#!/usr/bin/env python3
"""Unit tests for Genki's CI gate scripts (D-028, D-029, D-034, D-035)."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import check_docs_sync  # noqa: E402
import check_guardrails  # noqa: E402
import check_i18n  # noqa: E402


class CheckGuardrailsTests(unittest.TestCase):
    def _check_swift(self, content: str) -> list[str]:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "Sample.swift"
            path.write_text(content, encoding="utf-8")
            errors: list[str] = []
            original_root = check_guardrails.ROOT
            check_guardrails.ROOT = Path(tmp)
            try:
                check_guardrails.check_file(path, errors)
            finally:
                check_guardrails.ROOT = original_root
            return errors

    def test_rejects_unredacted_single_line_logger_interpolation(self) -> None:
        errors = self._check_swift('logger.error("Failed: \\(error)")\n')
        self.assertTrue(errors, "Expected unredacted single-line logger interpolation to fail")

    def test_rejects_unredacted_multiline_logger_interpolation(self) -> None:
        code = (
            "logger.info(\n"
            '    "Patient hospital: \\(record.hospitalName)"\n'
            ")\n"
        )
        errors = self._check_swift(code)
        self.assertTrue(errors, "Expected unredacted multi-line logger interpolation to fail")

    def test_rejects_public_privacy_and_nested_parentheses_interpolation(self) -> None:
        code = (
            'logger.warning("Record: \\(record.medicalRecordNumber, privacy: .public)")\n'
            'logger.debug("Count: \\(items.count(where: { $0 > 0 }))")\n'
        )
        errors = self._check_swift(code)
        self.assertEqual(len(errors), 2, f"Expected 2 errors, got: {errors}")

    def test_allows_private_and_sensitive_logger_interpolations(self) -> None:
        code = (
            'logger.error("Save failed: \\(error.localizedDescription, privacy: .private)")\n'
            'logger.info("ID: \\(record.recordID, privacy: .sensitive)")\n'
            'logger.notice("Store opened")\n'
        )
        errors = self._check_swift(code)
        self.assertEqual(errors, [])

    def test_rejects_unredacted_os_log(self) -> None:
        errors = self._check_swift('os_log("Hospital: %@", record.hospitalName)\n')
        self.assertTrue(errors, "Expected unredacted os_log to fail")

    def test_handles_nested_block_comments_and_multiline_strings(self) -> None:
        code = (
            "/* outer /* inner print(\"not code\") */ still comment print(\"nope\") */\n"
            'let note = """\n'
            'Quote " inside multiline string\n'
            '"""\n'
        )
        errors = self._check_swift(code)
        self.assertEqual(errors, [])

    def test_forbidden_suffixes_include_wal_shm_and_keys(self) -> None:
        for suffix in (".sqlite-wal", ".sqlite-shm", ".db-wal", ".key", ".der", ".pfx"):
            self.assertIn(suffix, check_guardrails.FORBIDDEN_FILE_SUFFIXES)


class CheckDocsSyncTests(unittest.TestCase):
    def test_rejects_same_filename_mirror_without_actual_cross_link(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            en_path = root / "docs" / "en" / "DECISIONS.md"
            zh_path = root / "docs" / "zh-CN" / "DECISIONS.md"
            en_path.parent.mkdir(parents=True)
            zh_path.parent.mkdir(parents=True)
            en_path.write_text("# Decisions\n\nMentions DECISIONS.md in prose only.\n\n## D-001 One\n", encoding="utf-8")
            zh_path.write_text("# 决策\n\n[English](../en/DECISIONS.md)\n\n## D-001 一\n", encoding="utf-8")

            errors: list[str] = []
            original_root = check_docs_sync.ROOT
            check_docs_sync.ROOT = root
            try:
                check_docs_sync.check_pair(en_path, zh_path, errors)
            finally:
                check_docs_sync.ROOT = original_root

            self.assertTrue(
                any("cross-link" in err for err in errors),
                f"Expected missing cross-link error, got: {errors}",
            )

    def test_extracts_ids_adjacent_to_cjk_characters(self) -> None:
        uc_ids = check_docs_sync.extract_ids("USE_CASES.md", "对应UC1流程和UC11引导")
        feat_ids = check_docs_sync.extract_ids("FEATURE_MAP.md", "覆盖F6.6门禁与F10.4功能")
        self.assertIsNotNone(uc_ids)
        self.assertIsNotNone(feat_ids)
        self.assertEqual(uc_ids[1], {"UC1", "UC11"})
        self.assertEqual(feat_ids[1], {"F6.6", "F10.4"})


class CheckI18NTests(unittest.TestCase):
    def test_rejects_format_specifier_mismatch_in_catalog(self) -> None:
        catalog_data = {
            "sourceLanguage": "en",
            "version": "1.0",
            "strings": {
                "Remove %@": {
                    "localizations": {
                        "zh-Hans": {
                            "stringUnit": {
                                "state": "translated",
                                "value": "移除",
                            }
                        }
                    }
                }
            },
        }
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "Localizable.xcstrings"
            path.write_text(json.dumps(catalog_data), encoding="utf-8")
            errors: list[str] = []
            original_root = check_i18n.ROOT
            check_i18n.ROOT = Path(tmp)
            try:
                check_i18n.check_catalog(path, errors)
            finally:
                check_i18n.ROOT = original_root

            self.assertTrue(
                any("specifier" in err.lower() or "placeholder" in err.lower() for err in errors),
                f"Expected format specifier mismatch error, got: {errors}",
            )

    def test_rejects_bare_title_string_in_non_view_suffix_swift_file(self) -> None:
        code = (
            "import SwiftUI\n"
            "private struct RecordSectionHeader: View {\n"
            "    private let title: String\n"
            "    var body: some View { Text(title) }\n"
            "}\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            app_dir = Path(tmp) / "Genki"
            app_dir.mkdir()
            (app_dir / "RecordFormSections.swift").write_text(code, encoding="utf-8")
            errors: list[str] = []
            original_root = check_i18n.ROOT
            check_i18n.ROOT = Path(tmp)
            try:
                check_i18n.check_swift_sources(errors)
            finally:
                check_i18n.ROOT = original_root

            self.assertTrue(
                any("title" in err for err in errors),
                f"Expected bare title String violation, got: {errors}",
            )

    def test_rejects_missing_usage_description_in_infoplist_catalog(self) -> None:
        pbx = (
            "developmentRegion = en;\n"
            "knownRegions = (en, \"zh-Hans\", Base);\n"
            "SWIFT_EMIT_LOC_STRINGS = YES;\n"
            "STRING_CATALOG_GENERATE_SYMBOLS = YES;\n"
            "INFOPLIST_KEY_NSCameraUsageDescription = \"Scan docs\";\n"
            "INFOPLIST_KEY_NSFaceIDUsageDescription = \"Unlock app\";\n"
        )
        info_catalog = {
            "sourceLanguage": "en",
            "version": "1.0",
            "strings": {
                "NSCameraUsageDescription": {
                    "localizations": {
                        "en": {"stringUnit": {"state": "translated", "value": "Scan docs"}},
                        "zh-Hans": {"stringUnit": {"state": "translated", "value": "扫描"}},
                    }
                }
            },
        }
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            pbx_path = root / "Genki.xcodeproj" / "project.pbxproj"
            pbx_path.parent.mkdir(parents=True)
            pbx_path.write_text(pbx, encoding="utf-8")
            info_path = root / "Genki" / "InfoPlist.xcstrings"
            info_path.parent.mkdir(parents=True)
            info_path.write_text(json.dumps(info_catalog), encoding="utf-8")

            errors: list[str] = []
            orig_root, orig_pbx = check_i18n.ROOT, check_i18n.PBXPROJ
            check_i18n.ROOT, check_i18n.PBXPROJ = root, pbx_path
            try:
                check_i18n.check_pbxproj(errors)
            finally:
                check_i18n.ROOT, check_i18n.PBXPROJ = orig_root, orig_pbx

            self.assertTrue(
                any("NSFaceIDUsageDescription" in err for err in errors),
                f"Expected missing NSFaceIDUsageDescription error, got: {errors}",
            )


if __name__ == "__main__":
    unittest.main()
