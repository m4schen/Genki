#!/usr/bin/env python3
"""Verify English and Simplified Chinese documentation mirrors stay in sync (D-028).

Checks:
1. Root bilingual pairs exist (README, CONTRIBUTING, PRIVACY, SECURITY).
2. `docs/en/` and `docs/zh-CN/` have an exact 1:1 set of Markdown files.
3. No legacy single-language copies remain at the root of `docs/`.
4. Every mirrored pair has matching H2 section counts, Mermaid block counts,
   actual resolved cross-language Markdown links, and valid relative links.
5. Domain ID sets match across mirrors (safe next to CJK characters):
   - DECISIONS.md: `## D-xxx` headings
   - USE_CASES.md: `UCx` identifiers
   - FEATURE_MAP.md: `Fx.y` identifiers
6. When `--diff-base <ref>` is passed (CI on PRs), editing one side of a
   mirrored pair requires updating its counterpart in the same diff.
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

ROOT_PAIRS: list[tuple[str, str]] = [
    ("README.md", "README.zh-CN.md"),
    ("CONTRIBUTING.md", "CONTRIBUTING.zh-CN.md"),
    ("PRIVACY.md", "PRIVACY.zh-CN.md"),
    ("SECURITY.md", "SECURITY.zh-CN.md"),
]

LEGACY_DOCS_ROOT_FILES = {
    "USE_CASES.md",
    "ARCHITECTURE.md",
    "FEATURE_MAP.md",
    "DECISIONS.md",
    "DESIGN.md",
}

MARKDOWN_LINK = re.compile(r"!?\[[^\]]*\]\(([^)]+)\)")
CODE_FENCE = re.compile(r"```.*?```", re.DOTALL)


def strip_code_blocks(text: str) -> str:
    return CODE_FENCE.sub("", text)


def h2_count(text: str) -> int:
    clean = strip_code_blocks(text)
    return sum(1 for line in clean.splitlines() if line.startswith("## "))


def mermaid_count(text: str) -> int:
    return len(re.findall(r"^```mermaid\s*$", text, re.MULTILINE))


def extract_ids(filename: str, text: str) -> tuple[str, set[str]] | None:
    clean = strip_code_blocks(text)
    if filename == "DECISIONS.md":
        return ("decision IDs", set(re.findall(r"^## (D-\d{3})(?![0-9])", clean, re.MULTILINE)))
    if filename == "USE_CASES.md":
        return ("use-case IDs", set(re.findall(r"(?<![A-Za-z0-9_])(UC\d+)(?![A-Za-z0-9_])", clean)))
    if filename == "FEATURE_MAP.md":
        return ("feature IDs", set(re.findall(r"(?<![A-Za-z0-9_])(F\d+\.\d+)(?![A-Za-z0-9_])", clean)))
    return None


def resolved_local_links(path: Path, text: str, errors: list[str]) -> set[Path]:
    """Validate relative links and return all resolved local link targets."""
    clean = strip_code_blocks(text)
    targets: set[Path] = set()
    for match in MARKDOWN_LINK.finditer(clean):
        target = match.group(1).strip()
        if not target or target.startswith(("http://", "https://", "mailto:", "#")):
            continue
        file_part = target.split("#", 1)[0]
        if not file_part:
            continue
        resolved = (path.parent / file_part).resolve()
        if not resolved.exists():
            rel = path.relative_to(ROOT)
            errors.append(f"{rel}: broken relative link `{target}`")
        else:
            targets.add(resolved)
    return targets


def collect_pairs(errors: list[str]) -> list[tuple[Path, Path]]:
    pairs: list[tuple[Path, Path]] = []

    for en_rel, zh_rel in ROOT_PAIRS:
        en_path = ROOT / en_rel
        zh_path = ROOT / zh_rel
        if not en_path.exists():
            errors.append(f"Missing English doc: {en_rel}")
        if not zh_path.exists():
            errors.append(f"Missing Chinese mirror: {zh_rel}")
        if en_path.exists() and zh_path.exists():
            pairs.append((en_path, zh_path))

    docs_dir = ROOT / "docs"
    for legacy in sorted(LEGACY_DOCS_ROOT_FILES):
        if (docs_dir / legacy).exists():
            errors.append(
                f"Legacy unmirrored file `docs/{legacy}` exists; keep only `docs/en/{legacy}` and `docs/zh-CN/{legacy}`."
            )

    en_dir = docs_dir / "en"
    zh_dir = docs_dir / "zh-CN"
    en_files = {p.relative_to(en_dir) for p in en_dir.rglob("*.md")} if en_dir.exists() else set()
    zh_files = {p.relative_to(zh_dir) for p in zh_dir.rglob("*.md")} if zh_dir.exists() else set()

    if not en_files:
        errors.append("No Markdown files found under docs/en/")
    for missing in sorted(en_files - zh_files):
        errors.append(f"Missing Chinese mirror: docs/zh-CN/{missing}")
    for missing in sorted(zh_files - en_files):
        errors.append(f"Missing English mirror: docs/en/{missing}")

    for rel in sorted(en_files & zh_files):
        pairs.append((en_dir / rel, zh_dir / rel))

    return pairs


def check_pair(en_path: Path, zh_path: Path, errors: list[str]) -> None:
    en_text = en_path.read_text(encoding="utf-8")
    zh_text = zh_path.read_text(encoding="utf-8")
    en_rel = en_path.relative_to(ROOT)
    zh_rel = zh_path.relative_to(ROOT)

    if not en_text.strip():
        errors.append(f"{en_rel}: file is empty")
    if not zh_text.strip():
        errors.append(f"{zh_rel}: file is empty")

    en_targets = resolved_local_links(en_path, en_text, errors)
    zh_targets = resolved_local_links(zh_path, zh_text, errors)

    if zh_path.resolve() not in en_targets:
        errors.append(f"{en_rel}: missing Markdown cross-link resolving to `{zh_rel}`")
    if en_path.resolve() not in zh_targets:
        errors.append(f"{zh_rel}: missing Markdown cross-link resolving to `{en_rel}`")

    en_h2, zh_h2 = h2_count(en_text), h2_count(zh_text)
    if en_h2 != zh_h2:
        errors.append(f"{en_rel} vs {zh_rel}: H2 heading count mismatch ({en_h2} vs {zh_h2})")

    en_m, zh_m = mermaid_count(en_text), mermaid_count(zh_text)
    if en_m != zh_m:
        errors.append(f"{en_rel} vs {zh_rel}: Mermaid diagram count mismatch ({en_m} vs {zh_m})")

    en_ids = extract_ids(en_path.name, en_text)
    zh_ids = extract_ids(zh_path.name, zh_text)
    if en_ids and zh_ids and en_ids[1] != zh_ids[1]:
        label = en_ids[0]
        only_en = sorted(en_ids[1] - zh_ids[1])
        only_zh = sorted(zh_ids[1] - en_ids[1])
        errors.append(
            f"{en_rel} vs {zh_rel}: {label} mismatch (only in EN: {only_en}, only in ZH: {only_zh})"
        )


def check_diff_sync(base_ref: str, pairs: list[tuple[Path, Path]], errors: list[str]) -> None:
    result = subprocess.run(
        ["git", "diff", "--name-only", f"{base_ref}...HEAD"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        errors.append(f"git diff against `{base_ref}` failed: {result.stderr.strip()}")
        return

    changed = {line.strip() for line in result.stdout.splitlines() if line.strip()}
    for en_path, zh_path in pairs:
        en_rel = en_path.relative_to(ROOT).as_posix()
        zh_rel = zh_path.relative_to(ROOT).as_posix()
        if (en_rel in changed) != (zh_rel in changed):
            errors.append(
                f"Bilingual drift in PR diff: `{en_rel}` and `{zh_rel}` must be updated together."
            )


def main() -> int:
    parser = argparse.ArgumentParser(description="Check English/Chinese documentation mirrors.")
    parser.add_argument(
        "--diff-base",
        help="Optional git ref (e.g. origin/main) to ensure PRs update both sides of modified pairs.",
    )
    args = parser.parse_args()

    errors: list[str] = []
    pairs = collect_pairs(errors)

    for en_path, zh_path in pairs:
        check_pair(en_path, zh_path, errors)

    docs_hub = ROOT / "docs" / "README.md"
    if docs_hub.exists():
        resolved_local_links(docs_hub, docs_hub.read_text(encoding="utf-8"), errors)
    else:
        errors.append("Missing docs/README.md hub")

    if args.diff_base:
        check_diff_sync(args.diff_base, pairs, errors)

    if errors:
        print(f"Docs sync check FAILED ({len(errors)} issue(s)):")
        for err in errors:
            print(f"  - {err}")
        return 1

    print(f"Docs sync check PASSED ({len(pairs)} bilingual pairs verified).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
