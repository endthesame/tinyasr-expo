#!/bin/bash
set -euo pipefail
app=${1:?Pass the built simulator .app}
fixtures=${2:?Pass the directory created by fixtures.sh}
sim=${SIMULATOR_UDID:?Select a booted simulator by UDID}
id=local.expo.asrprobe
xcrun simctl install "$sim" "$app"
docs="$(xcrun simctl get_app_container "$sim" "$id" data)/Documents"
mkdir -p "$docs"
cp "$fixtures"/{ko.tzf,en-ru-uk.tzf,silero_vad.onnx,en.wav,ko.wav} "$docs/"
result="$docs/result.json"
: > "$result"
xcrun simctl launch --terminate-running-process "$sim" "$id"
for i in {1..120}; do
  if [[ -s "$result" ]]; then
    cat "$result"
    node -e 'if (!require(process.argv[1]).ok) process.exit(1)' "$result"
    exit 0
  fi
  sleep 1
done
echo 'Timed out waiting for Hermes' >&2
exit 1
