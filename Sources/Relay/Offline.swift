import Foundation
import RelayCore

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
  static let catalogue: Set<String> = {
    guard let url = Bundle.main.url(forResource: "argos_catalogue", withExtension: "json"),
      let data = try? Data(contentsOf: url),
      let entries = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    else { return [] }
    return Set(entries.keys)
  }()
  static let languages = Set(catalogue.flatMap { $0.split(separator: "_").map { appCode(String($0)) } })
  static var enabled: Bool {
    helper != nil && runtime.map { FileManager.default.isExecutableFile(atPath: $0.path) } == true
  }
  static func modelCode(_ code: String) -> String {
    switch code {
    case "zh-Hans": "zh"
    case "zh-Hant": "zt"
    case "pt-BR": "pb"
    default: code
    }
  }
  static func appCode(_ code: String) -> String {
    switch code {
    case "zh": "zh-Hans"
    case "zt": "zh-Hant"
    case "pb": "pt-BR"
    default: code
    }
  }
  static func key(_ pair: Pair) -> String { modelCode(pair.from) + "_" + modelCode(pair.to) }
  static func installed(_ pair: Pair) -> Bool {
    guard let directory = models?.appendingPathComponent(key(pair)) else { return false }
    func readable(_ file: String) -> Bool {
      FileManager.default.isReadableFile(atPath: directory.appendingPathComponent(file).path)
    }
    return readable("model/model.bin") && readable("metadata.json")
      && (readable("sentencepiece.model") || readable("bpe.model"))
  }
  static func run(_ pair: Pair, text: String?) async throws -> String {
    guard let runtime, let helper, let models else { throw HelperError.launch }
    return try await HelperProcess.run(
      runtime, arguments: [
        "-IB", helper.path, text == nil ? "install" : "translate", key(pair), models.path,
      ], input: text, timeout: .seconds(text == nil ? 900 : 60))
  }
}
extension HelperError {
  var message: String {
    switch self {
    case .timedOut: "The offline translator timed out. Try again."
    case .launch, .failed(78): "Update the Argos runtime using the setup commands in the README."
    case .failed(70): "The offline language model couldn’t run."
    case .failed(75): "This sentence is too long. Try a shorter selection."
    case .failed(65): "The downloaded language model failed verification."
    case .failed(66): "The offline language model couldn’t be opened."
    case .failed(69): "Check your internet connection and try again."
    case .failed(73): "Check available disk space and try again."
    default: "The offline translator couldn’t complete the request."
    }
  }
}
