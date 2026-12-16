import Foundation
import RelayCore
import XCTest

final class CoreTests: XCTestCase {
  func test_preferences() throws {
    var p = Preferences()
    XCTAssert(p.source == "en" && p.reader == "en")
    XCTAssert(
      p.choices(Set(languages).subtracting(["fa"])) == [
        "ar", "de", "it", "es", "pt", "ru", "he", "zh-Hans",
      ])
    p.toggle("ar")
    p.source = "de"
    XCTAssert(p.choices(["de", "ar", "en"]) == ["en"])
    p.toggle("ar")
    p.destination = "it"
    XCTAssert(try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(p)) == p)
  }
  func test_stale() {
    var s = State()
    let a = s.start(false)
    let b = s.start(false)
    s.finish(.ready("old"), for: a)
    XCTAssert(s.preview == .waiting)
    for v in [Preview.download, .unsupported, .failed] {
      s.finish(v, for: b)
      XCTAssert(s.preview.output == nil)
    }
    s.finish(.ready("ok"), for: b)
    XCTAssert(s.preview.output == "ok")
    _ = s.start(true)
    XCTAssert(s.preview.output == nil)
  }
  func test_insertion() {
    for i in 0..<16 {
      XCTAssert(
        safeInsertion(
          active: i & 1 > 0, sameField: i & 2 > 0, sameRange: i & 4 > 0, current: i & 8 > 0)
          == (i == 15))
    }
  }
}
