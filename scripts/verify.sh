#!/bin/bash
# Unified local verification entry point for Genki (AGENTS.md -> Commands, D-035).
#
#   scripts/verify.sh                       run static gates, lint, build+test, and CRAP
#   scripts/verify.sh --fast                run static gates and SwiftLint only
#   scripts/verify.sh --diff-base main      also check bilingual PR diff sync against <ref>
set -euo pipefail
cd "$(dirname "$0")/.."

FAST=0
DIFF_BASE=""

while [ $# -gt 0 ]; do
  case "$1" in
    --fast)
      FAST=1
      shift
      ;;
    --diff-base)
      if [ $# -lt 2 ]; then
        echo "Error: --diff-base requires a git ref argument" >&2
        exit 2
      fi
      DIFF_BASE="$2"
      shift 2
      ;;
    -h|--help)
      sed -n '2,7p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

echo "==> [1/4] Privacy, network, and file guardrails"
python3 scripts/check_guardrails.py

echo "==> [2/4] Bilingual docs sync"
if [ -n "$DIFF_BASE" ]; then
  python3 scripts/check_docs_sync.py --diff-base "$DIFF_BASE"
else
  python3 scripts/check_docs_sync.py
fi

echo "==> [3/4] I18N catalog and source check"
python3 scripts/check_i18n.py

echo "==> [4/4] SwiftLint (strict)"
swiftlint lint --strict

if [ "$FAST" -eq 1 ]; then
  echo ""
  echo "Fast verification PASSED."
  exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

DESTINATION="${VERIFY_DESTINATION:-}"
if [ -z "$DESTINATION" ]; then
  SIM_UDID="$(python3 scripts/ci_simulator.py)"
  DESTINATION="platform=iOS Simulator,id=$SIM_UDID"
fi

echo "==> [5/6] Build and test (SWIFT_TREAT_WARNINGS_AS_ERRORS=YES)"
xcodebuild -project Genki.xcodeproj -scheme Genki \
  -destination "$DESTINATION" \
  -enableCodeCoverage YES \
  -resultBundlePath "$WORK/tests.xcresult" \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES \
  test

echo "==> [6/6] CRAP gate"
LIZARD="${LIZARD:-lizard}"
if command -v "$LIZARD" >/dev/null 2>&1; then
  LIZARD="$LIZARD" scripts/crap.sh "$WORK/tests.xcresult"
else
  echo "CRAP gate SKIPPED locally: '$LIZARD' is not installed (install via \`pip install lizard\`)."
fi

echo ""
echo "Full verification finished."
