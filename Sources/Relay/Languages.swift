import AppKit
import NaturalLanguage

func language(_ code: String) -> Locale.Language {
  .init(identifier: code == "ar" ? "ar-SA" : code)
}
func canonical(_ lang: Locale.Language) -> String {
  if lang.languageCode?.identifier == "pt", lang.region?.identifier == "BR" { return "pt-BR" }
  switch lang.minimalIdentifier {
  case "zh-Hant", "zh-TW", "zh-HK": return "zh-Hant"
  case "zh", "zh-Hans": return "zh-Hans"
  case "pt-BR": return "pt-BR"
  default: return lang.languageCode?.identifier ?? lang.minimalIdentifier
  }
}
func name(_ code: String) -> String {
  switch code {
  case "ar": return "Arabic"
  case "nb": return "Norwegian Bokmål"
  case "zh-Hans": return "Chinese (Simplified)"
  case "zh-Hant": return "Chinese (Traditional)"
  default: return Locale.current.localizedString(forIdentifier: code) ?? code
  }
}
func rtl(_ code: String) -> Bool { language(code).characterDirection == .rightToLeft }
struct Pair: Hashable {
  let from: String
  let to: String
  func status() -> ModelAvailability {
    Engines().route(self).status
  }
}

@MainActor enum LanguageDetector {
  // One word often has several plausible languages. Only break a weak tie
  // with a word recognized by the user's configured input dictionary.
  static func detect(_ text: String, preferred: String) -> String {
    guard !text.isEmpty else { return "" }
    let recognizer = NLLanguageRecognizer()
    recognizer.processString(text)
    let guess = recognizer.dominantLanguage
    let code = guess.map { canonical(language($0.rawValue)) } ?? ""
    let word = text.trimmingCharacters(in: .punctuationCharacters)
    guard code != preferred, word.count <= 60, !word.isEmpty,
      word.range(of: #"^\p{Latin}+$"#, options: .regularExpression) != nil
    else { return code }
    let hypotheses = recognizer.languageHypotheses(withMaximum: 3)
    let confidence = guess.flatMap { hypotheses[$0] } ?? 0
    guard confidence < 0.55 else { return code }
    let checker = NSSpellChecker.shared
    func recognizes(_ id: String) -> Bool {
      let base = language(id).languageCode?.identifier ?? id
      guard
        let dict = [id.replacingOccurrences(of: "-", with: "_"), base].first(
          where: checker.availableLanguages.contains)
      else { return false }
      return checker.checkSpelling(
        of: word, startingAt: 0, language: dict, wrap: false,
        inSpellDocumentWithTag: 0, wordCount: nil
      ).length == 0
    }
    if confidence >= 0.4 && recognizes(code)
      && hypotheses[NLLanguage(rawValue: preferred)] == nil
    {
      return code
    }
    return recognizes(preferred) ? preferred : code
  }
}
