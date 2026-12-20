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

echo -e "\n>>> Staging unreleased changelog fragments..."
if command -v node >/dev/null 2>&1; then
  IS_LIVE_BUILD=false
  for arg in "$@"; do
    case "$arg" in
      *APP_ENV=live*)
        IS_LIVE_BUILD=true
        break
        ;;
    esac
  done
  if [ "$IS_LIVE_BUILD" = true ]; then
    node "$SCRIPT_DIR/changelog.mjs" stage --clear
  else
    node "$SCRIPT_DIR/changelog.mjs" stage
  fi
else
  echo "    (node not found; skipping unreleased changelog staging)"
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
