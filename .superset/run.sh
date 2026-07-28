#!/bin/bash
# Builds Cheetah (Debug) and launches the resulting app.
set -euo pipefail

cd "$SUPERSET_WORKSPACE_PATH"

xcodebuild -scheme Cheetah -configuration Debug -derivedDataPath build build
open build/Build/Products/Debug/Cheetah.app
