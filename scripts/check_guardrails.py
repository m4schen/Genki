#!/usr/bin/env python3
"""Static privacy, network, logging, and file-hygiene guardrails for Genki (D-034, D-035).

Enforces non-negotiables 1, 2, 4, 5, D-021, and Swift type discipline:
- No CloudKit or HealthKit imports under `Genki/` (v1 boundary, non-negotiable 2)
- No networking APIs under `Genki/` (URLSession, URLRequest, NWConnection, etc.; non-negotiable 1)
- No `print`, `debugPrint`, `dump`, or `NSLog` under `Genki/` (non-negotiable 5)
- Any `Logger` interpolation under `Genki/` must mark values `privacy: .private` (non-negotiable 5)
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
    ".cer": "Signing certificate must never be committed (D-021)",
    ".pem": "Private key/certificate must never be committed (D-021)",
    ".p8": "App Store Connect / APNs key must never be committed (D-021)",
    ".mobileprovision": "Provisioning profile must never be committed (D-021)",
    ".jks": "Keystore file must never be committed (D-021)",
    ".keystore": "Keystore file must never be committed (D-021)",
    ".sqlite": "Raw database file must never be committed (non-negotiable 4)",
    ".sqlite3": "Raw database file must never be committed (non-negotiable 4)",
    ".store": "SwiftData store file must never be committed (non-negotiable 4)",
    ".store-shm": "SwiftData store file must never be committed (non-negotiable 4)",
    ".store-wal": "SwiftData store file must never be committed (non-negotiable 4)",
    ".db": "Raw database file must never be committed (non-negotiable 4)",
}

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
