import Foundation
import Translation

// The helper receives text on stdin only. Only an explicit install may use the network.
enum Offline {
  static let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
    .first?.appendingPathComponent("Relay", isDirectory: true)
  static let helper = Bundle.main.url(forResource: "local_translate", withExtension: "py")
  static let runtime = root?.appendingPathComponent("translator/bin/python")
  static let models = root?.appendingPathComponent("Models")
  static let extra: Set<String> = ["he", "da", "fi", "ms", "nb", "sv"]
  static var enabled: Bool {
    helper != nil && runtime.map { FileManager.default.isExecutableFile(atPath: $0.path) } == true
  }
  static func key(_ pair: Pair) -> String { pair.from + "_" + pair.to }
  static func installed(_ pair: Pair) -> Bool {
    guard let directory = models?.appendingPathComponent(key(pair)) else { return false }
    return ["model/model.bin", "sentencepiece.model", "metadata.json"].allSatisfy {
      FileManager.default.isReadableFile(atPath: directory.appendingPathComponent($0).path)
    }
  }
  static func run(_ pair: Pair, text: String?) async throws -> String {
    guard let runtime, let helper, let models else { throw CocoaError(.fileNoSuchFile) }
    try Task.checkCancellation()
    return try await Task.detached(priority: .userInitiated) {
      let process = Process()
      let input = Pipe()
      let output = Pipe()
      process.executableURL = runtime
      process.arguments = [
        "-IB", helper.path, text == nil ? "install" : "translate", key(pair), models.path,
      ]
      process.standardInput = input
      process.standardOutput = output
      process.standardError = FileHandle.nullDevice
      try process.run()
      if let text { try input.fileHandleForWriting.write(contentsOf: Data(text.utf8)) }
      try input.fileHandleForWriting.close()
      let data = try output.fileHandleForReading.readToEnd() ?? Data()
      process.waitUntilExit()
      guard process.terminationStatus == 0, let value = String(data: data, encoding: .utf8),
        text == nil || !value.isEmpty
      else { throw CocoaError(.fileReadUnknown) }
      return value
    }.value
  }
}
struct Leg {
  let pair: Pair
  let local: Bool
  let status: LanguageAvailability.Status
  func translate(_ text: String) async throws -> String {
    try Task.checkCancellation()
    if local { return try await Offline.run(pair, text: text) }
    return try await TranslationSession(
      installedSource: language(pair.from), target: language(pair.to),
      preferredStrategy: .lowLatency
    ).translate(text).targetText
  }
}
