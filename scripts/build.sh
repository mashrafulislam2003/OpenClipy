#!/usr/bin/env bash
#
# build.sh — build OpenClipy with xcodebuild.
#
# The script never assumes a project name or scheme. It detects the Xcode
# workspace/project and scheme that actually exist and fails with an actionable
# message when they do not.
#
# Exit codes:
#   0  build succeeded
#   1  xcodebuild failed
#   2  no Xcode project or workspace found
#   3  project/scheme selection missing or ambiguous
#   4  invalid usage
#   6  xcodebuild is not installed
#
# Environment overrides:
#   PROJECT_PATH  Path to the .xcworkspace or .xcodeproj to use.
#   SCHEME        Scheme to build (same as --scheme).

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
Usage: scripts/build.sh [options]

Build the OpenClipy Xcode project with xcodebuild.

Options:
  --configuration <Debug|Release>  Build configuration (default: Debug)
  --scheme <name>                  Scheme to build (default: first detected)
  --destination <spec>             xcodebuild destination (default: platform=macOS)
  --clean                          Run `xcodebuild clean` before building
  -h, --help                       Show this help

Environment:
  PROJECT_PATH   Path to a specific .xcworkspace or .xcodeproj
  SCHEME         Default scheme name

Exit codes:
  0  success
  1  xcodebuild failure
  2  no Xcode project or workspace found
  3  project/scheme selection missing or ambiguous
  4  invalid usage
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
      [ "$#" -ge 2 ] || die 4 "--configuration requires a value"
      CONFIGURATION="$2"
      shift 2
      ;;
    --scheme)
      [ "$#" -ge 2 ] || die 4 "--scheme requires a value"
      SCHEME_NAME="$2"
      shift 2
      ;;
    --destination)
      [ "$#" -ge 2 ] || die 4 "--destination requires a value"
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
      die 4 "unknown argument: $1 (see --help)"
      ;;
  esac
done

case "$CONFIGURATION" in
  Debug|Release) ;;
  *) die 4 "unsupported configuration '$CONFIGURATION' (expected Debug or Release)" ;;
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
    *) die 4 "PROJECT_PATH must point to a .xcworkspace or .xcodeproj: $PROJECT_PATH" ;;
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
    die 3 "set PROJECT_PATH or use --scheme after choosing a workspace"
  elif [ "$PROJECT_COUNT" -eq 1 ]; then
    CONTAINER_KIND="project"
    CONTAINER_PATH="$PROJECTS"
  elif [ "$PROJECT_COUNT" -gt 1 ]; then
    note "Multiple projects found:"
    printf '  %s\n' $PROJECTS >&2
    die 3 "set PROJECT_PATH to the project you want to build"
  else
    die 2 "no Xcode project or workspace found under $ROOT_DIR.

The OpenClipy.xcodeproj file should be present in a complete checkout. Restore it
from version control (or set PROJECT_PATH), then re-run:
  ./scripts/build.sh"
  fi
fi

note "Container : $CONTAINER_KIND ($CONTAINER_PATH)"

# ---------------------------------------------------------------------------
# Detect schemes, preferring xcodebuild's JSON output and falling back to text.
# ---------------------------------------------------------------------------
list_schemes() {
  local flag out
  if [ "$CONTAINER_KIND" = "workspace" ]; then
    flag="-workspace"
  else
    flag="-project"
  fi

  out="$(xcodebuild -list -json "$flag" "$CONTAINER_PATH" 2>/dev/null || true)"
  if [ -n "$out" ] && command -v python3 >/dev/null 2>&1; then
    printf '%s' "$out" | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(1)
node = data.get("workspace") or data.get("project") or {}
for name in node.get("schemes", []):
    print(name)
' && return 0
  fi

  xcodebuild -list "$flag" "$CONTAINER_PATH" 2>/dev/null \
    | awk '/^ *Schemes:/{found=1; next} /^ *[A-Za-z].*:$/{found=0} found && NF {gsub(/^[ \t]+/, ""); print}'
}

SCHEMES="$(list_schemes || true)"

if [ -z "$SCHEME_NAME" ]; then
  if [ -z "$SCHEMES" ]; then
    die 3 "no scheme could be detected. Open the project in Xcode and create a
shared scheme (Product → Scheme → Manage Schemes → Shared), then re-run."
  fi
  SCHEME_NAME="$(printf '%s\n' "$SCHEMES" | head -n 1)"
  note "Scheme    : $SCHEME_NAME (first detected)"
elif [ -n "$SCHEMES" ] && ! printf '%s\n' "$SCHEMES" | grep -qx "$SCHEME_NAME"; then
  note "Available schemes:"
  printf '  %s\n' $SCHEMES >&2
  die 3 "scheme '$SCHEME_NAME' not found in $CONTAINER_PATH"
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

# Keep the app code-signed. macOS TCC (Accessibility) keys a grant to the
# app's code-signing identity; an unsigned or disabled-signing build cannot hold
# a stable Accessibility grant. The project uses an ad-hoc identity ("-") by
# default, which is enough for local use without a developer certificate.
XCODEBUILD_ARGS=(
  "$CONTAINER_FLAG" "$CONTAINER_PATH"
  -scheme "$SCHEME_NAME"
  -configuration "$CONFIGURATION"
  -destination "$DESTINATION"
  -derivedDataPath "$DERIVED_DATA_PATH"
)

if [ "$DO_CLEAN" -eq 1 ]; then
  note "Running   : xcodebuild ${XCODEBUILD_ARGS[*]} clean build"
  set +e
  xcodebuild "${XCODEBUILD_ARGS[@]}" clean build
  status=$?
  set -e
else
  note "Running   : xcodebuild ${XCODEBUILD_ARGS[*]} build"
  set +e
  xcodebuild "${XCODEBUILD_ARGS[@]}" build
  status=$?
  set -e
fi

if [ "$status" -ne 0 ]; then
  die 1 "xcodebuild failed with exit code $status"
fi

printf '\nBuild succeeded: %s (%s)\n' "$SCHEME_NAME" "$CONFIGURATION"
