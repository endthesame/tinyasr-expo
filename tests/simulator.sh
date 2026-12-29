#!/bin/bash
set -euo pipefail
if [[ $# != 5 ]]; then
  echo 'Usage: simulator.sh MODEL VAD WAV LANGUAGE EXPECTED_SUBSTRING' >&2
  exit 1
fi
model=$(realpath "$1")
vad=$(realpath "$2")
wav=$(realpath "$3")
cd "$(dirname "$0")/.."
shasum -a 256 -c SHA256SUMS
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
lib=ios/Frameworks/TinyASR.xcframework/ios-arm64-simulator
xcrun --sdk iphonesimulator swiftc -target arm64-apple-ios16.4-simulator \
  -I "$lib/Headers" ios/TinyASREngine.swift tests/main.swift "$lib/libtinyasr.a" -o "$tmp/test"
xcrun simctl spawn "${SIMULATOR_UDID:-booted}" "$tmp/test" "$model" "$vad" "$wav" "$4" "$5"
