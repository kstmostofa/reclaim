#!/usr/bin/env bash
# Writes the Homebrew formula and cask for the release in dist/ into a checkout of the tap repository.
#
#   scripts/update-tap.sh ../homebrew-tap
#
# Run scripts/release.sh first. Then commit and push the tap.
set -euo pipefail
cd "$(dirname "$0")/.."
TAP=${1:?Give the path to a checkout of the homebrew-tap repository}

VERSION=$(sed -nE 's/^ *MARKETING_VERSION: "(.*)"/\1/p' project.yml)
CLI_SHA256=$(cut -d' ' -f1 dist/reclaim-cli.tar.gz.sha256)
DMG_SHA256=$(cut -d' ' -f1 dist/Reclaim.dmg.sha256)

mkdir -p "$TAP/Formula" "$TAP/Casks"
sed -e "s/{{VERSION}}/$VERSION/g" -e "s/{{CLI_SHA256}}/$CLI_SHA256/g" packaging/homebrew/reclaim.rb > "$TAP/Formula/reclaim.rb"
sed -e "s/{{VERSION}}/$VERSION/g" -e "s/{{DMG_SHA256}}/$DMG_SHA256/g" packaging/homebrew/reclaim-app.rb > "$TAP/Casks/reclaim-app.rb"
echo "Wrote Formula/reclaim.rb and Casks/reclaim-app.rb for $VERSION into $TAP"
