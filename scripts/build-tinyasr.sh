#!/bin/bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
revision=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
export RUSTUP_TOOLCHAIN=1.94.0 IPHONEOS_DEPLOYMENT_TARGET=16.4
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$root"
if [[ -d ios/Frameworks/TinyASR.xcframework ]]; then shasum -a 256 -c SHA256SUMS; fi
cd "$work"
rustc --version
xcodebuild -version
for target in aarch64-apple-ios aarch64-apple-ios-sim; do
  test -d "$(rustc --print target-libdir --target "$target")" || {
    echo "Missing Rust target: $target" >&2
    exit 1
  }
done

# Export the pinned Git tree only. No weights, local edits or upstream build scripts.
if [[ -z "${TINYASR_GIT_DIR:-}" ]]; then
  git init -q upstream
  git -C upstream remote add origin https://github.com/dkaraush/tinyasr.git
  git -C upstream fetch --depth 1 --filter=blob:none origin "$revision"
  TINYASR_GIT_DIR=$work/upstream
fi
for dir in src include; do
  git -C "$TINYASR_GIT_DIR" archive --prefix="$dir/" "$revision:$dir" | tar -xf -
done
for file in Cargo.toml LICENSE; do
  git -C "$TINYASR_GIT_DIR" show "$revision:$file" > "$file"
done
mkdir Headers
cp include/tinyasr.h Headers/
echo 'module TinyASR { header "tinyasr.h" export * }' > Headers/module.modulemap
export CARGO_TARGET_DIR="$work/target"
args=()
for target in aarch64-apple-ios aarch64-apple-ios-sim; do
  cargo build --offline --release --lib --features c-api --target "$target"
  lib="$CARGO_TARGET_DIR/$target/release/libtinyasr.a"
  xcrun nm -gU "$lib" > symbols
  grep -q ' T _tinyasr_load_file$' symbols
  grep -q ' T _tinyasr_session_push$' symbols
  sdk=iphoneos
  triple=arm64-apple-ios$IPHONEOS_DEPLOYMENT_TARGET
  if [[ "$target" == *-sim ]]; then
    sdk=iphonesimulator
    triple=$triple-simulator
  fi
  xcrun --sdk "$sdk" swiftc -target "$triple" -I "$work/Headers" \
    "$root/ios/TinyASREngine.swift" "$root/tests/main.swift" "$lib" -o "$work/check-$sdk"
  args+=(-library "$lib" -headers "$work/Headers")
done
name=TinyASR.xcframework
xcodebuild -create-xcframework "${args[@]}" -output "$work/$name"
cmp LICENSE "$root/LICENSE-TinyASR"
mkdir -p "$root/ios/Frameworks"
dest="$root/ios/Frameworks/$name"
if [[ -d "$dest" ]]; then mv "$dest" "$work/old"; fi
if ! mv "$work/$name" "$dest"; then
  if [[ -d "$work/old" ]]; then mv "$work/old" "$dest"; fi
  exit 1
fi
cd "$root"
find ios/Frameworks/TinyASR.xcframework -type f | LC_ALL=C sort | xargs shasum -a 256 > SHA256SUMS
cat SHA256SUMS
if ! cmp -s tests/reference.sha256 SHA256SUMS; then
  echo "Build differs from the reference. Review the following changes before release:" >&2
  diff -u tests/reference.sha256 SHA256SUMS || true
fi
