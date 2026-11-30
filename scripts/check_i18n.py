#!/usr/bin/env python3
"""Verify Genki I18N configuration and String Catalog coverage (D-029).

Checks:
1. `Genki.xcodeproj/project.pbxproj` uses `developmentRegion = en`, includes
   `en` and `zh-Hans` in `knownRegions`, enables `SWIFT_EMIT_LOC_STRINGS = YES`
   and `STRING_CATALOG_GENERATE_SYMBOLS = YES`, and every
   `INFOPLIST_KEY_NS*UsageDescription` key is translated in `InfoPlist.xcstrings`.
2. `Genki/Localizable.xcstrings` and `Genki/InfoPlist.xcstrings` exist, have
   `sourceLanguage == "en"`, have no `stale` entries, provide non-empty
   `translated` Simplified Chinese (`zh-Hans`) translations for every
   translatable key (including plural variations), and preserve format
   specifiers (`%@`, `%lld`, etc.) between source and translation.
3. UI source files under `Genki/` contain no hardcoded CJK characters (except
   the allowlisted domain files: `OCRService.swift`, `HealthRecord.swift`,
   `DemoDataSeeder.swift`).
4. Any `struct ...: View` under `Genki/` does not declare a bare `title: String`
   property (which bypasses SwiftUI localization).
"""

from __future__ import annotations

import json
import re
import sys
from collections import Counter
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

from check_guardrails import strip_swift_comments  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
PBXPROJ = ROOT / "Genki.xcodeproj" / "project.pbxproj"
CATALOGS = [
    ROOT / "Genki" / "Localizable.xcstrings",
    ROOT / "Genki" / "InfoPlist.xcstrings",
]
REQUIRED_LANGUAGES = ("zh-Hans",)

# Files allowed to contain CJK text: Chinese OCR regexes, legacy Chinese
# category migration mapping, and DEBUG-only bilingual demo seed data.
CJK_ALLOWLIST = {
    "OCRService.swift",
    "HealthRecord.swift",
    "DemoDataSeeder.swift",
}

CJK_RE = re.compile(r"[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]")
VIEW_STRUCT_RE = re.compile(r"^\s*(?:(?:private|fileprivate|internal|public)\s+)?struct\s+\w+\s*:\s*[^{]*\bView\b[^{]*\{")
BARE_TITLE_PROP = re.compile(r"^\s*(?:(?:private|fileprivate|internal|public)\s+)?(?:let|var)\s+title\s*:\s*String\b")
FORMAT_SPEC_RE = re.compile(r"%(?:\d+\$)?(?:ll|l)?[@dDuUxXoOfeEgGcCsSpaA]")
INFOPLIST_USAGE_RE = re.compile(r"\bINFOPLIST_KEY_(NS[A-Za-z0-9]+UsageDescription)\s*=")


def format_specifiers(text: str) -> Counter[str]:
    """Return multiset of normalized format specifiers (ignoring positional index)."""
    cleaned = text.replace("%%", "")
    normalized = [re.sub(r"^%\d+\$", "%", m.group(0)) for m in FORMAT_SPEC_RE.finditer(cleaned)]
    return Counter(normalized)


def check_pbxproj(errors: list[str]) -> None:
    text = PBXPROJ.read_text(encoding="utf-8")
    if "developmentRegion = en;" not in text:
        errors.append("project.pbxproj: expected `developmentRegion = en;` (D-029)")
    regions_match = re.search(r"knownRegions\s*=\s*\((.*?)\);", text, re.DOTALL)
    if not regions_match:
        errors.append("project.pbxproj: missing `knownRegions`")
    else:
        regions = regions_match.group(1)
        for lang in ("en", "zh-Hans"):
            if lang not in regions:
                errors.append(f"project.pbxproj: `knownRegions` missing `{lang}`")
    if "SWIFT_EMIT_LOC_STRINGS = YES;" not in text:
        errors.append("project.pbxproj: `SWIFT_EMIT_LOC_STRINGS = YES;` is required")
    if "STRING_CATALOG_GENERATE_SYMBOLS = YES;" not in text:
        errors.append("project.pbxproj: `STRING_CATALOG_GENERATE_SYMBOLS = YES;` is required")

    usage_keys = sorted(set(INFOPLIST_USAGE_RE.findall(text)))
    infoplist_catalog = ROOT / "Genki" / "InfoPlist.xcstrings"
    if usage_keys and infoplist_catalog.exists():
        strings = json.loads(infoplist_catalog.read_text(encoding="utf-8")).get("strings", {})
        for key in usage_keys:
            if key not in strings:
                errors.append(
                    f"Genki/InfoPlist.xcstrings: missing localization entry for `{key}` declared in project.pbxproj"
                )


def validate_unit(loc: dict, expected_specs: Counter[str], context: str, errors: list[str]) -> None:
    if "stringUnit" in loc:
        unit = loc["stringUnit"]
        value = str(unit.get("value", ""))
        if unit.get("state") != "translated" or not value.strip():
            errors.append(f"{context}: must be `translated` with a non-empty value")
            return
        actual_specs = format_specifiers(value)
        if actual_specs != expected_specs:
            errors.append(
                f"{context}: format specifier mismatch (expected {dict(expected_specs)}, got {dict(actual_specs)})"
            )
        return

    plural = loc.get("variations", {}).get("plural")
    if isinstance(plural, dict) and plural:
        for category, sub in plural.items():
            unit = sub.get("stringUnit", {})
            value = str(unit.get("value", ""))
            if unit.get("state") != "translated" or not value.strip():
                errors.append(
                    f"{context} [plural.{category}]: must be `translated` with a non-empty value"
                )
                continue
            actual_specs = format_specifiers(value)
            if actual_specs != expected_specs:
                errors.append(
                    f"{context} [plural.{category}]: format specifier mismatch (expected {dict(expected_specs)}, got {dict(actual_specs)})"
                )
        return

    errors.append(f"{context}: missing `stringUnit` or `variations.plural`")


def check_catalog(path: Path, errors: list[str]) -> int:
    rel = path.relative_to(ROOT)
    if not path.exists():
        errors.append(f"Missing String Catalog: {rel}")
        return 0

    data = json.loads(path.read_text(encoding="utf-8"))
    if data.get("sourceLanguage") != "en":
        errors.append(f"{rel}: `sourceLanguage` must be `en`, got `{data.get('sourceLanguage')}`")

    strings = data.get("strings", {})
    if not strings:
        errors.append(f"{rel}: contains no string entries")
        return 0

    checked = 0
    for key, entry in sorted(strings.items()):
        if entry.get("extractionState") == "stale":
            errors.append(f"{rel}: stale unused key `{key}`")
            continue
        if entry.get("shouldTranslate") is False:
            continue

        checked += 1
        localizations = entry.get("localizations", {})
        en_loc = localizations.get("en")
        if isinstance(en_loc, dict) and "stringUnit" in en_loc:
            expected_specs = format_specifiers(str(en_loc["stringUnit"].get("value", "")))
        else:
            expected_specs = format_specifiers(key)

        if "en" in localizations:
            validate_unit(localizations["en"], expected_specs, f"{rel} [`{key}` -> en]", errors)
        for lang in REQUIRED_LANGUAGES:
            if lang not in localizations:
                errors.append(f"{rel}: key `{key}` missing `{lang}` translation")
            else:
                validate_unit(localizations[lang], expected_specs, f"{rel} [`{key}` -> {lang}]", errors)

    return checked


def view_line_numbers(lines: list[str]) -> set[int]:
    """Return 1-based line numbers inside any `struct ...: View { ... }` body."""
    in_view: set[int] = set()
    for start, line in enumerate(lines, start=1):
        if not VIEW_STRUCT_RE.match(line):
            continue
        depth = 0
        for end in range(start, len(lines) + 1):
            depth += lines[end - 1].count("{") - lines[end - 1].count("}")
            in_view.add(end)
            if depth <= 0:
                break
    return in_view


def check_swift_sources(errors: list[str]) -> None:
    for path in sorted((ROOT / "Genki").rglob("*.swift")):
        rel = path.relative_to(ROOT)
        code = strip_swift_comments(path.read_text(encoding="utf-8"))
        lines = code.splitlines()
        in_view = view_line_numbers(lines)
        for lineno, line in enumerate(lines, start=1):
            if path.name not in CJK_ALLOWLIST and CJK_RE.search(line):
                errors.append(
                    f"{rel}:{lineno}: CJK text found in non-allowlisted Swift source (D-029: use English source + Localizable.xcstrings)"
                )
            if lineno in in_view and BARE_TITLE_PROP.match(line):
                errors.append(
                    f"{rel}:{lineno}: bare `title: String` inside a View bypasses SwiftUI localization; use `LocalizedStringResource` or `LocalizedStringKey`"
                )


def main() -> int:
    errors: list[str] = []
    check_pbxproj(errors)
    total_keys = sum(check_catalog(path, errors) for path in CATALOGS)
    check_swift_sources(errors)

    if errors:
        print(f"I18N check FAILED ({len(errors)} issue(s)):")
        for err in errors:
            print(f"  - {err}")
        return 1

    print(
        f"I18N check PASSED ({len(CATALOGS)} catalogs, {total_keys} translatable keys verified for en + zh-Hans)."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
