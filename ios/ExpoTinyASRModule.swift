import ExpoModulesCore

public final class ExpoTinyASRModule: Module {
  private let queue = DispatchQueue(label: "expo.tinyasr", qos: .userInitiated)
  private let engine = TinyASREngine()

  public func definition() -> ModuleDefinition {
    Name("ExpoTinyASR")

    OnDestroy { [queue, engine] in
      queue.async { engine.reset() }
    }

    AsyncFunction("load") { (model: String, vad: String) in
      try self.engine.load(model, vad: vad)
    }.runOnQueue(queue)

    AsyncFunction("transcribe") { (file: String, language: String, hints: [String]) in
      try self.engine.transcribe(file, language: language, hints: hints)
    }.runOnQueue(queue)

    AsyncFunction("start") { (language: String, hints: [String]) in
      try self.engine.start(language, hints: hints)
    }.runOnQueue(queue)

    AsyncFunction("push") { (id: String, pcm: Data) in
      try self.engine.push(id, pcm: pcm)
    }.runOnQueue(queue)

    AsyncFunction("finish") { (id: String) in
      try self.engine.finish(id)
    }.runOnQueue(queue)

    AsyncFunction("close") { (id: String) in
      self.engine.close(id)
    }.runOnQueue(queue)

    AsyncFunction("unload") {
      try self.engine.unload()
    }.runOnQueue(queue)
  }
}
