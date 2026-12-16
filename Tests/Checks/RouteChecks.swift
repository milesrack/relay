import RelayCore
import Translation

func checkRoutes() {
  typealias Status = LanguageAvailability.Status
  let states: [Status] = [.installed, .supported, .unsupported]
  for ready in [true, false] {
    for low in states {
      for high in states {
        func choose(_ legs: [Status]) -> TranslationRoute {
          TranslationRoute.choose(standard: low, enhanced: high, ready: ready, legs: legs)
        }
        let direct = choose([])
        precondition(
          (direct == .requiresIntelligence)
            == (!ready && low == .unsupported && high != .unsupported))
        precondition(choose([.installed, .unsupported]) == direct)
        precondition(choose([.unsupported, .installed]) == direct)
        let installed: TranslationRoute =
          low == .installed ? .standard : (ready && high == .installed ? .enhanced : .offline)
        precondition(choose([.installed]) == installed)
        precondition(choose([.installed, .installed]) == installed)
        let downloadable: TranslationRoute =
          low != .unsupported || (ready && high != .unsupported)
          ? direct : .offline
        precondition(choose([.installed, .supported]) == downloadable)
        precondition(choose([.supported, .installed]) == downloadable)
      }
    }
  }
}
