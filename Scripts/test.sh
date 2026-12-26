#!/bin/bash
# Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.
# Builds and runs the automatic tests. They make their own photos, videos and documents and leave nothing behind.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
OUT="$ROOT/build/tests"
rm -rf "$OUT"
mkdir -p "$OUT/Contents"
"$ROOT/Scripts/resources.sh" "$OUT/Contents"
SOURCES=()
while IFS= read -r -d '' f; do SOURCES+=("$f"); done < <(find "$ROOT/Sources/GoodSide" "$ROOT/Tests" -name '*.swift' -print0 | sort -z)
echo "==> Building the tests"
# As fast as the app itself: the tests look through real pictures and videos.
xcrun swiftc -O -wmo -swift-version 5 -D GOODSIDE_TESTS -target "$(uname -m)-apple-macos14.2" \
  -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-name GoodSideTests "${SOURCES[@]}" -o "$OUT/tests"
echo "==> Running"
STATUS=0
"$OUT/tests" "$OUT/Contents/Resources" "$ROOT" || STATUS=$?
# macOS leaves empty settings files behind, a moment later.
sleep 2
rm -f "$HOME/Library/Preferences/com.ofkarat.goodside.tests."*.plist
rm -rf "$OUT"
rmdir "$ROOT/build" 2>/dev/null || true
exit $STATUS
