#!/usr/bin/env python3
"""Static privacy, network, logging, and file-hygiene guardrails for Genki (D-034, D-035).

Enforces non-negotiables 1, 2, 4, 5, D-021, and Swift type discipline:
- No CloudKit or HealthKit imports under `Genki/` (v1 boundary, non-negotiable 2)
- No networking APIs under `Genki/` (URLSession, URLRequest, NWConnection, etc.; non-negotiable 1)
- No `print`, `debugPrint`, `dump`, or `NSLog` under `Genki/` (non-negotiable 5)
- Any `Logger` interpolation under `Genki/` must mark values `privacy: .private` or `.sensitive`
  and never `.public` / `.auto` (non-negotiable 5), across single-line and multi-line calls
- Any `os_log` call with format specifiers must explicitly mark them `%{private}`
- `GenkiStore.swift` keeps `cloudKitDatabase: .none` (D-001)
- No `try!` in app sources (`AGENTS.md` Type System Discipline)
- No signing material, secrets, or raw database files checked into the repository (D-021, non-negotiable 4)
"""

from __future__ import annotations

import re
import subprocess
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

FORBIDDEN_FILE_SUFFIXES: dict[str, str] = {
    ".p12": "Signing certificate/key must never be committed (D-021)",
    ".pfx": "Signing certificate/key must never be committed (D-021)",
    ".cer": "Signing certificate must never be committed (D-021)",
    ".der": "Certificate/key file must never be committed (D-021)",
    ".pem": "Private key/certificate must never be committed (D-021)",
    ".key": "Private key file must never be committed (D-021)",
    ".p8": "App Store Connect / APNs key must never be committed (D-021)",
    ".mobileprovision": "Provisioning profile must never be committed (D-021)",
    ".jks": "Keystore file must never be committed (D-021)",
    ".keystore": "Keystore file must never be committed (D-021)",
    ".sqlite": "Raw database file must never be committed (non-negotiable 4)",
    ".sqlite-wal": "SQLite WAL file must never be committed (non-negotiable 4)",
    ".sqlite-shm": "SQLite SHM file must never be committed (non-negotiable 4)",
    ".sqlite3": "Raw database file must never be committed (non-negotiable 4)",
    ".sqlite3-wal": "SQLite WAL file must never be committed (non-negotiable 4)",
    ".sqlite3-shm": "SQLite SHM file must never be committed (non-negotiable 4)",
    ".store": "SwiftData store file must never be committed (non-negotiable 4)",
    ".store-shm": "SwiftData store file must never be committed (non-negotiable 4)",
    ".store-wal": "SwiftData store file must never be committed (non-negotiable 4)",
    ".db": "Raw database file must never be committed (non-negotiable 4)",
    ".db-wal": "Database WAL file must never be committed (non-negotiable 4)",
    ".db-shm": "Database SHM file must never be committed (non-negotiable 4)",
}

LOGGER_CALL_START_RE = re.compile(
    r"\.\s*(?:log|trace|debug|info|notice|warning|error|critical|fault)\s*\("
)
OS_LOG_START_RE = re.compile(r"(?<![.\w])os_log\s*\(")
OS_LOG_SPEC_RE = re.compile(r"%(?:\{([^}]+)\})?(?:\d+\$)?(?:ll|l)?[@sdifuxXoO]")
PRIVACY_ALLOWED_RE = re.compile(r"\bprivacy\s*:\s*\.(?:private|sensitive)\b")
PRIVACY_FORBIDDEN_RE = re.compile(r"\bprivacy\s*:\s*\.(?:public|auto)\b")


def strip_swift_comments(source: str) -> str:
    """Remove // and nested /* /* ... */ */ comments while preserving line numbers and strings."""
    result: list[str] = []
    i = 0
    n = len(source)
    in_string = False
    in_multiline_string = False
    block_depth = 0

    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""

        if block_depth > 0:
            if ch == "/" and nxt == "*":
                block_depth += 1
                i += 2
            elif ch == "*" and nxt == "/":
                block_depth -= 1
                i += 2
            else:
                if ch == "\n":
                    result.append("\n")
                i += 1
        elif in_multiline_string:
            if source[i : i + 3] == '"""':
                result.append('"""')
                in_multiline_string = False
                i += 3
            elif ch == "\\" and i + 1 < n:
                result.append(ch)
                result.append(nxt)
                i += 2
            else:
                result.append(ch)
                i += 1
        elif in_string:
            result.append(ch)
            if ch == "\\" and i + 1 < n:
                result.append(nxt)
                i += 2
                continue
            if ch == '"':
                in_string = False
            i += 1
        elif source[i : i + 3] == '"""':
            result.append('"""')
            in_multiline_string = True
            i += 3
        elif ch == '"':
            in_string = True
            result.append(ch)
            i += 1
        elif ch == "/" and nxt == "/":
            i += 2
            while i < n and source[i] != "\n":
                i += 1
        elif ch == "/" and nxt == "*":
            block_depth = 1
            i += 2
        else:
            result.append(ch)
            i += 1

    return "".join(result)


def scan_balanced_parens(text: str, open_index: int) -> int:
    """Return index of matching ')' for '(' at open_index, or len(text) if unclosed."""
    depth = 0
    i = open_index
    n = len(text)
    in_string = False
    in_multiline = False

    while i < n:
        ch = text[i]
        if in_multiline:
            if text[i : i + 3] == '"""':
                in_multiline = False
                i += 3
            elif ch == "\\" and i + 1 < n:
                i += 2
            else:
                i += 1
        elif in_string:
            if ch == "\\" and i + 1 < n:
                if text[i + 1] == "(":
                    # Recurse over balanced Swift string interpolation \(...)
                    end_interp = scan_balanced_parens(text, i + 1)
                    i = end_interp + 1
                else:
                    i += 2
            elif ch == '"':
                in_string = False
                i += 1
            else:
                i += 1
        elif text[i : i + 3] == '"""':
            in_multiline = True
            i += 3
        elif ch == '"':
            in_string = True
            i += 1
        elif ch == "(":
            depth += 1
            i += 1
        elif ch == ")":
            depth -= 1
            if depth == 0:
                return i
            i += 1
        else:
            i += 1
    return n


def extract_interpolations(body: str, base_offset: int, full_code: str) -> list[tuple[int, str]]:
    """Extract every Swift `\\(...)` interpolation inside `body` with balanced parens."""
    found: list[tuple[int, str]] = []
    i = 0
    n = len(body)
    while i < n - 1:
        if body[i] == "\\" and body[i + 1] == "(":
            close_idx = scan_balanced_parens(body, i + 1)
            inner = body[i + 2 : close_idx]
            lineno = full_code.count("\n", 0, base_offset + i) + 1
            found.append((lineno, inner))
            i = close_idx + 1
        else:
            i += 1
    return found


def check_logger_calls(rel: Path, code: str, errors: list[str]) -> None:
    for match in LOGGER_CALL_START_RE.finditer(code):
        open_idx = match.end() - 1
        close_idx = scan_balanced_parens(code, open_idx)
        body = code[open_idx + 1 : close_idx]
        for lineno, inner in extract_interpolations(body, open_idx + 1, code):
            has_allowed = bool(PRIVACY_ALLOWED_RE.search(inner))
            has_forbidden = bool(PRIVACY_FORBIDDEN_RE.search(inner))
            if not has_allowed or has_forbidden:
                errors.append(
                    f"{rel}:{lineno}: Logger interpolation `\\({inner})` must specify `privacy: .private` (or `.sensitive`) and never `.public`/`.auto` (non-negotiable 5)"
                )

    for match in OS_LOG_START_RE.finditer(code):
        open_idx = match.end() - 1
        close_idx = scan_balanced_parens(code, open_idx)
        body = code[open_idx + 1 : close_idx]
        lineno = code.count("\n", 0, match.start()) + 1
        for spec in OS_LOG_SPEC_RE.finditer(body):
            modifier = (spec.group(1) or "").strip()
            if modifier not in ("private", "sensitive"):
                errors.append(
                    f"{rel}:{lineno}: `os_log` format specifier `{spec.group(0)}` must specify `%{{private}}` (non-negotiable 5)"
                )


def check_file(path: Path, errors: list[str]) -> None:
    rel = path.relative_to(ROOT)
    code = strip_swift_comments(path.read_text(encoding="utf-8"))
    for lineno, line in enumerate(code.splitlines(), start=1):
        for pattern, message in FORBIDDEN_PATTERNS:
            if pattern.search(line):
                errors.append(f"{rel}:{lineno}: {message}")
    check_logger_calls(rel, code, errors)


def candidate_repo_files() -> list[Path]:
    """Return tracked and non-ignored untracked files via git, falling back to rglob."""
    result = subprocess.run(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode == 0:
        return [ROOT / line for line in result.stdout.splitlines() if line.strip()]

    ignored_dirs = {".git", "DerivedData", ".build", ".venv", "xcuserdata"}
    files: list[Path] = []
    for path in ROOT.rglob("*"):
        if path.is_file() and not (ignored_dirs & set(path.parts)):
            files.append(path)
    return files


def check_forbidden_files(errors: list[str]) -> int:
    files = candidate_repo_files()
    for path in files:
        if not path.exists():
            continue
        rel = path.relative_to(ROOT)
        name = path.name
        if name == ".env" or name.startswith(".env."):
            errors.append(f"{rel}: Environment secret file must never be committed (D-021)")
            continue
        suffix = path.suffix.lower()
        if suffix in FORBIDDEN_FILE_SUFFIXES:
            errors.append(f"{rel}: {FORBIDDEN_FILE_SUFFIXES[suffix]}")
    return len(files)


def main() -> int:
    errors: list[str] = []
    swift_files = sorted(APP_DIR.rglob("*.swift"))
    for path in swift_files:
        check_file(path, errors)

    checked_repo_files = check_forbidden_files(errors)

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

    print(
        f"Guardrails check PASSED ({len(swift_files)} Swift files, {checked_repo_files} repo files verified)."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
