#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
file="tinyasr-expo-$(node -p "require('./package.json').version").tgz"
npm pack --dry-run
npm pack --pack-destination dist
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
tar -xzf "dist/$file" -C "$tmp"
{
  printf '%s\n' LICENSE LICENSE-TinyASR NOTICE README.md SHA256SUMS package.json expo-module.config.json build/index.{js,d.ts} ios/ExpoTinyASR.podspec ios/{ExpoTinyASRModule,TinyASREngine}.swift
  awk '{print $2}' tests/reference.sha256
} | LC_ALL=C sort > "$tmp/expected"
(
  cd "$tmp/package"
  find . -type f | sed 's|^./||' | LC_ALL=C sort > "$tmp/actual"
  diff -u "$tmp/expected" "$tmp/actual"
  shasum -a 256 -c SHA256SUMS
  if grep -rIlE '/Users/|/private/(tmp|var)/' .; then exit 1; fi
)
cd dist
shasum -a 256 "$file" | tee "$file.sha256"
