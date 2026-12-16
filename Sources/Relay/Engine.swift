import Foundation
import FoundationModels
import RelayCore
import Translation

struct Route {
  let status: LanguageAvailability.Status
  let strategy: TranslationSession.Strategy
  let needsIntelligence: Bool
  let legs: [Leg]
  nonisolated(nonsending) func translate(_ text: String, pair: Pair) async throws -> String {
    if legs.isEmpty {
      return try await pair.translate(text, enhanced: strategy == .highFidelity)
    }
    var result = text
    for leg in legs { result = try await leg.translate(result) }
    return result
  }
  init(
    standard: LanguageAvailability.Status, enhanced: LanguageAvailability.Status,
    ready: Bool, legs: [Leg] = []
  ) {
    let choice = TranslationRoute.choose(
      standard: standard, enhanced: enhanced, ready: ready, legs: legs.map(\.status))
    self.legs = choice == .offline ? legs : []
    strategy = choice == .enhanced ? .highFidelity : .lowLatency
    needsIntelligence = choice == .requiresIntelligence
    switch choice {
    case .standard: status = standard
    case .enhanced: status = enhanced
    case .offline: status = legs.allSatisfy { $0.status == .installed } ? .installed : .supported
    case .unavailable, .requiresIntelligence: status = .unsupported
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
      .union(Offline.enabled ? Offline.extra : [])
  }
  func route(_ item: Pair) async -> Route {
    let a = language(item.from)
    let b = language(item.to)
    let low = await standard.status(from: a, to: b)
    let intelligence = ready
    let high: LanguageAvailability.Status =
      low == .installed || (low == .supported && !intelligence)
      ? .unsupported : await enhanced.status(from: a, to: b)
    let apple = Route(standard: low, enhanced: high, ready: intelligence)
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
    return Route(standard: low, enhanced: high, ready: intelligence, legs: legs)
  }
}


extension Pair {
  func translate(_ text: String, enhanced: Bool = false) async throws -> String {
    try await TranslationSession(
      installedSource: language(from), target: language(to),
      preferredStrategy: enhanced ? .highFidelity : .lowLatency
    ).translate(text).targetText
  }
}
