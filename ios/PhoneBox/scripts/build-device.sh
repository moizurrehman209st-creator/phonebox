#!/bin/bash
# Produce a real-device package for local signing. This is not an App Store export.
set -euo pipefail

if [ "$(uname -s)" != Darwin ]; then
  echo "error: building an iOS app requires macOS and Xcode; use the manual ios GitHub Actions workflow from Windows." >&2
  exit 1
fi
for command in xcodebuild xcodegen ditto; do
  command -v "$command" >/dev/null || { echo "error: missing $command" >&2; exit 1; }
done

project_dir="$(cd "$(dirname "$0")/.." && pwd)"
build_dir="${PHONEBOX_IOS_BUILD_DIR:-$project_dir/build/device}"
mkdir -p "$build_dir"
build_dir="$(cd "$build_dir" && pwd)"
cd "$project_dir"
xcodegen generate
xcodebuild \
  -project PhoneBox.xcodeproj \
  -scheme PhoneBox \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$build_dir/DerivedData" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build

app="$build_dir/DerivedData/Build/Products/Release-iphoneos/PhoneBox.app"
for resource in Info.plist PhoneBox PanelShim.js www/index.html www/main.js www/widgets/basic.js www/style.css; do
  test -f "$app/$resource" || { echo "error: missing app resource $resource" >&2; exit 1; }
done
platform=$(/usr/bin/plutil -extract CFBundleSupportedPlatforms.0 raw -o - "$app/Info.plist")
test "$platform" = iPhoneOS || { echo "error: refusing to package a simulator app" >&2; exit 1; }
/usr/bin/lipo -verify_arch arm64 "$app/PhoneBox"

staging="$(mktemp -d "$build_dir/package.XXXXXX")"
mkdir -p "$staging/Payload"
ditto "$app" "$staging/Payload/PhoneBox.app"
ditto -c -k --keepParent "$staging/Payload" "$build_dir/PhoneBox-unsigned.ipa"
printf '\nDevice package: %s\n' "$build_dir/PhoneBox-unsigned.ipa"
printf '%s\n' 'This IPA is unsigned. Sign it for your own device before installation; it cannot be installed directly.'
