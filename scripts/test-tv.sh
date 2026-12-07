#!/bin/zsh
set -euo pipefail

project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"

echo "== DouTVCore tests =="
(
  cd Packages/DouTVCore
  swift test
)

echo "== Generate Xcode project =="
xcodegen generate --spec project-tv.yml

echo "== JavaScriptCore bridge tests =="
xcodebuild \
  -project DouTV.xcodeproj \
  -scheme DouTVJavaScriptTests \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO \
  test

echo "== Build tvOS app and test bundles =="
xcodebuild \
  -project DouTV.xcodeproj \
  -scheme DouTV \
  -destination 'generic/platform=tvOS' \
  CODE_SIGNING_ALLOWED=NO \
  build-for-testing

if [[ "${RUN_TVOS_SIMULATOR_TESTS:-0}" == "1" ]]; then
  echo "== Run tvOS simulator tests =="
  xcodebuild \
    -project DouTV.xcodeproj \
    -scheme DouTV \
    -destination 'platform=tvOS Simulator,name=Apple TV' \
    CODE_SIGNING_ALLOWED=NO \
    test
fi

if [[ "${RUN_WEBKIT_TESTS:-0}" == "1" ]]; then
  echo "== tvOS private WebKit crawler tests =="
  xcodebuild \
    -project DouTV.xcodeproj \
    -scheme DouTVWebKitTests \
    -destination 'platform=tvOS Simulator,name=Apple TV' \
    CODE_SIGNING_ALLOWED=NO \
    test
fi

if [[ "${RUN_LIVE_TESTS:-0}" == "1" ]]; then
  echo "== Live Douyin integration tests =="
  xcodebuild \
    -project DouTV.xcodeproj \
    -scheme DouTVLiveTests \
    -destination 'platform=macOS' \
    CODE_SIGNING_ALLOWED=NO \
    test
fi
