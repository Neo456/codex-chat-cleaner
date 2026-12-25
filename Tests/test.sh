#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
cp -X vendor/libzstd.1.dylib "$temp/"
/usr/bin/codesign --force --sign - --timestamp=none "$temp/libzstd.1.dylib"
/usr/bin/swiftc -swift-version 5 -target arm64-apple-macosx14.0 -O -module-cache-path "$temp/swift-cache" \
  -Xcc -DCLEANER_TESTS -import-objc-header vendor/Zstd.h -lsqlite3 "$temp/libzstd.1.dylib" \
  -Xlinker -rpath -Xlinker @executable_path \
  Sources/{Zstd,Catalog,Transcript,Deletion,Snapshot,Preferences,Localization,Confirmation}.swift \
  Tests/{Regression,LocalCLI,Dialogs}.swift -o "$temp/test"
CODEX_HOME="$temp" "$temp/test" "$@"
