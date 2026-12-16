import Foundation
import RelayCore

func test_preferences() throws {
  var p = Preferences()
  precondition(p.source == "en" && p.reader == "en")
  precondition(
    p.choices(Set(languages).subtracting(["fa"])) == [
      "ar", "de", "it", "es", "pt", "ru", "he", "zh-Hans",
    ])
  p.toggle("ar")
  p.source = "de"
  precondition(p.choices(["de", "ar", "en"]) == ["en"])
  p.toggle("ar")
  p.destination = "it"
  let saved = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(p))
  precondition(saved == p)
}
func test_stale() {
  var s = State()
  let a = s.start(false)
  let b = s.start(false)
  s.finish(.ready("old"), for: a)
  precondition(s.preview == .waiting)
  for v in [Preview.download, .unsupported, .failed] {
    s.finish(v, for: b)
    precondition(s.preview.output == nil)
  }
  s.finish(.ready("ok"), for: b)
  precondition(s.preview.output == "ok")
  _ = s.start(true)
  precondition(s.preview.output == nil)
}
func test_insertion() {
  for i in 0..<16 {
    precondition(
      safeInsertion(
        active: i & 1 > 0, sameField: i & 2 > 0, sameRange: i & 4 > 0, current: i & 8 > 0)
        == (i == 15))
  }
}
try test_preferences()
test_stale()
test_insertion()
let full = Draft(
  selection: "", value: "Hi 🌎", range: NSRange(location: 2, length: 0), editable: true,
  secure: false)!
precondition(
  full.scope == .field && full.text == "Hi 🌎"
    && full.valueReplacingText(with: "Bonjour") == "Bonjour")
let range = NSRange(location: 3, length: 2)
let part = Draft(selection: "🌎", value: "Hi 🌎!", range: range, editable: true, secure: false)!
precondition(part.scope == .selection && part.valueReplacingText(with: "there") == "Hi there!")
precondition(
  part != Draft(selection: "🌎", value: "Yo 🌎!", range: range, editable: true, secure: false))
precondition(
  Draft(selection: "", value: "secret", range: range, editable: true, secure: true) == nil)
precondition(
  Draft(
    selection: "", value: "document", range: NSRange(location: 1, length: 0), editable: false,
    secure: false) == nil)
precondition(
  Draft(
    selection: "", value: "", range: NSRange(location: 0, length: 0), editable: true, secure: false)?
    .scope == .caret)
precondition(
  Draft(
    selection: "", value: "Hi 🌎", range: NSRange(location: 3, length: 1), editable: true,
    secure: false) == nil)
print("Relay checks passed")
var history = LanguageHistory()
let defaults = Preferences()
history.select("de", read: false, source: "en", defaults: defaults)
history.select("es", read: true, source: "en", defaults: defaults)
let restored = try JSONDecoder().decode(LanguageHistory.self, from: JSONEncoder().encode(history))
precondition(restored.output(read: true, source: "en", defaults: defaults) == "es")
precondition(restored.output(read: false, source: "en", defaults: defaults) == "de")
precondition(restored.output(read: true, source: "de", defaults: defaults) == "en")
print("Independent per-source history round trip passed")

checkRoutes()
try await checkProcesses()
