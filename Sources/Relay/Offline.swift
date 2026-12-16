import Foundation
import RelayCore
import Translation

// The helper receives text on stdin only. Only an explicit install may use the network.
enum Offline {
  static let root: URL? = {
    #if DEBUG
      if Diagnostics.integration || Diagnostics.offscreen,
        let path = ProcessInfo.processInfo.environment["RELAY_TEST_SUPPORT"] {
        return URL(fileURLWithPath: path, isDirectory: true)
      }
    #endif
    return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
      .first?.appendingPathComponent("Relay", isDirectory: true)
  }()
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
    guard let runtime, let helper, let models else { throw HelperError.launch }
    return try await HelperProcess.run(
      runtime, arguments: [
        "-IB", helper.path, text == nil ? "install" : "translate", key(pair), models.path,
      ], input: text, timeout: .seconds(text == nil ? 900 : 60))
  }
}
struct Leg {
  let pair: Pair
  let local: Bool
  let status: LanguageAvailability.Status
  nonisolated(nonsending) func translate(_ text: String) async throws -> String {
    try Task.checkCancellation()
    if local { return try await Offline.run(pair, text: text) }
    return try await pair.translate(text)
  }
}

extension HelperError {
  var message: String {
    switch self {
    case .timedOut: "The offline translator timed out. Try again."
    case .launch, .failed(70): "Check the Argos runtime installation."
    case .failed(75): "This sentence is too long. Try a shorter selection."
    case .failed(65): "The downloaded language model failed verification."
    case .failed(66): "The offline language model couldn’t be opened."
    case .failed(69): "Check your internet connection and try again."
    case .failed(73): "Check available disk space and try again."
    default: "The offline translator couldn’t complete the request."
    }
  }
}
