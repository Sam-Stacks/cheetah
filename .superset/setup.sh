#!/bin/bash
# Prepares a Cheetah workspace: installs the SDL2 dependency, makes the
# whisper.cpp checkout that whisper.cpp-based build steps expect available
# as a sibling directory, and pre-resolves Swift Package Manager deps.
set -euo pipefail

cd "$SUPERSET_WORKSPACE_PATH"

# SDL2 is a system dependency required to build LibWhisper's audio capture code.
if ! brew list sdl2 &>/dev/null; then
  brew install sdl2
fi

# Cheetah's Xcode project references whisper.cpp sources at "../whisper.cpp"
# (see README "Getting started"). Keep one canonical checkout next to the
# root repo and symlink each workspace to it, instead of cloning ~150MB
# per workspace.
WHISPER_CANONICAL="$(dirname "$SUPERSET_ROOT_PATH")/whisper.cpp"
WHISPER_LINK="$(dirname "$SUPERSET_WORKSPACE_PATH")/whisper.cpp"

if [ ! -e "$WHISPER_CANONICAL" ]; then
  git clone --branch v1.3.0 https://github.com/ggerganov/whisper.cpp.git "$WHISPER_CANONICAL"
fi

if [ ! -e "$WHISPER_LINK" ]; then
  ln -s "$WHISPER_CANONICAL" "$WHISPER_LINK"
fi

# Pre-fetch the Swift Package Manager dependencies (Sparkle) so the first
# Xcode build doesn't stall resolving packages.
xcodebuild -resolvePackageDependencies -project Cheetah.xcodeproj
