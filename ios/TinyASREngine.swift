import AVFoundation
import TinyASR

// One owner, called serially. No pointer or borrowed C string crosses the Expo boundary.
final class TinyASREngine {
  enum Failure: Error, Equatable {
    case incompatibleLibrary, invalidPath, invalidAudio, busy, notLoaded, staleSession
    case native(String)
  }

  private var model: OpaquePointer?
  private var active: (id: String, pointer: OpaquePointer)?

  deinit { reset() }

  // Expo can tear down the runtime without a final JS close().
  func reset() {
    if let active { close(active.id) }
    releaseModel()
  }

  private func localURL(_ path: String) throws -> URL {
    guard !path.utf8.contains(0) else { throw Failure.invalidPath }
    if path.hasPrefix("/") { return URL(fileURLWithPath: path) }
    guard let url = URL(string: path), url.isFileURL, url.host?.isEmpty != false,
          url.path.hasPrefix("/"), !url.path.utf8.contains(0) else { throw Failure.invalidPath }
    return url
  }

  private func create(_ body: (UnsafeMutablePointer<CChar>, Int) -> OpaquePointer?) throws -> OpaquePointer {
    var error = [CChar](repeating: 0, count: 512)
    guard let pointer = body(&error, 512) else { throw Failure.native(String(cString: error)) }
    return pointer
  }

  func load(_ path: String, vad: String) throws -> [String] {
    guard tinyasr_version() == 10 else { throw Failure.incompatibleLibrary }
    let asrURL = try localURL(path)
    let vadURL = try localURL(vad)
    try unload()
    let loaded = try create { tinyasr_load_file(asrURL.path, vadURL.path, $0, $1) }
    model = loaded
    return (0..<tinyasr_lang_count(loaded)).compactMap { index in
      tinyasr_lang(loaded, index).map { String(cString: $0) }
    }
  }

  func unload() throws {
    guard active == nil else { throw Failure.busy }
    releaseModel()
  }

  private func releaseModel() {
    if let model { tinyasr_free(model) }
    model = nil
  }

  private func availableModel(_ language: String) throws -> OpaquePointer {
    guard active == nil else { throw Failure.busy }
    guard let model else { throw Failure.notLoaded }
    guard !language.isEmpty, !language.utf8.contains(0) else { throw Failure.native("Invalid language") }
    return model
  }

  func start(_ language: String, hints: [String]) throws -> String {
    let model = try availableModel(language)
    let session = try create { tinyasr_session_new(model, language, nil, 4, 0, $0, $1) }
    if !hints.isEmpty { tinyasr_session_set_context(session, nil, nil, hints.joined(separator: ", "), 0) }
    let id = UUID().uuidString
    active = (id, session)
    return id
  }

  func push(_ id: String, pcm: Data) throws -> String {
    guard let active, active.id == id else { throw Failure.staleSession }
    guard !pcm.isEmpty, pcm.count.isMultiple(of: 2), pcm.count <= 32000 else { throw Failure.invalidAudio }
    let samples = pcm.withUnsafeBytes { bytes in
      stride(from: 0, to: bytes.count, by: 2).map {
        Float(Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: $0, as: Int16.self))) / 32768
      }
    }
    guard let events = tinyasr_session_push(active.pointer, samples, samples.count) else {
      throw Failure.native("Invalid session")
    }
    return String(cString: events)
  }

  func finish(_ id: String) throws -> String {
    guard let active, active.id == id else { throw Failure.staleSession }
    defer { close(id) }
    guard let events = tinyasr_session_finish(active.pointer) else { throw Failure.native("Invalid session") }
    return String(cString: events)
  }

  func close(_ id: String) {
    guard let active, active.id == id else { return }
    tinyasr_session_free(active.pointer)
    self.active = nil
  }

  // Expect mono 16 kHz WAV. AVAudioFile converts integer samples to Float32.
  func transcribe(_ path: String, language: String, hints: [String]) throws -> [String] {
    let model = try availableModel(language)
    let audio = try AVAudioFile(forReading: localURL(path), commonFormat: .pcmFormatFloat32, interleaved: false)
    let format = audio.processingFormat
    guard audio.length > 0, format.sampleRate == 16000, format.channelCount == 1,
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096),
          let samples = buffer.floatChannelData?[0] else { throw Failure.invalidAudio }
    let file = try create { tinyasr_file_new(model, language, 4, $0, $1) }
    defer { tinyasr_file_free(file) }
    if !hints.isEmpty { tinyasr_file_set_context(file, nil, nil, hints.joined(separator: ", "), 0) }
    var pieces = [String]()
    func drain() {
      while let json = tinyasr_file_next(file) { pieces.append(String(cString: json)) }
    }
    while audio.framePosition < audio.length {
      try audio.read(into: buffer, frameCount: buffer.frameCapacity)
      guard buffer.frameLength > 0 else { throw Failure.invalidAudio }
      tinyasr_file_push(file, samples, Int(buffer.frameLength))
      drain()
    }
    tinyasr_file_finish(file)
    drain()
    return pieces
  }
}
