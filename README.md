# tinyasr-expo

Offline speech recognition with TinyASR for iOS. The release archive contains the compiled engine for arm64 iPhones and Apple Silicon simulators. Target environment: Expo SDK 58, React Native 0.88.1, Hermes, iOS deployment target 17.6. The native library targets 16.4. Intel simulators, Android and web have no native implementation here.

## Install from a GitHub Release

After v0.1.0 is published, install the release asset and rebuild your native app. Expo Go does not include this module. The Git tree omits the binary. Consumers need no Rust, Git LFS or manual Xcode linking.

```sh
npm install https://github.com/endthesame/tinyasr-expo/releases/download/v0.1.0/tinyasr-expo-0.1.0.tgz
npx expo run:ios
```

## Bring your own models

The app handles microphone permissions, recording, language selection, downloads, integrity checks, decompression, storage and deletion. Nothing downloads weights at install, build or import time. See the [Telegram model files](https://huggingface.co/TelegramMessenger/TinyASR/tree/0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239/models) and check their terms separately. Unpack ko.tzf.gz (ko) or en-ru-uk.tzf.gz (en, ru, uk) plus silero_vad.onnx.gz. Pass absolute paths or local file:/// URIs for both uncompressed files.

```ts
import { getTinyASR, renderWords } from 'tinyasr-expo';

async function recognize(model: string, vad: string, wav: string) {
  const asr = getTinyASR();
  if (!asr) throw new Error('TinyASR native module unavailable');
  const languages = await asr.load(model, vad);
  try {
    if (!languages.includes('ko')) throw new Error('Expected Korean model');
    const words = await asr.transcribe(wav, 'ko');
    return renderWords(words);
  } finally {
    await asr.unload();
  }
}
```

Use mono 16 kHz WAV. TinyWord has text, start, end and optional join (attach to the preceding word without a space). Both transcribe and start take an optional third or second argument respectively, a readonly array of hint strings.

## Streaming

With a loaded model, feed mono 16 kHz signed PCM16 little-endian bytes without a WAV header. Each Uint8Array must have an even length from 2 to 32000 bytes (3200 for 100 ms). Await each push and bound your recording queue.

```ts
import { getTinyASR, renderWords, type TinyEvent, type TinyWord } from 'tinyasr-expo';

async function stream(asr: NonNullable<ReturnType<typeof getTinyASR>>,
                      chunks: AsyncIterable<Uint8Array>) {
  const session = await asr.start('en', ['Expo']);
  let words: TinyWord[] = [];
  function consume(events: TinyEvent[]) {
    for (const event of events) {
      switch (event.type) {
        case 'commit': words.push(...event.words); break;
        case 'replace': words = event.words; break;
        case 'partial': console.log('Interim', renderWords([...event.open, ...event.tail])); break;
        case 'eou': console.log('Pause', event.at, event.p); break;
      }
    }
  }
  try {
    for await (const chunk of chunks) consume(await session.push(chunk));
    consume(await session.finish());
    return renderWords(words);
  } finally {
    await session.close();
  }
}
```

Partial hypotheses supersede earlier previews. Only committed words and replacements form the final transcript. Paragraph processing is disabled. Choose a language from load for each attempt. One shared engine supports one active session. Model changes, unload and file transcription are blocked during streaming. Replacing the model releases the previous one before native loading, so retry load after failure. Unload frees memory and preserves files.

To cancel, stop sending audio and await close. Close is idempotent and stale IDs cannot close newer sessions. Native work runs on a serial background queue. Close cannot interrupt an in-flight C call. Ignore late results after cancellation. Runtime teardown releases the session and model.

## Build from source

On Apple Silicon with Xcode and rustup installed:

```sh
npm ci
rustup toolchain install 1.94.0 --profile minimal --target aarch64-apple-ios,aarch64-apple-ios-sim
npm run build:ios
npm run typecheck
npm test
npm run pack:release
```

The build exports [TinyASR C API 10](https://github.com/dkaraush/tinyasr/tree/c2e03f26442ab2e4b9e14c3919a85eede2f86d84) from Git or an absolute TINYASR_GIT_DIR containing that commit. Cargo builds offline because this revision has no external crates. Xcode 27.3 (27C47) and Rust 1.94.0 reproduced all seven reference hashes in tests/reference.sha256. Review differences when changing toolchains. SHA256SUMS covers the packaged framework. The release checksum covers the entire archive.

Apache-2.0. See LICENSE, LICENSE-TinyASR and NOTICE.
