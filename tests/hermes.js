// Entry point for the standalone simulator consumer. Fixtures live in Documents.
import { registerRootComponent } from 'expo';
import { File, Paths } from 'expo-file-system';
import { getTinyASR, renderWords } from 'tinyasr-expo';

registerRootComponent(() => null);
const file = name => new File(Paths.document, name);
const report = file('result.json');
const check = (ok, label) => { if (!ok) throw Error(label); };
async function rejects(call) {
  try { await call(); } catch { return; }
  throw Error('Expected rejection: ' + call);
}

function pcm(wav) {
  const view = new DataView(wav.buffer, wav.byteOffset, wav.length);
  for (let i = 12; i + 8 <= wav.length;) {
    const size = view.getUint32(i + 4, true);
    if (view.getUint32(i) === 0x64617461) return wav.slice(i + 8, i + 8 + size);
    i += 8 + size + size % 2;
  }
  throw Error('Missing WAV data');
}

async function run() {
  check(global.HermesInternal, 'Hermes');
  const api = getTinyASR();
  check(api, 'autolinking');
  const vad = file('silero_vad.onnx').uri;
  await rejects(() => api.load(file('missing').uri, vad));
  const results = [];
  for (const [lang, model, expected] of [['ko', 'ko.tzf', '안녕하세요'], ['en', 'en-ru-uk.tzf', 'weather']]) {
    const path = file(model).uri;
    const languages = await api.load(path, vad);
    check(languages.includes(lang), 'languages');
    await rejects(() => api.start('unsupported'));
    const wav = file(lang + '.wav');
    const words = await api.transcribe(wav.uri, lang);
    check(words.every(w => Number.isFinite(w.start) && w.end >= w.start), 'timestamps');
    const old = await api.start(lang);
    await rejects(() => api.load(path, vad));
    await rejects(() => api.unload());
    for (const n of [0, 1, 32002]) await rejects(() => old.push(new Uint8Array(n)));
    await old.close();
    await old.close();
    const quiet = await api.start(lang);
    const silence = [...await quiet.push(new Uint8Array(32000)), ...await quiet.finish()];
    check(!silence.some(e => e.words?.length), 'silence');
    const session = await api.start(lang);
    await old.close();
    await rejects(() => old.push(new Uint8Array(2)));
    await rejects(() => old.finish());
    const data = pcm(await wav.bytes());
    let committed = [];
    function consume(events) {
      for (const e of events) {
        if (e.type === 'commit') committed.push(...e.words);
        if (e.type === 'replace') committed = e.words;
      }
    }
    for (let i = 0; i < data.length; i += 3200) {
      consume(await session.push(data.slice(i, i + 3200)));
    }
    consume(await session.finish());
    await session.close();
    const batch = renderWords(words);
    const live = renderWords(committed);
    check(batch.includes(expected) && live.includes(expected), JSON.stringify({batch, live}));
    results.push({lang, languages, batch, live});
    await api.unload();
    await api.unload();
  }
  return results;
}
run().then(results => report.write(JSON.stringify({ok: true, results})))
  .catch(error => report.write(JSON.stringify({error: String(error), stack: error.stack})));
