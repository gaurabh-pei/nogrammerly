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

PUBLIC_ED_KEY="$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$PLIST" 2>/dev/null || true)"
if [[ -z "${PUBLIC_ED_KEY//[[:space:]]/}" ]]; then
  echo "error: SUPublicEDKey is missing or empty in $PLIST. Set SPARKLE_PUBLIC_ED_KEY before packaging signed Sparkle updates." >&2
  exit 1
fi

xml_escape() {
  python3 -c 'import html, sys; print(html.escape(sys.argv[1], quote=True), end="")' "$1"
}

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

STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/nogrammerly-sparkle.XXXXXX")"
trap 'rm -rf "$STAGING_DIR"' EXIT
STAGED_ZIP="$STAGING_DIR/$ZIP_NAME"
STAGED_APPCAST="$STAGING_DIR/appcast.xml"

ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$STAGED_ZIP"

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
  SIGNATURE_ATTRS="$(printf '%s' "$SPARKLE_EDDSA_PRIVATE_KEY" | "$SIGN_UPDATE" --ed-key-file - "$STAGED_ZIP")"
else
  SIGNATURE_ATTRS="$("$SIGN_UPDATE" "$STAGED_ZIP")"
fi

ED_SIGNATURE="$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' <<<"$SIGNATURE_ATTRS")"
LENGTH="$(sed -n 's/.*length="\([^"]*\)".*/\1/p' <<<"$SIGNATURE_ATTRS")"

if [[ -z "$ED_SIGNATURE" || -z "$LENGTH" ]]; then
  echo "error: failed to parse signature output from sign_update: $SIGNATURE_ATTRS" >&2
  exit 1
fi

VERSION_XML="$(xml_escape "$VERSION")"
BUILD_NUMBER_XML="$(xml_escape "$BUILD_NUMBER")"
MIN_SYSTEM_VERSION_XML="$(xml_escape "$MIN_SYSTEM_VERSION")"
RELEASE_NOTES_URL_XML="$(xml_escape "$RELEASE_NOTES_URL")"
ENCLOSURE_URL_XML="$(xml_escape "$ENCLOSURE_URL")"

cat >"$STAGED_APPCAST" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" xmlns:dc="http://purl.org/dc/elements/1.1/">
  <channel>
    <title>Nogrammerly</title>
    <link>https://github.com/gaurabh-pei/nogrammerly/releases</link>
    <description>Updates for Nogrammerly for macOS.</description>
    <language>en</language>
    <item>
      <title>Version $VERSION_XML</title>
      <pubDate>$PUB_DATE</pubDate>
      <sparkle:releaseNotesLink>$RELEASE_NOTES_URL_XML</sparkle:releaseNotesLink>
      <sparkle:minimumSystemVersion>$MIN_SYSTEM_VERSION_XML</sparkle:minimumSystemVersion>
      <enclosure url="$ENCLOSURE_URL_XML" sparkle:version="$BUILD_NUMBER_XML" sparkle:shortVersionString="$VERSION_XML" sparkle:edSignature="$ED_SIGNATURE" length="$LENGTH" type="application/octet-stream"/>
    </item>
  </channel>
</rss>
XML

if command -v xmllint >/dev/null 2>&1; then
  xmllint --noout "$STAGED_APPCAST"
fi

mv -f "$STAGED_ZIP" "$ZIP_PATH"
mv -f "$STAGED_APPCAST" "$APPCAST_PATH"

echo "Created $ZIP_PATH"
echo "Created $APPCAST_PATH"
