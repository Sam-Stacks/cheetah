#!/bin/bash
# Removes the whisper.cpp sibling symlink created by setup.sh, but only once
# no other workspace worktrees are left next to it -- workspaces for the
# same project share this parent directory, so the symlink is shared too.
set -euo pipefail

PARENT_DIR="$(dirname "$SUPERSET_WORKSPACE_PATH")"
WHISPER_LINK="$PARENT_DIR/whisper.cpp"
THIS_WORKSPACE="$(basename "$SUPERSET_WORKSPACE_PATH")"

if [ -L "$WHISPER_LINK" ]; then
  OTHER_WORKSPACES=$(find "$PARENT_DIR" -mindepth 1 -maxdepth 1 -type d ! -name "$THIS_WORKSPACE" | wc -l | tr -d ' ')
  if [ "$OTHER_WORKSPACES" -eq 0 ]; then
    rm "$WHISPER_LINK"
  fi
fi
