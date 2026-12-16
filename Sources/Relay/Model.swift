import NaturalLanguage
import RelayCore
import SwiftUI
import Translation

@MainActor final class Model: ObservableObject {
  let smoke =
    Diagnostics.offscreen || Diagnostics.integration
  @Published var prefs =
    (UserDefaults.standard.data(forKey: "preferences").flatMap {
      try? JSONDecoder().decode(Preferences.self, from: $0)
    }) ?? Preferences()
  {
    didSet {
      if !smoke {
        UserDefaults.standard.set(try? JSONEncoder().encode(prefs), forKey: "preferences")
      }
      if prefs.readKey != oldValue.readKey || prefs.writeKey != oldValue.writeKey { bind() }
      if prefs.source != oldValue.source || prefs.reader != oldValue.reader
        || prefs.destination != oldValue.destination
      {
        update()
        refresh()
      }
    }
  }
  @Published var history =
    (UserDefaults.standard.data(forKey: "languageHistory").flatMap {
      try? JSONDecoder().decode(LanguageHistory.self, from: $0)
    }) ?? LanguageHistory()
  @Published var captureMiss = false
  @Published var available = [String]()
  @Published var statuses = [Pair: LanguageAvailability.Status]()
  @Published var needsIntelligence = Set<Pair>()
  private var routes = [Pair: Route]()
  private var preparing: Pair?
  @Published var read = false
  @Published var input = ""
  @Published var detected = ""
  @Published private(set) var sourceOverride: String?
  @Published var state = State()
  @Published var issue = ""
  @Published var shortcutError = ""
  @Published var trusted = false
  @Published var target: Target?
  @Published var query = ""
  @Published var downloading: Pair?
  @Published var retry: Pair?
  @Published var download: TranslationSession.Configuration?
  private var job: Task<Void, Never>?
  private var scan: Task<Void, Never>?
  private let shortcuts = Shortcuts()
  var source: String { read ? (sourceOverride ?? detected) : prefs.source }
  var output: String { history.output(read: read, source: source, defaults: prefs) }
  var pair: Pair { Pair(from: source, to: output) }
  var destinations: [String] {
    available.filter { $0 != source && statuses[Pair(from: source, to: $0)] == .installed }
  }
  func cataloguePairs(_ code: String) -> [Pair] {
    let readOutput = history.output(read: true, source: code, defaults: prefs)
    return [Pair(from: prefs.source, to: code), Pair(from: code, to: readOutput)].filter {
      $0.from != $0.to
    }
  }
  func missing(_ code: String) -> [Pair] {
    cataloguePairs(code).filter { statuses[$0] == .supported }
  }
  func select(_ code: String) {
    guard destinations.contains(code) else { return }
    history.select(code, read: read, source: source, defaults: prefs)
    if !smoke {
      UserDefaults.standard.set(try? JSONEncoder().encode(history), forKey: "languageHistory")
    }
    update()
  }
  func selectSource(_ code: String?) {
    guard read, code != sourceOverride else { return }
    sourceOverride = code
    update()
    refresh()
  }
  func requestAccess() {
    let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
    if !AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary) {
      NSWorkspace.shared.open(
        URL(
          string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
  }
  func bind() { shortcutError = shortcuts.bind([prefs.readKey, prefs.writeKey]) }
  func watchAvailability(settings: Bool = false) async {
    guard !smoke else { return }
    while !Task.isCancelled {
      do { try await Task.sleep(for: .seconds(10)) } catch { return }
      if scan == nil && (!settings || Controller.shared.displayedSettings?.isVisible == true) {
        refresh()
      }
    }
  }
  func refresh() {
    trusted = AXIsProcessTrusted()
    scan?.cancel()
    scan = Task {
      defer { if !Task.isCancelled { scan = nil } }
      let service = Engines()
      let codes = await service.languages()
      guard !Task.isCancelled else { return }
      let list = codes.sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
      if available != list { available = list }
      var next = [Pair: LanguageAvailability.Status]()
      var blocked = Set<Pair>()
      var modes = [Pair: Route]()
      for code in available {
        let pairs = [
          Pair(from: source, to: code), Pair(from: prefs.source, to: code),
          Pair(from: code, to: history.output(read: true, source: code, defaults: prefs)),
        ]
        for item in pairs where !item.from.isEmpty && item.from != item.to && next[item] == nil {
          let route = await service.route(item)
          guard !Task.isCancelled else { return }
          next[item] = route.status
          modes[item] = route
          if route.needsIntelligence { blocked.insert(item) }
        }
      }
      guard !Task.isCancelled else { return }
      let changed = statuses[pair] != next[pair]
      routes = modes
      if needsIntelligence != blocked { needsIntelligence = blocked }
      if statuses != next { statuses = next }
      if changed && !input.isEmpty { update() }
    }
  }
  func nextDownload(_ item: Pair) -> Leg? {
    routes[item]?.legs.first { $0.status == .supported }
  }
  func startDownload(_ item: Pair) {
    guard statuses[item] == .supported, downloading == nil, let route = routes[item] else {
      return
    }
    retry = nil
    downloading = item
    let next = route.legs.first { $0.status == .supported }
    let part = next?.pair ?? item
    if next?.local == true {
      Task {
        do { _ = try await Offline.run(part, text: nil) } catch { retry = item }
        downloading = nil
        refresh()
      }
      return
    }
    preparing = part
    download = .init(
      source: language(part.from), target: language(part.to), preferredStrategy: route.strategy)
  }
  func prepare(_ session: TranslationSession) async {
    guard let item = downloading else { return }
    do {
      try await session.prepareTranslation()
      let status = await (preparing ?? item).status()
      guard downloading == item else { return }
      if status != .installed { retry = item }
    } catch { retry = item }
    downloading = nil
    download = nil
    refresh()
  }
  func reset() {
    job?.cancel()
    captureMiss = false
    input = ""
    detected = ""
    sourceOverride = nil
    target = nil
    issue = ""
    _ = state.start(true)
  }
  // One word often has several plausible languages. Only break a weak tie
  // with a word recognized by the user's configured input dictionary.
  private func detect(_ text: String) -> String {
    guard !text.isEmpty else { return "" }
    let recognizer = NLLanguageRecognizer()
    recognizer.processString(text)
    let guess = recognizer.dominantLanguage
    let code = guess.map { canonical(language($0.rawValue)) } ?? ""
    let word = text.trimmingCharacters(in: .punctuationCharacters)
    guard code != prefs.source, word.count <= 60, !word.isEmpty,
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
      && hypotheses[NLLanguage(rawValue: prefs.source)] == nil
    {
      return code
    }
    return recognizes(prefs.source) ? prefs.source : code
  }
  func update() {
    job?.cancel()
    issue = ""
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let token = state.start(text.isEmpty)
    if !text.isEmpty { captureMiss = false }
    if read {
      let next = sourceOverride == nil ? detect(text) : detected
      if next != detected {
        detected = next
        refresh()
      }
    }
    guard !text.isEmpty else { return }
    let item = pair
    guard !item.from.isEmpty else {
      state.finish(.failed, for: token)
      return
    }
    guard item.from != item.to else {
      state.finish(.unsupported, for: token)
      return
    }
    job = Task {
      do {
        try await Task.sleep(for: .milliseconds(270))
        let route = await Engines().route(item)
        let status = route.status

        try Task.checkCancellation()
        guard token == state.version, item == pair else { return }
        routes[item] = route
        statuses[item] = status
        guard status == .installed else {
          state.finish(.download, for: token)
          return
        }
        let result = try await route.translate(text, pair: item)
        guard token == state.version, item == pair else { return }
        guard await item.status() == .installed else {
          state.finish(.download, for: token)
          refresh()
          return
        }
        guard token == state.version, item == pair else { return }
        state.finish(.ready(result), for: token)
      } catch {
        if token == state.version {
          state.finish(.failed, for: token)
          refresh()
        }
      }
    }
  }
}
