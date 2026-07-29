#!/bin/bash
# Builds Cheetah (Debug) and launches the resulting app.
set -euo pipefail

cd "$SUPERSET_WORKSPACE_PATH"

xcodebuild -scheme Cheetah -configuration Debug -derivedDataPath build build

APP="build/Build/Products/Debug/Cheetah.app"
EXEC_NAME="$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$APP/Contents/Info.plist")"

if [ ! -x "$APP/Contents/MacOS/$EXEC_NAME" ]; then
  echo "error: $APP/Contents/MacOS/$EXEC_NAME is missing after a successful build; refusing to open a broken bundle" >&2
  exit 1
fi

open "$APP"
