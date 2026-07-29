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

# The Xcode project's OTHER_LDFLAGS links a static /opt/homebrew/lib/libSDL2.a
# directly (see project.pbxproj), but Homebrew's sdl2/sdl2-compat formula only
# ships dynamic libs -- CI works around this by force-fetching an old bottle
# that happened to include a static lib. Build one from source once per
# machine if it's missing.
STATIC_SDL2=/opt/homebrew/lib/libSDL2.a
if [ ! -e "$STATIC_SDL2" ]; then
  SDL2_BUILD_DIR="$(mktemp -d)"
  curl -sL -o "$SDL2_BUILD_DIR/SDL2.tar.gz" https://github.com/libsdl-org/SDL/releases/download/release-2.28.5/SDL2-2.28.5.tar.gz
  tar xzf "$SDL2_BUILD_DIR/SDL2.tar.gz" -C "$SDL2_BUILD_DIR"
  (
    cd "$SDL2_BUILD_DIR/SDL2-2.28.5"
    mkdir build-static && cd build-static
    ../configure --disable-shared --enable-static >/dev/null
    make -j"$(sysctl -n hw.ncpu)" >/dev/null
  )
  cp "$SDL2_BUILD_DIR/SDL2-2.28.5/build-static/build/.libs/libSDL2.a" "$STATIC_SDL2"
  rm -rf "$SDL2_BUILD_DIR"
fi

# Cheetah's Xcode project compiles whisper.cpp source files straight out of
# a "../whisper.cpp" checkout (see README), pinned to the pre-refactor
# v1.3.0 layout where whisper.cpp/ggml.c live at the repo root -- current
# whisper.cpp has moved those into src/ and ggml/, per the CI workflow
# (.github/workflows/build.yml), which checks out that exact tag. Keep a
# dedicated, version-pinned clone next to the root repo rather than reusing
# any other whisper.cpp checkout that might exist on this machine, and
# symlink each workspace to it instead of cloning ~150MB per workspace.
WHISPER_CANONICAL="$(dirname "$SUPERSET_ROOT_PATH")/whisper.cpp-cheetah-v1.3.0"
WHISPER_LINK="$(dirname "$SUPERSET_WORKSPACE_PATH")/whisper.cpp"

if [ ! -e "$WHISPER_CANONICAL" ]; then
  git clone --branch v1.3.0 --depth 1 https://github.com/ggerganov/whisper.cpp.git "$WHISPER_CANONICAL"
fi

if [ ! -e "$WHISPER_LINK" ]; then
  ln -s "$WHISPER_CANONICAL" "$WHISPER_LINK"
fi

# Pre-fetch the Swift Package Manager dependencies (Sparkle) so the first
# Xcode build doesn't stall resolving packages.
xcodebuild -resolvePackageDependencies -project Cheetah.xcodeproj
