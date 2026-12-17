import Foundation

public enum HoverText {
  public static func block(_ text: String?) -> String? {
    guard let text else { return nil }
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.utf16.count <= 4_000,
      !trimmed.contains("\u{fffc}")
    else { return nil }
    return trimmed
  }

  public static func paragraph(in text: String, at location: Int) -> String? {
    let value = text as NSString
    guard location >= 0, location < value.length else { return nil }
    let character = value.character(at: location)
    guard ![10, 13, 0x2028, 0x2029].contains(character) else { return nil }
    let range = value.paragraphRange(for: NSRange(location: location, length: 0))
    guard range.length <= 4_002 else { return nil }
    return block(value.substring(with: range))
  }
}
