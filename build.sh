#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")" && pwd)"
destination="${1:-"$project/build"}"
mkdir -p "$destination"
destination="$(cd "$destination" && pwd)"
app="$destination/CodexChatCleaner.app"
if [[ -e "$app" || -L "$app" ]]; then
    echo "CodexChatCleaner.app already exists. Choose a new build folder." >&2
    exit 1
fi

# Stage a complete signed bundle before exposing the new application.
stage="$(mktemp -d "$destination/.cleaner-build.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
contents="$stage/CodexChatCleaner.app/Contents"
resources="$contents/Resources"
frameworks="$contents/Frameworks"
cache="${CLEANER_MODULE_CACHE:-"$stage/swift-cache"}"

mkdir -p "$contents/MacOS" "$resources/UI" "$frameworks" "$cache"
cp -X "$project/Info.plist" "$contents/Info.plist"
cp -X "$project/ui/"*.{html,css,js,svg} "$resources/UI/"
cp -X "$project/vendor/"*.js "$resources/UI/"
cp -X "$project/vendor/"*-LICENSE.txt "$resources/"
cp -X "$project/vendor/libzstd.1.dylib" "$frameworks/"

# This-Chat.json is read next to the app. A local transcript must never become
# part of a redistributable build just because it is in the source directory.
/usr/bin/swift -module-cache-path "$cache" "$project/DrawIcon.swift" "$stage/AppIcon.iconset"
/usr/bin/iconutil --convert icns --output "$resources/AppIcon.icns" "$stage/AppIcon.iconset"

/usr/bin/codesign --force --sign - --timestamp=none "$frameworks/libzstd.1.dylib"
/usr/bin/swiftc -swift-version 5 -O -target arm64-apple-macosx14.0 \
    -module-cache-path "$cache" -lsqlite3 \
    -import-objc-header "$project/vendor/Zstd.h" "$frameworks/libzstd.1.dylib" \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    "$project/Sources/"*.swift -o "$contents/MacOS/CodexChatCleaner"
/usr/bin/codesign --force --sign - --timestamp=none "$stage/CodexChatCleaner.app"
/usr/bin/codesign --verify --deep --strict "$stage/CodexChatCleaner.app"
mv "$stage/CodexChatCleaner.app" "$app"
printf 'Built %s\n' "$app"
