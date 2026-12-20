#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="Nogrammerly"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
PLIST="$APP_BUNDLE/Contents/Info.plist"

if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
  NOGRAMMERLY_BUNDLE_HARPER="${NOGRAMMERLY_BUNDLE_HARPER:-1}" "$ROOT_DIR/script/build_and_run.sh" --bundle
fi

if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "error: $APP_BUNDLE not found. Run script/build_and_run.sh --bundle first." >&2
  exit 1
fi

codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
BUILD_NUMBER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PLIST")"
MIN_SYSTEM_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$PLIST" 2>/dev/null || echo "14.0")"

ZIP_NAME="$APP_NAME-$VERSION.zip"
ZIP_PATH="$DIST_DIR/$ZIP_NAME"
APPCAST_PATH="$DIST_DIR/appcast.xml"
DOWNLOAD_BASE_URL="${RELEASE_DOWNLOAD_BASE_URL:-https://github.com/gaurabh-pei/nogrammerly/releases/download/v$VERSION}"
ENCLOSURE_URL="$DOWNLOAD_BASE_URL/$ZIP_NAME"
RELEASE_NOTES_URL="${RELEASE_NOTES_URL:-https://github.com/gaurabh-pei/nogrammerly/releases/tag/v$VERSION}"
PUB_DATE="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"

rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"
echo "Created $ZIP_PATH"

SIGN_UPDATE=""
if [[ -n "${SPARKLE_BIN_DIR:-}" && -x "$SPARKLE_BIN_DIR/sign_update" ]]; then
  SIGN_UPDATE="$SPARKLE_BIN_DIR/sign_update"
elif [[ -x "$ROOT_DIR/.build/artifacts/sparkle/Sparkle/bin/sign_update" ]]; then
  SIGN_UPDATE="$ROOT_DIR/.build/artifacts/sparkle/Sparkle/bin/sign_update"
else
  echo "error: Sparkle sign_update binary not found. Run 'swift package resolve' or set SPARKLE_BIN_DIR." >&2
  exit 1
fi

if [[ -n "${SPARKLE_EDDSA_PRIVATE_KEY:-}" ]]; then
  SIGNATURE_ATTRS="$(printf '%s' "$SPARKLE_EDDSA_PRIVATE_KEY" | "$SIGN_UPDATE" --ed-key-file - "$ZIP_PATH")"
else
  SIGNATURE_ATTRS="$("$SIGN_UPDATE" "$ZIP_PATH")"
fi

ED_SIGNATURE="$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' <<<"$SIGNATURE_ATTRS")"
LENGTH="$(sed -n 's/.*length="\([^"]*\)".*/\1/p' <<<"$SIGNATURE_ATTRS")"

if [[ -z "$ED_SIGNATURE" || -z "$LENGTH" ]]; then
  echo "error: failed to parse signature output from sign_update: $SIGNATURE_ATTRS" >&2
  exit 1
fi

cat >"$APPCAST_PATH" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" xmlns:dc="http://purl.org/dc/elements/1.1/">
  <channel>
    <title>Nogrammerly</title>
    <link>https://github.com/gaurabh-pei/nogrammerly/releases</link>
    <description>Updates for Nogrammerly for macOS.</description>
    <language>en</language>
    <item>
      <title>Version $VERSION</title>
      <pubDate>$PUB_DATE</pubDate>
      <sparkle:releaseNotesLink>$RELEASE_NOTES_URL</sparkle:releaseNotesLink>
      <sparkle:minimumSystemVersion>$MIN_SYSTEM_VERSION</sparkle:minimumSystemVersion>
      <enclosure url="$ENCLOSURE_URL" sparkle:version="$BUILD_NUMBER" sparkle:shortVersionString="$VERSION" sparkle:edSignature="$ED_SIGNATURE" length="$LENGTH" type="application/octet-stream"/>
    </item>
  </channel>
</rss>
XML

echo "Created $APPCAST_PATH"
