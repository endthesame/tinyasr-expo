import AVFoundation
import TinyASR

let engine = TinyASREngine()
func rejects<T>(_ expected: TinyASREngine.Failure, _ action: () throws -> T) throws {
  do { _ = try action(); fatalError("Expected failure") }
  catch let error as TinyASREngine.Failure where error == expected {}
}
func events(_ json: String) throws -> [[String: Any]] {
  try JSONSerialization.jsonObject(with: Data(json.utf8)) as! [[String: Any]]
}

let args = CommandLine.arguments
precondition(args.count == 6, "test model vad wav language expectedSubstring")
let (model, vad, wav, language, expected) = (args[1], args[2], args[3], args[4], args[5])
print("API", tinyasr_version())
try rejects(.notLoaded) { try engine.start(language, hints: []) }
try rejects(.invalidPath) { try engine.load("https://example.org", vad: vad) }
do {
  _ = try engine.load(model + ".missing", vad: vad)
  fatalError("Expected missing model error")
} catch TinyASREngine.Failure.native(_) {}
let languages = try engine.load(URL(fileURLWithPath: model).absoluteString, vad: vad)
print("Languages:", languages)
precondition(languages.contains(language))
do {
  _ = try engine.start("unsupported", hints: [])
  fatalError("Expected unsupported language error")
} catch TinyASREngine.Failure.native(_) {}
func render(_ words: [[String: Any]]) -> String {
  words.reduce(into: "") { text, word in
    if !text.isEmpty && word["join"] as? Bool != true { text.append(" ") }
    text.append(word["text"] as! String)
  }
}
let text = try render(engine.transcribe(wav, language: language, hints: []).flatMap(events))
print("File:", text)
precondition(text.contains(expected))
let first = try engine.start(language, hints: [])
try rejects(.busy) { try engine.unload() }
try rejects(.busy) { try engine.load(model, vad: vad) }
try rejects(.invalidAudio) { try engine.push(first, pcm: Data(count: 32002)) }
try rejects(.invalidAudio) { try engine.push(first, pcm: Data([0])) }
let silence = try events(engine.push(first, pcm: Data(count: 32000))) + events(engine.finish(first))
precondition(!silence.contains { $0["type"] as? String == "commit" && !($0["words"] as! [Any]).isEmpty })
let second = try engine.start(language, hints: [])
engine.close(first)
try rejects(.staleSession) { try engine.finish(first) }
let audio = try AVAudioFile(forReading: URL(fileURLWithPath: wav), commonFormat: .pcmFormatInt16, interleaved: false)
let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 1600)!
var updates = [[String: Any]]()
while audio.framePosition < audio.length {
  try audio.read(into: buffer)
  let data = Data(bytes: buffer.int16ChannelData![0], count: Int(buffer.frameLength) * 2)
  updates += try events(engine.push(second, pcm: data))
}
updates += try events(engine.finish(second))
let live = render(updates.filter { $0["type"] as? String == "commit" }.flatMap { $0["words"] as! [[String: Any]] })
print("Live:", live)
precondition(live.contains(expected))
let cancelled = try engine.start(language, hints: [])
engine.close(cancelled)
engine.close(cancelled)
let abandoned = try engine.start(language, hints: [])
engine.reset()
try rejects(.staleSession) { try engine.push(abandoned, pcm: Data(count: 2)) }
try rejects(.notLoaded) { try engine.start(language, hints: []) }
try engine.unload()
try engine.unload()
print("OK")
