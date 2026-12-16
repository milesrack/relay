import NaturalLanguage
import RelayCore
import SwiftUI
import Translation

func language(_ code: String) -> Locale.Language {
  .init(identifier: code == "ar" ? "ar-SA" : code)
}
func canonical(_ lang: Locale.Language) -> String {
  switch lang.minimalIdentifier {
  case "ar-SA": return "ar"
  case "zh": return "zh-Hans"
  case "zh-TW": return "zh-Hant"
  default: return lang.minimalIdentifier
  }
}
func name(_ code: String) -> String {
  switch code {
  case "ar": return "Arabic (Saudi Arabia)"
  case "zh-Hans": return "Chinese (Simplified)"
  case "zh-Hant": return "Chinese (Traditional)"
  default: return Locale.current.localizedString(forIdentifier: code) ?? code
  }
}
func rtl(_ code: String) -> Bool { language(code).characterDirection == .rightToLeft }
struct Pair: Hashable {
  let from: String
  let to: String
  func status() async -> LanguageAvailability.Status {
    await Engines().route(self).status
  }
}
