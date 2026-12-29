const test = require('node:test');
const assert = require('node:assert/strict');

let native = null;
const core = require.resolve('expo-modules-core');
require.cache[core] = { loaded: true, exports: {
  requireOptionalNativeModule(name) {
    assert.equal(name, 'ExpoTinyASR');
    return native;
  },
} };
const { getTinyASR, renderWords } = require('../build');

test('optional native binding and Korean spacing', () => {
  assert.equal(getTinyASR(), null);
  assert.equal(renderWords([]), '');
  assert.equal(renderWords([{text:'오늘'}, {text:'은',join:true}, {text:'맑다'}, {text:'.',join:true}]), '오늘은 맑다.');
});

test('file pieces, binary messages, session IDs and final updates', async () => {
  const pcm = new Uint8Array([0, 1]);
  const words = [{ text: 'hello', start: 0, end: 1 }];
  const interim = [{type:'partial', open:words, tail:[]}, {type:'eou', at:1, p:0.9}];
  const final = [{type:'commit', words}, {type:'replace', words}];
  native = {
    transcribe(file, language, hints) {
      assert.deepEqual([file, language, hints], ['/file', 'en', []]);
      return ['[]', JSON.stringify(words)];
    },
    start(lang, hints) {
      assert.deepEqual(hints, ['test']);
      return lang;
    },
    push(id, data) {
      assert.equal(id, 'en');
      assert.equal(data, pcm);
      return JSON.stringify(interim);
    },
    finish(id) {
      assert.equal(id, 'en');
      return JSON.stringify(final);
    },
    close(id) { assert.equal(id, 'en'); },
  };
  const api = getTinyASR();
  assert.deepEqual(await api.transcribe('/file', 'en'), words);
  const session = await api.start('en', ['test']);
  assert.deepEqual(await session.push(pcm), interim);
  assert.deepEqual(await session.finish(), final);
  await session.close();
});
