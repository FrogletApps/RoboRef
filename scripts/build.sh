#!/usr/bin/env bash
set -e

TARGET="${1:-apk}"
shift || true

# Get current date formatted as YYYY.M.D (e.g., 2026.8.23)
VERSION_NAME="$(date +'%Y.%-m.%-d')"

# Get commit count from git
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo "1")"

echo "========================================"
echo " Building RoboRef ($TARGET)"
echo " Version Name: $VERSION_NAME"
echo " Build Number: $BUILD_NUMBER"
echo " Full Version: $VERSION_NAME+$BUILD_NUMBER"
echo "========================================"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$SCRIPT_DIR/../app"

TARGET_LOWER="$(printf '%s' "$TARGET" | tr '[:upper:]' '[:lower:]')"
if [ "$TARGET_LOWER" != "ipa" ] && [ "$TARGET_LOWER" != "ios" ]; then
  echo -e "\n>>> Updating changelog..."
  if command -v node >/dev/null 2>&1; then
    node "$SCRIPT_DIR/changelog.mjs" stage --target "$TARGET" --version "$VERSION_NAME+$BUILD_NUMBER" -- "$@"
  else
    echo "    (node not found; clearing any stale unreleased changelog preview)"
    rm -f "$APP_DIR/assets/generated/unreleasedChangeLog.md"
    if [ "$TARGET_LOWER" = "web" ] || [ "$TARGET_LOWER" = "appbundle" ] || [ "$TARGET_LOWER" = "aab" ]; then
      APP_ENV=""
      BUILD_MODE="release"
      PREV_DART_DEFINE=false
      for arg in "$@"; do
        if [ "$PREV_DART_DEFINE" = true ]; then
          PREV_DART_DEFINE=false
          case "$arg" in
            APP_ENV=*) APP_ENV="$(printf '%s' "${arg#APP_ENV=}" | tr '[:upper:]' '[:lower:]' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')" ;;
          esac
          continue
        fi
        case "$arg" in
          --dart-define=APP_ENV=*)
            APP_ENV="$(printf '%s' "${arg#--dart-define=APP_ENV=}" | tr '[:upper:]' '[:lower:]' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
            ;;
          --dart-define)
            PREV_DART_DEFINE=true
            ;;
          --debug|--profile|--release)
            BUILD_MODE="${arg#--}"
            ;;
        esac
      done
      IS_NON_PROD=false
      case "$APP_ENV" in
        local|dev|development|test|staging) IS_NON_PROD=true ;;
        live|prod|production) IS_NON_PROD=false ;;
        *)
          if [ "$BUILD_MODE" = "debug" ] || [ "$BUILD_MODE" = "profile" ]; then
            IS_NON_PROD=true
          fi
          ;;
      esac
      if [ "$IS_NON_PROD" = false ] && [ -f "$APP_DIR/assets/changeLog.md" ] && grep -Eq '^##[[:space:]]+[Uu][Nn][Rr][Ee][Ll][Ee][Aa][Ss][Ee][Dd][[:space:]]*$' "$APP_DIR/assets/changeLog.md"; then
        echo "Error: Node.js is required to replace the '## Unreleased' header in app/assets/changeLog.md with '$VERSION_NAME+$BUILD_NUMBER' for $TARGET builds." >&2
        exit 1
      fi
    fi
  fi
fi

echo -e "\n>>> Building Flutter Client ($TARGET)..."
cd "$APP_DIR"
WEB_EXTRA_ARGS=()
if [ "$TARGET" = "web" ]; then
  HAS_CONTENT_HASH_FLAG=false
  for arg in "$@"; do
    case "$arg" in
      --web-content-hash|--no-web-content-hash)
        HAS_CONTENT_HASH_FLAG=true
        break
        ;;
    esac
  done
  if [ "$HAS_CONTENT_HASH_FLAG" = false ]; then
    WEB_EXTRA_ARGS+=("--web-content-hash")
  fi
fi

flutter build "$TARGET" --build-name="$VERSION_NAME" --build-number="$BUILD_NUMBER" "${WEB_EXTRA_ARGS[@]}" "$@"
echo ">>> Flutter client ($TARGET) build completed successfully."
