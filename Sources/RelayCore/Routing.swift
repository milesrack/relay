import Translation

/// Prefer an installed direct translation. Offer a download only if no route is ready.
public enum TranslationRoute: Equatable {
  case standard, enhanced, offline, requiresIntelligence, unavailable

  public static func choose(
    standard: LanguageAvailability.Status, enhanced: LanguageAvailability.Status,
    ready: Bool, legs: [LanguageAvailability.Status] = []
  ) -> Self {
    if standard == .installed { return .standard }
    if ready && enhanced == .installed { return .enhanced }
    let viable = !legs.isEmpty && legs.allSatisfy { $0 == .supported || $0 == .installed }
    if viable && legs.allSatisfy({ $0 == .installed }) { return .offline }
    if standard == .supported { return .standard }
    if ready && enhanced == .supported { return .enhanced }
    if viable { return .offline }
    return enhanced == .unsupported ? .unavailable : .requiresIntelligence
  }
}
