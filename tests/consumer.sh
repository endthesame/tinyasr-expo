#!/bin/bash
# Build an independent, disposable Expo application from a local release archive.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
archive=$(realpath "${1:?Pass a local .tgz file}")
out=$(mktemp -d)
echo "Test workspace: $out"
cp "$archive" "$out/"
mkdir "$out/consumer"
cd "$out/consumer"
cat > package.json <<'JSON'
{
  "name": "asrprobe",
  "version": "1.0.0",
  "private": true,
  "main": "index.js",
  "dependencies": {
    "expo": "58.0.22",
    "react": "19.3.0",
    "react-native": "0.88.1",
    "expo-file-system": "58.0.13"
  }
}
JSON
echo '{"expo":{"name":"ASRProbe","slug":"asrprobe","ios":{"bundleIdentifier":"local.expo.asrprobe","deploymentTarget":"17.6"}}}' > app.json
cp "$root/tests/hermes.js" index.js
npm install "../$(basename "$archive")" --no-audit --no-fund
npx expo prebuild --platform ios --no-install
npx expo-modules-autolinking resolve --platform apple > ../autolink.log
grep ExpoTinyASRModule ../autolink.log
cd ios
pod install
grep ExpoTinyASR Podfile.lock
build() {
  xcodebuild -workspace ASRProbe.xcworkspace -scheme ASRProbe -configuration Release \
    -destination "generic/platform=$1" -derivedDataPath "$out/$2" ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build
}
build 'iOS Simulator' Derived
if [[ -n "${2:-}" ]]; then
  bash "$root/tests/run-hermes.sh" "$out/Derived/Build/Products/Release-iphonesimulator/ASRProbe.app" "$2"
fi
build iOS Device
