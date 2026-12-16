import Foundation

public let languages = ["ar", "en", "de", "it", "es", "pt", "ru", "he", "fa", "zh-Hans", "zh-Hant"]
public struct Preferences: Codable, Equatable {
  public var source = "en", reader = "en", destination = "ar"
  public var pins = Array(languages.dropLast())
  public var readKey = "R", writeKey = "W"
  public init() {}
  public func choices(_ supported: Set<String>) -> [String] {
    languages.filter { $0 != source && supported.contains($0) && pins.contains($0) }
  }
  public mutating func toggle(_ code: String) {
    if pins.contains(code) { pins.removeAll { $0 == code } } else { pins.append(code) }
  }
}
public enum Preview: Equatable {
  case idle, waiting, download, unsupported, failed
  case ready(String)
  public var output: String? {
    if case .ready(let value) = self { return value }
    return nil
  }
}
public struct State {
  public private(set) var version = 0
  public private(set) var preview = Preview.idle
  public init() {}
  public mutating func start(_ empty: Bool) -> Int {
    version += 1
    preview = empty ? .idle : .waiting
    return version
  }
  public mutating func finish(_ value: Preview, for token: Int) {
    if token == version { preview = value }
  }
}
public func safeInsertion(active: Bool, sameField: Bool, sameRange: Bool, current: Bool) -> Bool {
  active && sameField && sameRange && current
}

/// AX ranges are UTF-16 offsets. A caret means the draft, never the word under the cursor.
public struct Draft: Equatable {
  public enum Scope { case selection, field, caret }
  public let text: String
  public let scope: Scope
  public let range: NSRange
  private let value: String?
  public init?(selection: String, value: String?, range: NSRange, editable: Bool, secure: Bool) {
    guard !secure, range.location >= 0, range.length >= 0 else { return nil }
    if let value {
      guard range.location <= value.utf16.count, range.length <= value.utf16.count - range.location
      else { return nil }
    }
    self.range = range
    self.value = value
    if range.length > 0 {
      if let value {
        guard let span = Range(range, in: value), span.lowerBound.samePosition(in: value) != nil,
          span.upperBound.samePosition(in: value) != nil
        else { return nil }
        let selected = String(value[span])
        guard selection.isEmpty || selected == selection else { return nil }
        text = selected
      } else {
        guard selection.utf16.count == range.length else { return nil }
        text = selection
      }
      scope = .selection
    } else {
      guard selection.isEmpty, editable, let value else { return nil }
      text = value
      scope = value.isEmpty ? .caret : .field
    }
  }
  public func valueReplacingText(with replacement: String) -> String? {
    guard let value else { return nil }
    if scope == .field { return replacement }
    guard let span = Range(range, in: value), span.lowerBound.samePosition(in: value) != nil,
      span.upperBound.samePosition(in: value) != nil
    else { return nil }
    return value.replacingCharacters(in: span, with: replacement)
  }
}

/// Preferences persist language identifiers only. Reading overrides are scoped to the chosen default.
public struct LanguageHistory: Codable, Equatable {
  private var choices: [String: String] = [:]
  public init() {}
  private func key(read: Bool, source: String, defaults: Preferences) -> String {
    read ? "read/\(defaults.reader)/\(source)" : "compose/\(source)"
  }
  public mutating func select(_ code: String, read: Bool, source: String, defaults: Preferences) {
    guard !source.isEmpty, code != source else { return }
    choices[key(read: read, source: source, defaults: defaults)] = code
  }
  public func output(read: Bool, source: String, defaults: Preferences) -> String {
    choices[key(read: read, source: source, defaults: defaults)]
      ?? (read ? defaults.reader : defaults.destination)
  }
}
