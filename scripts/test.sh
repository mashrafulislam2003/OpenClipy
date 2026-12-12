#!/usr/bin/env bash
#
# test.sh — run the OpenClipy test suite with xcodebuild.
#
# The script never assumes a project name or scheme. It detects the Xcode
# container, verifies that a test target exists, and selects a scheme whose Test
# action is actually configured. Missing prerequisites produce a clear error.
#
# Exit codes:
#   0  tests passed
#   1  tests failed
#   2  no Xcode project or workspace found
#   3  project/scheme selection missing or ambiguous
#   4  no test target or testable scheme exists
#   5  invalid usage
#   6  xcodebuild is not installed
#
# Environment overrides:
#   PROJECT_PATH  Path to the .xcworkspace or .xcodeproj to use.
#   SCHEME        Scheme to test (same as --scheme).

set -euo pipefail

CONFIGURATION="Debug"
SCHEME_NAME="${SCHEME:-}"
DESTINATION="platform=macOS"
DO_CLEAN=0

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT_DIR="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
if [ -z "$ROOT_DIR" ]; then
  ROOT_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
fi

usage() {
  cat <<'USAGE'
Usage: scripts/test.sh [options]

Run the OpenClipy test suite with xcodebuild.

Options:
  --configuration <Debug|Release>  Build configuration (default: Debug)
  --scheme <name>                  Scheme to test (default: first testable scheme)
  --destination <spec>             xcodebuild destination (default: platform=macOS)
  --clean                          Run `xcodebuild clean` before testing
  -h, --help                       Show this help

Environment:
  PROJECT_PATH   Path to a specific .xcworkspace or .xcodeproj
  SCHEME         Default scheme name

Exit codes:
  0  tests passed
  1  tests failed
  2  no Xcode project or workspace found
  3  project/scheme selection missing or ambiguous
  4  no test target or testable scheme exists
  5  invalid usage
  6  xcodebuild is not installed
USAGE
}

die() {
  local code="$1"
  shift
  printf 'error: %s\n' "$*" >&2
  exit "$code"
}

note() {
  printf '%s\n' "$*" >&2
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --configuration)
      [ "$#" -ge 2 ] || die 5 "--configuration requires a value"
      CONFIGURATION="$2"
      shift 2
      ;;
    --scheme)
      [ "$#" -ge 2 ] || die 5 "--scheme requires a value"
      SCHEME_NAME="$2"
      shift 2
      ;;
    --destination)
      [ "$#" -ge 2 ] || die 5 "--destination requires a value"
      DESTINATION="$2"
      shift 2
      ;;
    --clean)
      DO_CLEAN=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die 5 "unknown argument: $1 (see --help)"
      ;;
  esac
done

case "$CONFIGURATION" in
  Debug|Release) ;;
  *) die 5 "unsupported configuration '$CONFIGURATION' (expected Debug or Release)" ;;
esac

if ! xcodebuild -version >/dev/null 2>&1; then
  die 6 "xcodebuild is not available.

Install Xcode (15.2 or newer on Ventura; Xcode 16.4 is the newest release that
supports a macOS 10.13 deployment target), select it with:
  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
and re-run. For CI, use macos-15-intel with Xcode 16.4."
fi

cd "$ROOT_DIR"

# ---------------------------------------------------------------------------
# Locate the Xcode container (workspace or project).
# ---------------------------------------------------------------------------
find_containers() {
  find "$ROOT_DIR" -maxdepth 2 \
    \( -name '*.xcworkspace' -o -name '*.xcodeproj' \) \
    -not -path "$ROOT_DIR/.git/*" \
    -not -path '*/build/*' \
    -not -path '*/DerivedData/*' \
    -not -path '*.xcodeproj/*' \
    -print 2>/dev/null | sort
}

CONTAINER_KIND=""
CONTAINER_PATH=""

if [ -n "${PROJECT_PATH:-}" ]; then
  [ -e "$PROJECT_PATH" ] || die 2 "PROJECT_PATH does not exist: $PROJECT_PATH"
  case "$PROJECT_PATH" in
    *.xcworkspace) CONTAINER_KIND="workspace" ;;
    *.xcodeproj)   CONTAINER_KIND="project" ;;
    *) die 5 "PROJECT_PATH must point to a .xcworkspace or .xcodeproj: $PROJECT_PATH" ;;
  esac
  CONTAINER_PATH="$(cd -- "$(dirname -- "$PROJECT_PATH")" && pwd -P)/$(basename -- "$PROJECT_PATH")"
else
  WORKSPACES="$(find_containers | grep -E '\.xcworkspace$' || true)"
  PROJECTS="$(find_containers | grep -E '\.xcodeproj$' || true)"

  WORKSPACE_COUNT=0
  PROJECT_COUNT=0
  [ -n "$WORKSPACES" ] && WORKSPACE_COUNT="$(printf '%s\n' "$WORKSPACES" | wc -l | tr -d ' ')"
  [ -n "$PROJECTS" ] && PROJECT_COUNT="$(printf '%s\n' "$PROJECTS" | wc -l | tr -d ' ')"

  if [ "$WORKSPACE_COUNT" -eq 1 ]; then
    CONTAINER_KIND="workspace"
    CONTAINER_PATH="$WORKSPACES"
  elif [ "$WORKSPACE_COUNT" -gt 1 ]; then
    note "Multiple workspaces found:"
    printf '  %s\n' $WORKSPACES >&2
    die 3 "set PROJECT_PATH to the workspace you want to test"
  elif [ "$PROJECT_COUNT" -eq 1 ]; then
    CONTAINER_KIND="project"
    CONTAINER_PATH="$PROJECTS"
  elif [ "$PROJECT_COUNT" -gt 1 ]; then
    note "Multiple projects found:"
    printf '  %s\n' $PROJECTS >&2
    die 3 "set PROJECT_PATH to the project you want to test"
  else
    die 2 "no Xcode project or workspace found under $ROOT_DIR.

OpenClipy does not have an Xcode project yet, so there is nothing to test. This
repository currently contains documentation and tooling only.

Expected test locations once targets exist:
  OpenClipyTests/UnitTests
  OpenClipyTests/IntegrationTests"
  fi
fi

note "Container : $CONTAINER_KIND ($CONTAINER_PATH)"

# ---------------------------------------------------------------------------
# Require an actual test target in the project before invoking xcodebuild.
# ---------------------------------------------------------------------------
if ! grep -rqE 'com\.apple\.product-type\.bundle\.(unit-test|ui-testing)' \
  --include='project.pbxproj' "$ROOT_DIR" 2>/dev/null; then
  die 4 "no unit-test or UI-test target found in $CONTAINER_PATH.

Tests are skipped rather than reported as passing. Add a test target under
OpenClipyTests/ and make its scheme shared, then re-run:
  ./scripts/test.sh"
fi

# ---------------------------------------------------------------------------
# Find schemes that actually define a Test action with testables.
# ---------------------------------------------------------------------------
find_test_schemes() {
  find "$ROOT_DIR" -name '*.xcscheme' -path '*xcshareddata/xcschemes/*' \
    -not -path '*/build/*' -not -path '*/DerivedData/*' -print 2>/dev/null \
    | sort \
    | while IFS= read -r scheme_file; do
        if grep -q '<TestableReference' "$scheme_file" 2>/dev/null; then
          basename "$scheme_file" .xcscheme
        fi
      done
}

TEST_SCHEMES="$(find_test_schemes || true)"

if [ -z "$SCHEME_NAME" ]; then
  if [ -z "$TEST_SCHEMES" ]; then
    die 4 "no shared scheme with a configured Test action was found.

A test target exists, but no shared scheme runs it. In Xcode, edit the scheme >
Test > add the test target, enable 'Shared', and re-run."
  fi
  SCHEME_NAME="$(printf '%s\n' "$TEST_SCHEMES" | head -n 1)"
  note "Scheme    : $SCHEME_NAME (first testable scheme)"
else
  note "Scheme    : $SCHEME_NAME"
fi

DERIVED_DATA_PATH="$ROOT_DIR/build/DerivedData"
mkdir -p "$DERIVED_DATA_PATH"

CONTAINER_FLAG="-project"
[ "$CONTAINER_KIND" = "workspace" ] && CONTAINER_FLAG="-workspace"

note "Config    : $CONFIGURATION"
note "Destination: $DESTINATION"
note "Derived   : $DERIVED_DATA_PATH"

XCODEBUILD_ARGS=(
  "$CONTAINER_FLAG" "$CONTAINER_PATH"
  -scheme "$SCHEME_NAME"
  -configuration "$CONFIGURATION"
  -destination "$DESTINATION"
  -derivedDataPath "$DERIVED_DATA_PATH"
  CODE_SIGNING_ALLOWED=NO
)

if [ "$DO_CLEAN" -eq 1 ]; then
  note "Running   : xcodebuild ${XCODEBUILD_ARGS[*]} clean test"
  set +e
  xcodebuild "${XCODEBUILD_ARGS[@]}" clean test
  status=$?
  set -e
else
  note "Running   : xcodebuild ${XCODEBUILD_ARGS[*]} test"
  set +e
  xcodebuild "${XCODEBUILD_ARGS[@]}" test
  status=$?
  set -e
fi

if [ "$status" -ne 0 ]; then
  die 1 "tests failed with exit code $status"
fi

printf '\nTests passed: %s (%s)\n' "$SCHEME_NAME" "$CONFIGURATION"
