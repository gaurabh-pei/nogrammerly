#!/usr/bin/env bash
set -euo pipefail
MODE="${1:-run}"
APP_NAME="Nogrammerly"
VERSION="${NOGRAMMERLY_VERSION:-1.5.3}"
BUILD_NUMBER="${NOGRAMMERLY_BUILD_NUMBER:-$(date -u +%Y%m%d%H%M%S)}"
BUNDLE_ID="com.nogrammerly.app"
SPARKLE_FEED_URL="${SPARKLE_FEED_URL:-https://github.com/gaurabh-pei/nogrammerly/releases/latest/download/appcast.xml}"
SPARKLE_PUBLIC_ED_KEY="${SPARKLE_PUBLIC_ED_KEY:-}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_MACOS="$APP_BUNDLE/Contents/MacOS"
APP_FRAMEWORKS="$APP_BUNDLE/Contents/Frameworks"
INFO_PLIST="$APP_BUNDLE/Contents/Info.plist"
ICON_FILE="$ROOT_DIR/Assets/Nogrammerly.icns"
pkill -x "$APP_NAME" >/dev/null 2>&1 || true
swift build --package-path "$ROOT_DIR"
BIN_DIR="$(swift build --package-path "$ROOT_DIR" --show-bin-path)"
BUILD_BINARY="$BIN_DIR/$APP_NAME"
SPARKLE_FRAMEWORK="$BIN_DIR/Sparkle.framework"
if [[ ! -d "$SPARKLE_FRAMEWORK" ]]; then
  SPARKLE_FRAMEWORK="$ROOT_DIR/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
fi
if [[ ! -d "$SPARKLE_FRAMEWORK" ]]; then
  echo "error: Sparkle.framework not found in $BIN_DIR or .build/artifacts" >&2
  exit 1
fi
"$ROOT_DIR/script/create_icon.sh"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_FRAMEWORKS" "$APP_BUNDLE/Contents/Resources"
cp "$BUILD_BINARY" "$APP_MACOS/$APP_NAME"
cp "$ICON_FILE" "$APP_BUNDLE/Contents/Resources/Nogrammerly.icns"
chmod +x "$APP_MACOS/$APP_NAME"
# Use ditto so Sparkle.framework symlinks (Versions/Current, etc.) are preserved intact.
SPARKLE_DST="$APP_FRAMEWORKS/Sparkle.framework"
ditto "$SPARKLE_FRAMEWORK" "$SPARKLE_DST"
# Opt-in: NOGRAMMERLY_BUNDLE_HARPER=1 bundles the pinned harper-ls (Apache-2.0) as Contents/Helpers/harper-ls,
# which makes Harper the default checker. Without it the app is built exactly as before (Apple checker).
if [[ "${NOGRAMMERLY_BUNDLE_HARPER:-0}" == "1" ]]; then
  "$ROOT_DIR/script/fetch_harper_ls.sh"
  mkdir -p "$APP_BUNDLE/Contents/Helpers" "$APP_BUNDLE/Contents/Resources/Harper"
  cp "$ROOT_DIR/Vendor/harper-ls/bin/harper-ls" "$APP_BUNDLE/Contents/Helpers/harper-ls"
  cp "$ROOT_DIR/Vendor/harper-ls/LICENSE" "$ROOT_DIR/Vendor/harper-ls/NOTICE" "$APP_BUNDLE/Contents/Resources/Harper/"
fi
xml_escape() {
  python3 -c 'import html, sys; print(html.escape(sys.argv[1], quote=True), end="")' "$1"
}
VERSION_XML="$(xml_escape "$VERSION")"
BUILD_NUMBER_XML="$(xml_escape "$BUILD_NUMBER")"
SPARKLE_FEED_URL_XML="$(xml_escape "$SPARKLE_FEED_URL")"
SPARKLE_KEY_PLIST=""
if [[ -n "$SPARKLE_PUBLIC_ED_KEY" ]]; then
  SPARKLE_PUBLIC_ED_KEY_XML="$(xml_escape "$SPARKLE_PUBLIC_ED_KEY")"
  SPARKLE_KEY_PLIST="<key>SUPublicEDKey</key><string>$SPARKLE_PUBLIC_ED_KEY_XML</string>"
fi
cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleExecutable</key><string>$APP_NAME</string><key>CFBundleIconFile</key><string>Nogrammerly.icns</string><key>CFBundleIdentifier</key><string>$BUNDLE_ID</string><key>CFBundleName</key><string>$APP_NAME</string><key>CFBundleDisplayName</key><string>$APP_NAME</string><key>CFBundleShortVersionString</key><string>$VERSION_XML</string><key>CFBundleVersion</key><string>$BUILD_NUMBER_XML</string><key>LSApplicationCategoryType</key><string>public.app-category.productivity</string><key>NSHumanReadableCopyright</key><string>Writing checks run entirely on this Mac.</string><key>CFBundlePackageType</key><string>APPL</string><key>LSMinimumSystemVersion</key><string>14.0</string><key>NSAccessibilityUsageDescription</key><string>Nogrammerly uses Accessibility only to identify and improve text in the field you are actively writing in.</string><key>NSPrincipalClass</key><string>NSApplication</string><key>SUFeedURL</key><string>$SPARKLE_FEED_URL_XML</string><key>SUEnableAutomaticChecks</key><false/><key>SUScheduledCheckInterval</key><integer>86400</integer>$SPARKLE_KEY_PLIST</dict></plist>
PLIST
# Sign with a stable identity so macOS keeps the Accessibility permission across rebuilds.
# Override with NOGRAMMERLY_SIGN_IDENTITY (e.g., a Developer ID Application certificate) for notarized releases.
# Run script/create_signing_identity.sh once to create the local identity; ad-hoc signing works but loses the permission on every build.
DEFAULT_SIGNING_IDENTITY="Nogrammerly Local Signing"
if [[ -n "${NOGRAMMERLY_SIGN_IDENTITY:-}" ]]; then
  SIGN_AS="$NOGRAMMERLY_SIGN_IDENTITY"
elif security find-certificate -c "$DEFAULT_SIGNING_IDENTITY" >/dev/null 2>&1; then
  SIGN_AS="$DEFAULT_SIGNING_IDENTITY"
else
  echo "warning: \"$DEFAULT_SIGNING_IDENTITY\" not found; signing ad-hoc (Accessibility must be re-granted after each build). Run script/create_signing_identity.sh." >&2
  SIGN_AS="-"
fi
SIGN_FLAGS=(--force --sign "$SIGN_AS")
if [[ "$SIGN_AS" == "Developer ID"* ]]; then
  SIGN_FLAGS+=(--options runtime --timestamp)
fi
# Sign strictly inside-out; Sparkle 2 forbids `codesign --deep` because it breaks nested XPC services and Autoupdate.
[[ -f "$APP_BUNDLE/Contents/Helpers/harper-ls" ]] && codesign "${SIGN_FLAGS[@]}" "$APP_BUNDLE/Contents/Helpers/harper-ls"
[[ -d "$SPARKLE_DST/Versions/B/XPCServices/Installer.xpc" ]] && codesign "${SIGN_FLAGS[@]}" "$SPARKLE_DST/Versions/B/XPCServices/Installer.xpc"
[[ -d "$SPARKLE_DST/Versions/B/XPCServices/Downloader.xpc" ]] && codesign "${SIGN_FLAGS[@]}" --preserve-metadata=entitlements "$SPARKLE_DST/Versions/B/XPCServices/Downloader.xpc"
[[ -f "$SPARKLE_DST/Versions/B/Autoupdate" ]] && codesign "${SIGN_FLAGS[@]}" "$SPARKLE_DST/Versions/B/Autoupdate"
[[ -d "$SPARKLE_DST/Versions/B/Updater.app" ]] && codesign "${SIGN_FLAGS[@]}" "$SPARKLE_DST/Versions/B/Updater.app"
codesign "${SIGN_FLAGS[@]}" "$SPARKLE_DST"
codesign "${SIGN_FLAGS[@]}" "$APP_BUNDLE"

case "$MODE" in
  run) /usr/bin/open -n "$APP_BUNDLE" ;;
  --bundle|bundle) ;;
  --debug|debug) lldb -- "$APP_MACOS/$APP_NAME" ;;
  --logs|logs) /usr/bin/open -n "$APP_BUNDLE"; /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\"" ;;
  --telemetry|telemetry) /usr/bin/open -n "$APP_BUNDLE"; /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\"" ;;
  --verify|verify) /usr/bin/open -n "$APP_BUNDLE"; sleep 1; pgrep -x "$APP_NAME" >/dev/null ;;
  *) echo "usage: $0 [run|--bundle|--debug|--logs|--telemetry|--verify]" >&2; exit 2 ;;
esac
