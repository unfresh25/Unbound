#!/bin/bash
# Makes Unbound's .dmg and the signed appcast Sparkle reads, and publishes them on GitHub.
#
#   scripts/release.sh build      .build/release/out: Unbound-<version>.dmg and appcast.xml
#   scripts/release.sh publish    uploads what `build` left, as the latest release
#
# Before a release: raise MARKETING_VERSION in project.yml and UnboundCore.version, and write
# packaging/releases/<version>.md. The app is signed ad hoc and not notarized.
#
# The private key that signs updates lives in the login Keychain (account "unbound"). It was made
# once with Sparkle's `generate_keys --account unbound`. Losing it leaves everyone who has Unbound
# without updates, so keep a copy (`generate_keys --account unbound -x <file>`), never in the repo.
#
# For a trial without the real key or feed, set SPARKLE_KEY_FILE and DOWNLOAD_PREFIX, and pass build
# settings after `build`: SPARKLE_PUBLIC_KEY=… SPARKLE_FEED_URL=… MARKETING_VERSION=…
set -euo pipefail
cd "$(dirname "$0")/.."

REPO="unfresh25/Unbound"
BUILD=".build/release"
OUT="$BUILD/out"
VERSION="$(sed -n 's/^ *MARKETING_VERSION: "\(.*\)"$/\1/p' project.yml)"
for setting in "${@:2}"; do case "$setting" in MARKETING_VERSION=*) VERSION="${setting#*=}" ;; esac; done
TAG="v$VERSION"
DMG="$OUT/Unbound-$VERSION.dmg"
NOTES="packaging/releases/$VERSION.md"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

die() { echo "release: $*" >&2; exit 1; }

# Package.resolved doesn't count: swift and xcodebuild each rewrite it their own way.
clean() { [ -z "$(git status --porcelain --untracked-files=no -- . ':!Package.resolved')" ]; }

build() {
  xcodegen generate --quiet
  xcodebuild -quiet -project Unbound.xcodeproj -scheme Unbound -configuration Release \
    -destination "generic/platform=macOS" -derivedDataPath "$BUILD" ARCHS=arm64 ONLY_ACTIVE_ARCH=NO "$@" build

  local app="$BUILD/Build/Products/Release/Unbound.app" info
  info="$app/Contents/Info.plist"
  [ "$(plutil -extract CFBundleVersion raw "$info")" = "$VERSION" ] || die "the app isn't version $VERSION"
  [ -n "$(plutil -extract SUPublicEDKey raw "$info")" ] || die "no public key: set SPARKLE_PUBLIC_KEY in project.yml"
  codesign --verify --deep --strict "$app"

  rm -rf "$OUT"
  mkdir -p "$OUT"
  local stage
  stage="$(mktemp -d)"
  ditto "$app" "$stage/Unbound.app"
  ln -s /Applications "$stage/Applications"
  hdiutil create -quiet -volname "Unbound $VERSION" -srcfolder "$stage" -fs HFS+ -format ULFO "$DMG"
  rm -rf "${stage:?}"
  hdiutil verify -quiet "$DMG"

  local key=(--account unbound)
  [ -z "${SPARKLE_KEY_FILE:-}" ] || key=(--ed-key-file "$SPARKLE_KEY_FILE")
  "$BUILD/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast" "${key[@]}" \
    --download-url-prefix "${DOWNLOAD_PREFIX:-https://github.com/$REPO/releases/download/$TAG/}" \
    --link "https://github.com/$REPO/releases/tag/$TAG" --maximum-deltas 0 "$OUT"
  grep -q 'sparkle:edSignature=' "$OUT/appcast.xml" && grep -q 'sparkle-signatures:' "$OUT/appcast.xml" || die "the appcast isn't signed"

  # What `publish` checks, so it never uploads an app built from other code.
  rm -f "$BUILD/commit"
  if [ "$#" -eq 0 ] && clean; then git rev-parse HEAD > "$BUILD/commit"; fi
  (cd "$OUT" && shasum -a 256 "$(basename "$DMG")")
}

publish() {
  [ -f "$DMG" ] && [ -f "$OUT/appcast.xml" ] || die "run 'scripts/release.sh build' first"
  [ -f "$NOTES" ] || die "write $NOTES"
  [ "$(git branch --show-current)" = main ] || die "releases are published from main"
  clean || die "there are uncommitted changes"
  git fetch --quiet origin main
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || die "main isn't the same as on GitHub"
  [ "$(cat "$BUILD/commit" 2>/dev/null)" = "$(git rev-parse HEAD)" ] || die "the .dmg comes from other code: build again"
  gh release create "$TAG" "$DMG" "$OUT/appcast.xml" --repo "$REPO" --target "$(git rev-parse HEAD)" \
    --title "Unbound $VERSION" --notes-file "$NOTES" --latest
}

case "${1:-}" in
  build) shift; build "$@" ;;
  publish) publish ;;
  *) sed -n '2,7p' "$0"; exit 2 ;;
esac
