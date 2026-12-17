import Foundation
import RelayCore

enum ModelAvailability: Equatable {
  case installed, supported, unsupported
}

struct Route {
  let legs: [Pair]
  let missing: [Pair]
  let status: ModelAvailability

  init(legs: [Pair], installed: (Pair) -> Bool, enabled: Bool) {
    self.legs = legs
    missing = legs.filter { !installed($0) }
    status = legs.isEmpty ? .unsupported : enabled && missing.isEmpty ? .installed : .supported
  }

  nonisolated(nonsending) func translate(_ text: String) async throws -> String {
    var result = text
    for leg in legs {
      try Task.checkCancellation()
      result = try await Offline.run(leg, text: result)
    }
    return result
  }
}

struct Engines {
  func languages() -> Set<String> { Offline.languages }

  func route(_ item: Pair) -> Route {
    let keys = TranslationRoute.keys(
      from: Offline.modelCode(item.from), to: Offline.modelCode(item.to),
      available: Offline.catalogue)
    let legs = keys.compactMap { key -> Pair? in
      let codes = key.split(separator: "_")
      guard codes.count == 2 else { return nil }
      return Pair(from: Offline.appCode(String(codes[0])), to: Offline.appCode(String(codes[1])))
    }
    return Route(legs: legs, installed: Offline.installed, enabled: Offline.enabled)
  }
}
