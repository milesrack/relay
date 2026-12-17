@preconcurrency import ApplicationServices
import RelayCore
import SwiftUI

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
  @Published var statuses = [Pair: ModelAvailability]()
  private var routes = [Pair: Route]()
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
  @Published var downloading: String?
  @Published var retry: String?
  @Published private(set) var downloadError: String?
  private var downloadTask: Task<Void, Never>?
  private var downloadID: UUID?
  private var job: Task<Void, Never>?
  private var scan: Task<Void, Never>?
  private let shortcuts = Shortcuts()
  var source: String { read ? (sourceOverride ?? detected) : canonical(language(prefs.source)) }
  var output: String { canonical(language(history.output(read: read, source: source, defaults: prefs))) }
  var pair: Pair { Pair(from: source, to: output) }
  var destinations: [String] {
    available.filter { $0 != source && statuses[Pair(from: source, to: $0)] == .installed }
  }
  func cataloguePairs(_ code: String) -> [Pair] {
    let readOutput = canonical(language(history.output(read: true, source: code, defaults: prefs)))
    return [Pair(from: canonical(language(prefs.source)), to: code), Pair(from: code, to: readOutput)].filter {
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
      let codes = service.languages()
      guard !Task.isCancelled else { return }
      let list = codes.sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
      if available != list { available = list }
      var next = [Pair: ModelAvailability]()
      var modes = [Pair: Route]()
      for code in available {
        let pairs = [Pair(from: source, to: code)] + cataloguePairs(code)
        for item in pairs where !item.from.isEmpty && item.from != item.to && next[item] == nil {
          let route = service.route(item)
          guard !Task.isCancelled else { return }
          next[item] = route.status
          modes[item] = route
        }
      }
      guard !Task.isCancelled else { return }
      let changed = statuses[pair] != next[pair]
      routes = modes
      if statuses != next { statuses = next }
      if changed && !input.isEmpty { update() }
    }
  }
  func nextDownload(_ item: Pair) -> Pair? { routes[item]?.missing.first }

  func startDownload(_ code: String) {
    guard Offline.enabled, downloading == nil else { return }
    let requiredRoutes = cataloguePairs(code).compactMap { self.routes[$0]?.legs }
    let packs = TranslationRoute.missingPacks(requiredRoutes, installed: Offline.installed)
    guard !packs.isEmpty else { refresh(); return }
    let id = UUID()
    downloadError = nil
    retry = nil
    downloading = code
    downloadID = id
    downloadTask = Task {
      do {
        for pack in packs {
          try Task.checkCancellation()
          if !Offline.installed(pack) {
            _ = try await Offline.run(pack, text: nil)
            // If a later pack fails or is cancelled, retry only what remains.
            refresh()
          }
        }
        finishDownload(id)
      } catch is CancellationError {
        finishDownload(id)
      } catch {
        finishDownload(id, error: (error as? HelperError)?.message ?? "Download failed.")
      }
    }
  }

  func cancelDownload() {
    guard let id = downloadID else { return }
    downloadTask?.cancel()
    finishDownload(id)
  }

  private func finishDownload(_ id: UUID, error: String? = nil) {
    guard id == downloadID, let item = downloading else { return }
    downloadTask = nil
    downloadID = nil
    downloading = nil
    downloadError = error
    retry = error == nil ? nil : item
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
  func update() {
    job?.cancel()
    issue = ""
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let token = state.start(text.isEmpty)
    if !text.isEmpty { captureMiss = false }
    if read {
      let next = sourceOverride == nil ? LanguageDetector.detect(text, preferred: prefs.source) : detected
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
        let route = Engines().route(item)
        let status = route.status

        try Task.checkCancellation()
        guard token == state.version, item == pair else { return }
        routes[item] = route
        statuses[item] = status
        guard status == .installed else {
          state.finish(.download, for: token)
          return
        }
        let result = try await route.translate(text)
        guard token == state.version, item == pair else { return }
        guard item.status() == .installed else {
          state.finish(.download, for: token)
          refresh()
          return
        }
        guard token == state.version, item == pair else { return }
        state.finish(.ready(result), for: token)
      } catch {
        if token == state.version {
          if let failure = error as? HelperError { issue = failure.message }
          state.finish(.failed, for: token)
          refresh()
        }
      }
    }
  }
}
