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

tv_simulator_id=""
if [[ "${RUN_TVOS_SIMULATOR_TESTS:-0}" == "1" || "${RUN_WEBKIT_TESTS:-0}" == "1" ]]; then
  tv_simulator_id="$(
    xcrun simctl list devices available |
      awk '
        /^-- tvOS / { in_tvos = 1; next }
        /^-- / { in_tvos = 0 }
        in_tvos && /\([0-9A-F-]+\)/ { print; exit }
      ' |
      sed -E 's/.*\(([0-9A-F-]+)\).*/\1/'
  )"
  if [[ -z "$tv_simulator_id" ]]; then
    echo "No available tvOS simulator runtime was found." >&2
    exit 1
  fi
  echo "tvOS simulator: $tv_simulator_id"
fi

if [[ "${RUN_TVOS_SIMULATOR_TESTS:-0}" == "1" ]]; then
  echo "== Run tvOS simulator tests =="
  xcodebuild \
    -project DouTV.xcodeproj \
    -scheme DouTV \
    -destination "platform=tvOS Simulator,id=$tv_simulator_id" \
    CODE_SIGNING_ALLOWED=NO \
    test
fi

if [[ "${RUN_WEBKIT_TESTS:-0}" == "1" ]]; then
  echo "== tvOS private WebKit crawler tests =="
  xcodebuild \
    -project DouTV.xcodeproj \
    -scheme DouTVWebKitTests \
    -destination "platform=tvOS Simulator,id=$tv_simulator_id" \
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
