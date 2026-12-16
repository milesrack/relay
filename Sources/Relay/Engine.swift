import Foundation
import FoundationModels
import Translation

struct Route {
  let status: LanguageAvailability.Status
  let strategy: TranslationSession.Strategy
  let needsIntelligence: Bool
  var legs = [Leg]()
  init(legs: [Leg]) {
    self.legs = legs
    strategy = .lowLatency
    needsIntelligence = false
    status = legs.allSatisfy { $0.status == .installed } ? .installed : .supported
  }
  func translate(_ text: String, pair: Pair) async throws -> String {
    if legs.isEmpty {
      return try await TranslationSession(
        installedSource: language(pair.from), target: language(pair.to), preferredStrategy: strategy
      ).translate(text).targetText
    }
    var result = text
    for leg in legs { result = try await leg.translate(result) }
    return result
  }
  init(standard: LanguageAvailability.Status, enhanced: LanguageAvailability.Status, ready: Bool) {
    if standard == .installed || (standard == .supported && (!ready || enhanced != .installed)) {
      status = standard
      strategy = .lowLatency
      needsIntelligence = false
    } else if enhanced != .unsupported {
      strategy = .highFidelity
      needsIntelligence = !ready
      status = ready ? enhanced : .unsupported
    } else {
      status = .unsupported
      strategy = .lowLatency
      needsIntelligence = false
    }
  }
}
struct Engines {
  let standard = LanguageAvailability(preferredStrategy: .lowLatency)
  let enhanced = LanguageAvailability(preferredStrategy: .highFidelity)
  var ready: Bool {
    if case .available = SystemLanguageModel.default.availability { return true }
    return false
  }
  func languages() async -> Set<String> {
    let base = await standard.supportedLanguages.map(canonical)
    return Set(base).union(await enhanced.supportedLanguages.map(canonical))
  }
  func route(_ item: Pair) async -> Route {
    let a = language(item.from)
    let b = language(item.to)
    let low = await standard.status(from: a, to: b)
    if low == .installed || (low == .supported && !ready) {
      return Route(standard: low, enhanced: .unsupported, ready: false)
    }
    let high = await enhanced.status(from: a, to: b)
    let apple = Route(standard: low, enhanced: high, ready: ready)
    guard apple.status != .installed, Offline.enabled,
      Offline.extra.contains(item.from) || Offline.extra.contains(item.to)
    else { return apple }
    var legs = [Leg]()
    for part in [Pair(from: item.from, to: "en"), Pair(from: "en", to: item.to)]
    where part.from != part.to {
      let local = Offline.extra.contains(part.from) || Offline.extra.contains(part.to)
      let status: LanguageAvailability.Status
      if local {
        status = Offline.installed(part) ? .installed : .supported
      } else {
        status = await standard.status(from: language(part.from), to: language(part.to))
      }
      guard status != .unsupported else { return apple }
      legs.append(Leg(pair: part, local: local, status: status))
    }
    return Route(legs: legs)
  }
}
