#!/usr/bin/env python3
"""Static privacy, network, and logging guardrails for Genki (D-034).

Enforces non-negotiables 1, 2, 5 and Swift type discipline under `Genki/`:
- No CloudKit or HealthKit imports (v1 boundary, non-negotiable 2)
- No networking APIs (URLSession, URLRequest, NWConnection, etc.; non-negotiable 1)
- No `print`, `debugPrint`, `dump`, or `NSLog` (non-negotiable 5)
- Any `Logger` interpolation must mark values `privacy: .private` (non-negotiable 5)
- `GenkiStore.swift` keeps `cloudKitDatabase: .none` (D-001)
- No `try!` in app sources (`AGENTS.md` Type System Discipline)
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP_DIR = ROOT / "Genki"

FORBIDDEN_PATTERNS: list[tuple[re.Pattern[str], str]] = [
    (re.compile(r"^\s*import\s+CloudKit\b"), "CloudKit is forbidden in v1 (non-negotiable 2)"),
    (re.compile(r"^\s*import\s+HealthKit\b"), "HealthKit is forbidden in v1 (non-negotiable 2)"),
    (re.compile(r"\bURLSession\b"), "Network calls via URLSession are forbidden (non-negotiable 1)"),
    (re.compile(r"\bURLRequest\b"), "Network requests via URLRequest are forbidden (non-negotiable 1)"),
    (re.compile(r"\bNWConnection\b"), "Network sockets via NWConnection are forbidden (non-negotiable 1)"),
    (re.compile(r"\bCFNetwork\b"), "CFNetwork is forbidden (non-negotiable 1)"),
    (re.compile(r"(?<![.\w])(?:print|debugPrint|dump|NSLog)\s*\("), "Console printing is forbidden in Genki/ (non-negotiable 5)"),
    (re.compile(r"\btry!"), "`try!` is forbidden outside tests and previews (AGENTS.md)"),
]

LOGGER_CALL_RE = re.compile(
    r"\.\s*(?:log|trace|debug|info|notice|warning|error|critical|fault)\s*\(([^)]*)\)"
)
INTERPOLATION_RE = re.compile(r"\\\(([^)]*)\)")


def strip_swift_comments(source: str) -> str:
    """Remove // and /* */ comments while preserving line numbers."""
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


def check_file(path: Path, errors: list[str]) -> None:
    rel = path.relative_to(ROOT)
    code = strip_swift_comments(path.read_text(encoding="utf-8"))
    for lineno, line in enumerate(code.splitlines(), start=1):
        for pattern, message in FORBIDDEN_PATTERNS:
            if pattern.search(line):
                errors.append(f"{rel}:{lineno}: {message}")

        for log_match in LOGGER_CALL_RE.finditer(line):
            body = log_match.group(1)
            for interp in INTERPOLATION_RE.finditer(body):
                if "privacy:" not in interp.group(1) or ".private" not in interp.group(1):
                    errors.append(
                        f"{rel}:{lineno}: Logger interpolation `{interp.group(0)}` must specify `privacy: .private` (non-negotiable 5)"
                    )


def main() -> int:
    errors: list[str] = []
    swift_files = sorted(APP_DIR.rglob("*.swift"))
    for path in swift_files:
        check_file(path, errors)

    store_file = APP_DIR / "GenkiStore.swift"
    if not store_file.exists():
        errors.append("Genki/GenkiStore.swift is missing")
    else:
        store_code = strip_swift_comments(store_file.read_text(encoding="utf-8"))
        if "cloudKitDatabase: .none" not in store_code:
            errors.append("Genki/GenkiStore.swift: must keep `cloudKitDatabase: .none` (D-001)")

    if errors:
        print(f"Guardrails check FAILED ({len(errors)} issue(s)):")
        for err in errors:
            print(f"  - {err}")
        return 1

    print(f"Guardrails check PASSED ({len(swift_files)} Swift files verified).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
