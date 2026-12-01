#!/usr/bin/env bash
# Builds a release of Reclaim: a universal Release build, signed ad hoc, as a disk image and a zip, plus the reclaim
# command as reclaim-cli.tar.gz, each with a SHA-256 checksum.
#
#   scripts/release.sh            build into dist/
#   scripts/release.sh --publish  also create the GitHub release v<version> with notes from CHANGELOG.md
#   scripts/release.sh --upload   also replace the files of the existing release v<version>
#
# The version is MARKETING_VERSION in project.yml. Without a paid Developer ID the app is signed ad hoc and not
# notarized, so people open it the first time through System Settings › Privacy & Security › Open Anyway.
#
# Notarizing (optional): with a Developer ID, set both of these and the same command signs with it, notarizes the
# app, disk image and command, and staples the tickets:
#   DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)"   a signing identity in your keychain
#   NOTARY_PROFILE=reclaim     made once with: xcrun notarytool store-credentials reclaim --apple-id … --team-id …
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(sed -nE 's/^ *MARKETING_VERSION: "(.*)"/\1/p' project.yml)
TAG="v$VERSION"
DERIVED=build/release
APP="$DERIVED/Build/Products/Release/Reclaim.app"
HELPER="$APP/Contents/MacOS/io.github.kstmostofa.reclaim.helper"

# Ad hoc ("-") unless a Developer ID is given; notarizing needs both settings.
SIGN_ID=${DEVELOPER_ID:--}
NOTARIZE=no
if [ -n "${DEVELOPER_ID:-}" ] || [ -n "${NOTARY_PROFILE:-}" ]; then
  [ -n "${DEVELOPER_ID:-}" ] && [ -n "${NOTARY_PROFILE:-}" ] || { echo "Set both DEVELOPER_ID and NOTARY_PROFILE to notarize"; exit 1; }
  security find-identity -v -p codesigning | grep -qF "$DEVELOPER_ID" || { echo "No signing identity \"$DEVELOPER_ID\" in the keychain"; exit 1; }
  NOTARIZE=yes
  TIMESTAMP=--timestamp
fi
TIMESTAMP=${TIMESTAMP:-}

# Sends a file to Apple's notary service and waits for the verdict.
notarize() {
  xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait | tee /dev/stderr | grep -q "status: Accepted" \
    || { echo "Notarization of $1 failed; see the log with xcrun notarytool log <id> --keychain-profile $NOTARY_PROFILE"; exit 1; }
}

echo "Building Reclaim $VERSION$([ "$NOTARIZE" = yes ] && echo ", signed with $DEVELOPER_ID and notarized")"
CLI_VERSION=$(sed -nE 's/^public let reclaimVersion = "(.*)"/\1/p' Packages/ReclaimCore/Sources/ReclaimCommand/Runner.swift)
[ "$CLI_VERSION" = "$VERSION" ] || { echo "reclaimVersion in Runner.swift is $CLI_VERSION, not $VERSION"; exit 1; }
xcodegen generate --quiet
xcodebuild -project Reclaim.xcodeproj -scheme Reclaim -configuration Release -derivedDataPath "$DERIVED" \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO clean build -quiet

# Sign inside out: the helper, then the app, both with the hardened runtime.
codesign --force --sign "$SIGN_ID" --options runtime $TIMESTAMP --identifier io.github.kstmostofa.reclaim.helper "$HELPER"
codesign --force --sign "$SIGN_ID" --options runtime $TIMESTAMP "$APP"
codesign --verify --strict --verbose=1 "$APP"
if [ "$NOTARIZE" = yes ]; then
  NOTARY_ZIP=$(mktemp -d)/Reclaim.zip
  ditto -c -k --keepParent "$APP" "$NOTARY_ZIP"
  notarize "$NOTARY_ZIP"
  xcrun stapler staple "$APP"
fi
lipo -archs "$APP/Contents/MacOS/Reclaim" | grep -q "x86_64 arm64\|arm64 x86_64" || { echo "Not a universal binary"; exit 1; }

rm -rf dist && mkdir -p dist
ditto -c -k --sequesterRsrc --keepParent "$APP" dist/Reclaim.zip

# The disk image: the app next to a link to Applications, to drag it onto.
STAGE=$(mktemp -d)
ditto "$APP" "$STAGE/Reclaim.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Reclaim $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 \
  -ov -quiet dist/Reclaim.dmg
rm -rf "$STAGE"
codesign --force --sign "$SIGN_ID" $TIMESTAMP dist/Reclaim.dmg
hdiutil verify -quiet dist/Reclaim.dmg
if [ "$NOTARIZE" = yes ]; then
  notarize dist/Reclaim.dmg
  xcrun stapler staple dist/Reclaim.dmg
fi

# The reclaim command, universal and signed ad hoc, for Homebrew and anyone who wants it on its own.
CLI_BUILD=build/cli
swift build --package-path Packages/ReclaimCore -c release --product reclaim --arch arm64 --arch x86_64 \
  --scratch-path "$CLI_BUILD" >/dev/null
CLI_BIN=$(swift build --package-path Packages/ReclaimCore -c release --product reclaim --arch arm64 --arch x86_64 \
  --scratch-path "$CLI_BUILD" --show-bin-path)/reclaim
lipo -archs "$CLI_BIN" | grep -q "x86_64 arm64\|arm64 x86_64" || { echo "reclaim is not a universal binary"; exit 1; }
CLI_STAGE=$(mktemp -d)
cp "$CLI_BIN" "$CLI_STAGE/reclaim"
codesign --force --sign "$SIGN_ID" --options runtime $TIMESTAMP --identifier io.github.kstmostofa.reclaim.cli "$CLI_STAGE/reclaim"
if [ "$NOTARIZE" = yes ]; then
  # A bare executable can't carry a stapled ticket; Gatekeeper finds it online once it's notarized.
  (cd "$CLI_STAGE" && ditto -c -k reclaim reclaim-notary.zip)
  notarize "$CLI_STAGE/reclaim-notary.zip"
  rm "$CLI_STAGE/reclaim-notary.zip"
fi
"$CLI_STAGE/reclaim" --version | grep -q "$VERSION" || { echo "reclaim --version is not $VERSION"; exit 1; }
cp LICENSE "$CLI_STAGE/"
tar -C "$CLI_STAGE" -czf dist/reclaim-cli.tar.gz reclaim LICENSE
rm -rf "$CLI_STAGE"

(cd dist && shasum -a 256 Reclaim.dmg > Reclaim.dmg.sha256 && shasum -a 256 Reclaim.zip > Reclaim.zip.sha256 \
  && shasum -a 256 reclaim-cli.tar.gz > reclaim-cli.tar.gz.sha256)

# Release notes: this version's section of the changelog.
awk -v v="$VERSION" '$0 ~ "^## \\[?"v"\\]?" {on=1; next} on && /^## / {exit} on' CHANGELOG.md > dist/notes.md
echo "Built dist/Reclaim.dmg ($(du -h dist/Reclaim.dmg | cut -f1)), dist/Reclaim.zip ($(du -h dist/Reclaim.zip | cut -f1)) and dist/reclaim-cli.tar.gz ($(du -h dist/reclaim-cli.tar.gz | cut -f1))"
cat dist/*.sha256

# --publish creates the release; --upload replaces the files of an existing one.
ASSETS=(dist/Reclaim.dmg dist/Reclaim.dmg.sha256 dist/Reclaim.zip dist/Reclaim.zip.sha256
  dist/reclaim-cli.tar.gz dist/reclaim-cli.tar.gz.sha256)
case "${1:-}" in
  --publish) gh release create "$TAG" "${ASSETS[@]}" --title "Reclaim $VERSION" --notes-file dist/notes.md ;;
  --upload) gh release upload "$TAG" "${ASSETS[@]}" --clobber ;;
esac
