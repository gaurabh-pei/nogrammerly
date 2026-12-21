#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

SWIFT_VERSION="5.10"
PATHS=(Sources Tests iOS Package.swift script/make_artwork.swift)

PATH_ARGS=()
for path in "${PATHS[@]}"; do
  PATH_ARGS+=(--paths "$path")
done

DEVELOPER_DIR="$(xcode-select -p)"
if [[ "$DEVELOPER_DIR" != "/Library/Developer/CommandLineTools" ]]; then
  exec swift package --allow-writing-to-package-directory format \
    --swift-version "$SWIFT_VERSION" \
    "${PATH_ARGS[@]}" \
    "$@"
fi

# On CLT-only Macs (no full Xcode.app), SwiftPM strips DYLD_FRAMEWORK_PATH when
# launching plugins, so SwiftLint fails to load sourcekitdInProc.framework.
# Run the airbnb/swift-bundled binaries directly with the CLT framework path.
LINT_ONLY=0
for arg in "$@"; do
  if [[ "$arg" == "--lint" ]]; then
    LINT_ONLY=1
  else
    echo "error: unsupported argument for CLT-only mode: $arg" >&2
    exit 1
  fi
done

SWIFTFORMAT="$(find .build/artifacts -type f -name swiftformat -path '*/bin/swiftformat' -print -quit 2>/dev/null || true)"
SWIFTLINT="$(find .build/artifacts -type f -name swiftlint -path '*/macos/swiftlint' -print -quit 2>/dev/null || true)"
SWIFTFORMAT_CONFIG="$(find .build -type f -name airbnb.swiftformat -path '*AirbnbSwift_AirbnbSwiftFormatTool-tool.bundle*' -print -quit 2>/dev/null || true)"
SWIFTLINT_CONFIG="$(find .build -type f -name swiftlint.yml -path '*AirbnbSwift_AirbnbSwiftFormatTool-tool.bundle*' -print -quit 2>/dev/null || true)"

if [[ -z "$SWIFTFORMAT" || -z "$SWIFTLINT" || -z "$SWIFTFORMAT_CONFIG" || -z "$SWIFTLINT_CONFIG" ]]; then
  swift package --build-system native --allow-writing-to-package-directory format --help >/dev/null
  SWIFTFORMAT="$(find .build/artifacts -type f -name swiftformat -path '*/bin/swiftformat' -print -quit 2>/dev/null || true)"
  SWIFTLINT="$(find .build/artifacts -type f -name swiftlint -path '*/macos/swiftlint' -print -quit 2>/dev/null || true)"
  SWIFTFORMAT_CONFIG="$(find .build -type f -name airbnb.swiftformat -path '*AirbnbSwift_AirbnbSwiftFormatTool-tool.bundle*' -print -quit 2>/dev/null || true)"
  SWIFTLINT_CONFIG="$(find .build -type f -name swiftlint.yml -path '*AirbnbSwift_AirbnbSwiftFormatTool-tool.bundle*' -print -quit 2>/dev/null || true)"
fi

if [[ -z "$SWIFTFORMAT" || -z "$SWIFTLINT" || -z "$SWIFTFORMAT_CONFIG" || -z "$SWIFTLINT_CONFIG" ]]; then
  echo "error: could not locate airbnb/swift binaries or configs under .build/" >&2
  exit 1
fi

CACHE_DIR=".build/plugins/FormatSwift/outputs"
mkdir -p "$CACHE_DIR"

FORMAT_ARGS=("${PATHS[@]}" --config "$SWIFTFORMAT_CONFIG" --swiftversion "$SWIFT_VERSION" --cache "$CACHE_DIR/swiftformat.cache")
if [[ "$LINT_ONLY" -eq 1 ]]; then
  FORMAT_ARGS+=(--lint)
fi
"$SWIFTFORMAT" "${FORMAT_ARGS[@]}"

LINT_CACHE="$CACHE_DIR/swiftlint.cache"
if [[ "$LINT_ONLY" -eq 1 ]]; then
  DYLD_FRAMEWORK_PATH="$DEVELOPER_DIR/usr/lib" "$SWIFTLINT" lint --strict "${PATHS[@]}" --config "$SWIFTLINT_CONFIG" --cache-path "$LINT_CACHE"
else
  DYLD_FRAMEWORK_PATH="$DEVELOPER_DIR/usr/lib" "$SWIFTLINT" lint --fix "${PATHS[@]}" --config "$SWIFTLINT_CONFIG" --cache-path "$LINT_CACHE"
  DYLD_FRAMEWORK_PATH="$DEVELOPER_DIR/usr/lib" "$SWIFTLINT" lint --strict "${PATHS[@]}" --config "$SWIFTLINT_CONFIG" --cache-path "$LINT_CACHE"
fi
