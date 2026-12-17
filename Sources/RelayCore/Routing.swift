public enum TranslationRoute {
  public static func missingPacks<Pack: Hashable>(
    _ routes: [[Pack]], installed: (Pack) -> Bool
  ) -> [Pack] {
    var seen = Set<Pack>()
    return routes.joined().filter { seen.insert($0).inserted && !installed($0) }
  }

  public static func keys(from: String, to: String, available: Set<String>) -> [String] {
    guard from != to else { return [] }
    let direct = from + "_" + to
    if available.contains(direct) { return [direct] }
    let first = from + "_en", second = "en_" + to
    return available.contains(first) && available.contains(second) ? [first, second] : []
  }
}
