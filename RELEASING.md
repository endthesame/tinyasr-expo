# Release checklist

Build and pack as described in README. Use an Apple Silicon Mac with Xcode, Node, CocoaPods and the Yuna and Samantha system voices. Select a booted simulator for testing. Model downloads are explicit test steps only.

```sh
export SIMULATOR_UDID="$(xcrun simctl list devices booted | awk -F '[()]' '/iPhone.*Booted/ {print $2; exit}')"
fixtures=$(mktemp -d)
bash tests/fixtures.sh "$fixtures"
bash tests/simulator.sh "$fixtures/ko.tzf" "$fixtures/silero_vad.onnx" "$fixtures/ko.wav" ko 안녕하세요
bash tests/simulator.sh "$fixtures/en-ru-uk.tzf" "$fixtures/silero_vad.onnx" "$fixtures/en.wav" en weather
bash tests/consumer.sh dist/tinyasr-expo-0.1.0.tgz "$fixtures"
```

The consumer builds a temporary Expo app, installs it on the selected simulator as local.expo.asrprobe, copies fixtures to Documents at runtime and reports Hermes results. It also builds for an unsigned arm64 device. The speech checks are smoke tests only. Test a signed build separately on physical hardware.

## Publish from GitHub Actions

1. Review the local commit and origin. Push main with `git push -u origin main`. This starts checks and creates a workflow artifact only.
2. Check the iOS workflow, including Xcode version and framework hashes. Investigate differences before updating any reference hashes.
3. From the same tested commit run `git tag -a v0.1.0 -m "tinyasr-expo 0.1.0"` and `git push origin v0.1.0`. The tag workflow verifies the package version, rebuilds and publishes the archive and checksum on GitHub Releases. No npm publish step is required.
4. Verify the actual release in a clean directory. These URLs assume a public repository. Private assets require authenticated downloads.

```sh
root=$PWD
out=$(mktemp -d)
base=https://github.com/endthesame/tinyasr-expo/releases/download/v0.1.0
name=tinyasr-expo-0.1.0.tgz
(
  set -e
  cd "$out"
  curl -fsSLO "$base/$name"
  curl -fsSLO "$base/$name.sha256"
  shasum -a 256 -c "$name.sha256"
  npm init -y
  npm install expo@58.0.22 react@19.3.0 react-native@0.88.1 "$base/$name"
  (cd node_modules/tinyasr-expo && shasum -a 256 -c SHA256SUMS)
  bash "$root/tests/consumer.sh" "$out/$name" "$fixtures"
)
```

Use the published checksum for that build. Archive metadata may vary across npm versions.
