import AppKit
import SwiftUI

struct LanguageSearch: NSViewRepresentable {
  @Binding var query: String
  func makeCoordinator() -> Coordinator { Coordinator($query) }
  func makeNSView(context: Context) -> NSSearchField {
    let field = NSSearchField()
    field.identifier = NSUserInterfaceItemIdentifier("LanguageSearch")
    field.placeholderString = "Search languages"
    field.setAccessibilityLabel("Search languages")
    field.alignment = .left
    field.baseWritingDirection = .natural
    field.controlSize = .regular
    field.isBezeled = false
    (field.cell as? NSSearchFieldCell)?.searchButtonCell = nil
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.font = .systemFont(ofSize: NSFont.systemFontSize)
    field.sendsSearchStringImmediately = true
    field.maximumRecents = 0
    field.setContentHuggingPriority(.defaultLow, for: .horizontal)
    field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    field.delegate = context.coordinator
    field.target = context.coordinator
    field.action = #selector(Coordinator.changed(_:))
    return field
  }
  func updateNSView(_ field: NSSearchField, context: Context) {
    if field.stringValue != query && (field.currentEditor() as? NSTextView)?.hasMarkedText() != true
    {
      field.stringValue = query
    }
  }
  @MainActor final class Coordinator: NSObject, NSSearchFieldDelegate {
    let query: Binding<String>
    init(_ query: Binding<String>) { self.query = query }
    @objc func changed(_ field: NSSearchField) {
      if query.wrappedValue != field.stringValue { query.wrappedValue = field.stringValue }
    }
    func controlTextDidChange(_ note: Notification) {
      if let field = note.object as? NSSearchField { changed(field) }
    }
  }
}

final class RelaySettingsWindow: NSWindow {
  var search: NSSearchField? {
    func find(in view: NSView) -> NSSearchField? {
      if let field = view as? NSSearchField { return field }
      for child in view.subviews { if let field = find(in: child) { return field } }
      return nil
    }
    return contentView.flatMap { find(in: $0) }
  }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command,
      event.charactersIgnoringModifiers == "f", let search
    {
      makeFirstResponder(search)
      search.selectText(nil)
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
}
