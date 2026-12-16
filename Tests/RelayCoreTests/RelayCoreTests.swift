import Foundation
import RelayCore
import XCTest

final class CoreTests: XCTestCase {
  func testLegacyPreferencesRetainShortcutsAndLanguages() throws {
    let json = #"{"source":"de","reader":"es","destination":"he","readKey":"T","writeKey":"G","pins":["it"]}"#
    let prefs = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))
    XCTAssertEqual([prefs.source, prefs.reader, prefs.destination], ["de", "es", "he"])
    XCTAssertEqual([prefs.readKey, prefs.writeKey], ["T", "G"])
  }

  func testReplacementPreservesSurroundingText() {
    for selection in ["a", "e\u{301}", "👩🏽‍💻", "שלום", "مرحبا"] {
      let original = "🌎 " + selection + "!"
      let range = (original as NSString).range(of: selection)
      let draft = Draft(selection: selection, value: original, range: range, editable: true, secure: false)
      XCTAssertEqual(draft?.valueReplacingText(with: "OK"), "🌎 OK!")
      XCTAssertNil(Draft(selection: "stale", value: original, range: range, editable: true, secure: false))
    }
  }
}
