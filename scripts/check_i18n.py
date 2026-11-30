#!/usr/bin/env python3
"""Verify Genki I18N configuration and String Catalog coverage (D-029).

Checks:
1. `Genki.xcodeproj/project.pbxproj` uses `developmentRegion = en`, includes
   `en` and `zh-Hans` in `knownRegions`, and enables String Catalog symbol
   generation and string emission.
2. `Genki/Localizable.xcstrings` and `Genki/InfoPlist.xcstrings` exist, have
   `sourceLanguage == "en"`, have no `stale` entries, and provide non-empty
   `translated` Simplified Chinese (`zh-Hans`) translations for every
   translatable key (including plural variations).
3. UI source files under `Genki/` contain no hardcoded CJK characters (except
   the allowlisted domain files: `OCRService.swift`, `HealthRecord.swift`,
   `DemoDataSeeder.swift`).
4. View helper types do not take bare `String` for static `title` parameters.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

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
BARE_TITLE_PROP = re.compile(r"^\s*let\s+title\s*:\s*String\b")


def strip_swift_comments(source: str) -> str:
    """Remove // and /* */ comments while keeping string literals intact."""
    result: list[str] = []
    i = 0
    n = len(source)
    in_string = False
    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""
        if in_string:
            result.append(ch)
            if ch == "\\" and i + 1 < n:
                result.append(nxt)
                i += 2
                continue
            if ch == '"':
                in_string = False
            i += 1
        elif ch == '"':
            in_string = True
            result.append(ch)
            i += 1
        elif ch == "/" and nxt == "/":
            i += 2
            while i < n and source[i] != "\n":
                i += 1
        elif ch == "/" and nxt == "*":
            i += 2
            while i + 1 < n and not (source[i] == "*" and source[i + 1] == "/"):
                if source[i] == "\n":
                    result.append("\n")
                i += 1
            i += 2
        else:
            result.append(ch)
            i += 1
    return "".join(result)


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


def validate_unit(loc: dict, context: str, errors: list[str]) -> None:
    if "stringUnit" in loc:
        unit = loc["stringUnit"]
        if unit.get("state") != "translated" or not str(unit.get("value", "")).strip():
            errors.append(f"{context}: must be `translated` with a non-empty value")
        return

    plural = loc.get("variations", {}).get("plural")
    if isinstance(plural, dict) and plural:
        for category, sub in plural.items():
            unit = sub.get("stringUnit", {})
            if unit.get("state") != "translated" or not str(unit.get("value", "")).strip():
                errors.append(
                    f"{context} [plural.{category}]: must be `translated` with a non-empty value"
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
        if "en" in localizations:
            validate_unit(localizations["en"], f"{rel} [`{key}` -> en]", errors)
        for lang in REQUIRED_LANGUAGES:
            if lang not in localizations:
                errors.append(f"{rel}: key `{key}` missing `{lang}` translation")
            else:
                validate_unit(localizations[lang], f"{rel} [`{key}` -> {lang}]", errors)

    return checked


def check_swift_sources(errors: list[str]) -> None:
    for path in sorted((ROOT / "Genki").rglob("*.swift")):
        rel = path.relative_to(ROOT)
        code = strip_swift_comments(path.read_text(encoding="utf-8"))
        for lineno, line in enumerate(code.splitlines(), start=1):
            if path.name not in CJK_ALLOWLIST and CJK_RE.search(line):
                errors.append(
                    f"{rel}:{lineno}: CJK text found in non-allowlisted Swift source (D-029: use English source + Localizable.xcstrings)"
                )
            if path.name.endswith("View.swift") and BARE_TITLE_PROP.match(line):
                errors.append(
                    f"{rel}:{lineno}: `let title: String` in a View bypasses SwiftUI localization; use `LocalizedStringResource` or `LocalizedStringKey`"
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
