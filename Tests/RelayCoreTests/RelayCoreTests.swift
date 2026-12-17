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

  func testWholeNativeDraftCanUseSelectionOnlyEditor() throws {
    let draft = try XCTUnwrap(Draft(
      selection: "", value: "🌎 hello", range: NSRange(location: 2, length: 0),
      editable: true, secure: false))
    XCTAssertEqual(draft.wholeFieldRange, NSRange(location: 0, length: 8))
  }

  func testDifferentWindowRejectsReplacement() {
    XCTAssertFalse(safeInsertion(
      active: true, sameWindow: false, sameField: true, sameRange: true, current: true))
  }

  func testHoverUsesOnlyTheParagraphContainingTheGlyph() {
    let transcript = "First message.\nمرحبا 👩🏽‍💻 — next message.\nLast one."
    let text = transcript as NSString
    let location = text.range(of: "👩🏽‍💻").location
    XCTAssertEqual(HoverText.paragraph(in: transcript, at: location), "مرحبا 👩🏽‍💻 — next message.")
    XCTAssertNil(HoverText.paragraph(in: transcript, at: NSNotFound))
    XCTAssertNil(HoverText.paragraph(in: transcript, at: text.length))
    XCTAssertNil(HoverText.paragraph(in: transcript, at: text.range(of: "\n").location))
    XCTAssertNil(HoverText.paragraph(in: String(repeating: "x", count: 4001), at: 1))
  }

  func testBoundsAndAttachmentSafeDrafts() {
    XCTAssertNil(HoverText.block(" \n "))
    XCTAssertEqual(HoverText.block("  مرحبا  "), "مرحبا")
    XCTAssertNil(HoverText.block("attachment \u{fffc}"))
  }
}
