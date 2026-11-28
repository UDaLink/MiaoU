#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/env.sh"

# The app ships its own Node runtime and a single-file build of the service,
# so double-clicking the app is all a user ever has to do.
NODE_VERSION="22.23.2"
case "$(uname -m)" in
  arm64) NODE_PLATFORM="darwin-arm64" ;;
  x86_64) NODE_PLATFORM="darwin-x64" ;;
  *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac

BUILD_DIR="$MIAOU_ROOT/build"
NODE_DIR="$BUILD_DIR/node-runtime"
NODE_BIN="$NODE_DIR/bin/node"

mkdir -p "$BUILD_DIR"
if [[ ! -x "$NODE_BIN" ]]; then
  echo "Fetching Node.js $NODE_VERSION ($NODE_PLATFORM)…"
  ARCHIVE="$BUILD_DIR/node-$NODE_VERSION-$NODE_PLATFORM.tar.gz"
  curl -fL "https://nodejs.org/dist/v$NODE_VERSION/node-v$NODE_VERSION-$NODE_PLATFORM.tar.gz" -o "$ARCHIVE"
  rm -rf "$NODE_DIR"
  mkdir -p "$NODE_DIR"
  tar -xzf "$ARCHIVE" -C "$NODE_DIR" --strip-components=1
fi

SERVER_BUNDLE="$BUILD_DIR/server.cjs"
(cd "$MIAOU_ROOT/server" && npx --yes esbuild@0.25.10 src/index.ts \
  --bundle --platform=node --format=cjs --target=node22 \
  --outfile="$SERVER_BUNDLE" --log-level=warning)

swift build --package-path "$MIAOU_ROOT/apps/macos" -c release

APP="$MIAOU_ROOT/dist/妙语.app"
CONTENTS="$APP/Contents"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources/backend"

cp "$MIAOU_ROOT/apps/macos/.build/release/MiaoU" "$CONTENTS/MacOS/MiaoU"
cp "$MIAOU_ROOT/apps/macos/Resources/Info.plist" "$CONTENTS/Info.plist"
cp "$MIAOU_ROOT/apps/macos/Resources/AppIcon.icns" "$CONTENTS/Resources/AppIcon.icns"

cp "$NODE_BIN" "$CONTENTS/Resources/backend/node"
cp "$SERVER_BUNDLE" "$CONTENTS/Resources/backend/server.cjs"
if [[ -f "$NODE_DIR/LICENSE" ]]; then
  cp "$NODE_DIR/LICENSE" "$CONTENTS/Resources/backend/LICENSE.node.txt"
fi

chmod +x "$CONTENTS/MacOS/MiaoU" "$CONTENTS/Resources/backend/node"

codesign --force --sign - "$CONTENTS/Resources/backend/node"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"

rm -f "$MIAOU_ROOT/dist/MiaoU-macOS.zip"
ditto -c -k --keepParent "$APP" "$MIAOU_ROOT/dist/MiaoU-macOS.zip"

printf '\nBuilt: %s\nArchive: %s\n' "$APP" "$MIAOU_ROOT/dist/MiaoU-macOS.zip"
