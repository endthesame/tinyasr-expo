#!/bin/bash
set -euo pipefail
out=${1:?Pass an empty directory outside the repository}
mkdir -p "$out"
cd "$out"
base=https://huggingface.co/TelegramMessenger/TinyASR/resolve/0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239/models
check() {
  [[ $(stat -f %z "$1") == "$2" ]]
  echo "$3  $1" | shasum -a 256 -c -
}
while read -r name size rawsize sha rawsha; do
  curl -fsSL --retry 3 "$base/$name.gz" -o "$name.gz"
  check "$name.gz" "$size" "$sha"
  gzip -dc "$name.gz" > "$name"
  check "$name" "$rawsize" "$rawsha"
done <<'FILES'
ko.tzf 37771646 42241406 90628502ceb88b0d06f7d47a0d01f2a2c5be7ff5df940050c8a58837396a24f0 e35c44fd5da9f41daed7a7a2f18ef5cf3c00946a828de698258a28dce367dc4b
en-ru-uk.tzf 33400935 38257705 5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53 78ab8bfdf294829dcc804ec9403283bb9ce4e69483ea59812c49ea5934b7ee69
silero_vad.onnx 1936861 2204103 4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13 f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31
FILES
say -v Yuna -o ko.aiff '안녕하세요. 오늘은 날씨가 정말 좋습니다.'
say -v Samantha -o en.aiff 'Hello, the weather is really nice today.'
for lang in en ko; do
  afconvert -f WAVE -d LEI16@16000 -c 1 "$lang.aiff" "$lang.wav"
done
