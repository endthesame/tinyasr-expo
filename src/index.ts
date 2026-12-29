import { requireOptionalNativeModule } from 'expo-modules-core';

export type TinyWord = { text: string; start: number; end: number; join?: boolean };
export type TinyEvent =
  | { type: 'partial'; open: TinyWord[]; tail: TinyWord[] }
  | { type: 'commit' | 'replace'; words: TinyWord[] }
  | { type: 'eou'; at: number; p: number };

type NativeBindings = {
  load(model: string, vad: string): Promise<string[]>;
  transcribe(file: string, language: string, hints: readonly string[]): Promise<string[]>;
  start(language: string, hints: readonly string[]): Promise<string>;
  push(id: string, pcm: Uint8Array): Promise<string>;
  finish(id: string): Promise<string>;
  close(id: string): Promise<void>;
  unload(): Promise<void>;
};

export function renderWords(words: readonly TinyWord[]): string {
  return words.reduce((text, word) => text + (text && !word.join ? ' ' : '') + word.text, '');
}

function bind(native: NativeBindings) {
  return {
    load: (model: string, vad: string) => native.load(model, vad),
    unload: () => native.unload(),
    async transcribe(file: string, language: string, hints: readonly string[] = []) {
      const pieces = await native.transcribe(file, language, hints);
      return pieces.flatMap((piece) => JSON.parse(piece) as TinyWord[]);
    },
    async start(language: string, hints: readonly string[] = []) {
      const id = await native.start(language, hints);
      return {
        async push(pcm: Uint8Array): Promise<TinyEvent[]> {
          return JSON.parse(await native.push(id, pcm));
        },
        async finish(): Promise<TinyEvent[]> {
          return JSON.parse(await native.finish(id));
        },
        close: () => native.close(id),
      };
    },
  };
}

export function getTinyASR() {
  const native = requireOptionalNativeModule<NativeBindings>('ExpoTinyASR');
  return native ? bind(native) : null;
}
