#!/usr/bin/env bash
#
# check-compatibility.sh — verify the deployment target and reject APIs that
# would silently raise the macOS floor.
#
# Exit codes: 0 = compatible checks pass, 1 = a check failed.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT_DIR="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
if [ -z "$ROOT_DIR" ]; then
  ROOT_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
fi
cd "$ROOT_DIR"

failures=0

note() { printf '%s\n' "$*" >&2; }
fail() { printf 'error: %s\n' "$*" >&2; failures=$((failures + 1)); }

note "=== Toolchain ==="
sw_vers
uname -m
if ! xcrun --sdk macosx --show-sdk-version >/dev/null 2>&1; then
  fail "Command Line Tools are unavailable; install Xcode or the CLT."
else
  note "SDK: $(xcrun --sdk macosx --show-sdk-version)"
  note "Swift: $(xcrun --sdk macosx swiftc --version 2>/dev/null | head -n 1)"
fi

note "=== Deployment target ==="
targets="$(grep -rhoE 'MACOSX_DEPLOYMENT_TARGET = [0-9]+(\.[0-9]+)*' \
  --include='project.pbxproj' . 2>/dev/null | awk '{print $3}' | sort -u || true)"

if [ -z "$targets" ]; then
  fail "No MACOSX_DEPLOYMENT_TARGET found in the Xcode project."
elif [ "$targets" != "10.13" ]; then
  fail "Deployment target is '$targets'; expected 10.13."
else
  note "Deployment target: 10.13"
fi

note "=== Compile for x86_64-apple-macos10.13 ==="
SOURCES=$(find OpenClipy -name '*.swift' | sort)
if xcrun --sdk macosx swiftc \
  -target x86_64-apple-macos10.13 \
  -swift-version 5 \
  -typecheck \
  $SOURCES; then
  note "Type-check passed for the 10.13 target."
else
  fail "Type-check failed for x86_64-apple-macos10.13."
fi

note "=== Forbidden APIs / frameworks ==="
scan() {
  local label="$1"
  local pattern="$2"
  local hits
  hits="$(grep -rnE "$pattern" --include='*.swift' OpenClipy 2>/dev/null || true)"
  if [ -n "$hits" ]; then
    printf '%s\n' "$hits" >&2
    fail "$label found in sources."
  else
    note "No $label."
  fi
}

scan "async functions or await" 'func[[:space:]]+[A-Za-z0-9_]+.*\)[[:space:]]*(async|throws[[:space:]]+async)|(^|[^.[:alnum:]_])await[[:space:]]'
scan "SwiftUI" 'import[[:space:]]+SwiftUI'
scan "Combine" 'import[[:space:]]+Combine'
scan "UniformTypeIdentifiers" 'import[[:space:]]+UniformTypeIdentifiers'
scan "SF Symbols" 'systemSymbolName'
scan "SMAppService" 'SMAppService\('
scan "Vision OCR" 'VNRecognizeTextRequest|import[[:space:]]+Vision'

note "=== Network APIs ==="
scan "network APIs" 'URLSession|NSURLConnection|NWConnection|CFStream|NSNetService'

note "=== Result ==="
if [ "$failures" -gt 0 ]; then
  printf '%s check(s) failed.\n' "$failures" >&2
  exit 1
fi

printf 'All static compatibility checks passed.\n'
printf 'Runtime compatibility on macOS 10.13 must still be verified manually.\n'
