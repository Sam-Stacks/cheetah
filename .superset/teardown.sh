#!/bin/bash
# Removes the whisper.cpp sibling symlink created by setup.sh. The shared
# canonical whisper.cpp checkout is left in place since other workspaces
# may still be symlinked to it.
set -euo pipefail

WHISPER_LINK="$(dirname "$SUPERSET_WORKSPACE_PATH")/whisper.cpp"

if [ -L "$WHISPER_LINK" ]; then
  rm "$WHISPER_LINK"
fi
