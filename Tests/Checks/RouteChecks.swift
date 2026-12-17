import RelayCore

func checkRoutes() {
  let routes = [["en_ru"], ["ru_en", "en_he"], ["en_ru"]]
  precondition(TranslationRoute.missingPacks(routes, installed: { $0 == "en_he" }) == ["en_ru", "ru_en"])
  precondition(TranslationRoute.missingPacks(routes, installed: { $0 != "ru_en" }) == ["ru_en"])
  precondition(TranslationRoute.missingPacks(routes, installed: { _ in true }).isEmpty)
  let packages: Set<String> = ["en_zh", "zh_en", "en_he", "he_en", "pb_en", "en_pb", "ar_es"]
  precondition(TranslationRoute.keys(from: "en", to: "zh", available: packages) == ["en_zh"])
  precondition(TranslationRoute.keys(from: "zh", to: "en", available: packages) == ["zh_en"])
  precondition(TranslationRoute.keys(from: "zh", to: "he", available: packages) == ["zh_en", "en_he"])
  precondition(TranslationRoute.keys(from: "he", to: "pb", available: packages) == ["he_en", "en_pb"])
  precondition(TranslationRoute.keys(from: "ar", to: "es", available: packages) == ["ar_es"])
  precondition(TranslationRoute.keys(from: "es", to: "ar", available: packages).isEmpty)
  precondition(TranslationRoute.keys(from: "en", to: "en", available: packages).isEmpty)
}
