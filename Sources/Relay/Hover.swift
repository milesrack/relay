@preconcurrency import ApplicationServices
import AppKit

extension Target {
  var explicitSelection: String? {
    if let draft { return draft.scope == .selection ? draft.text : nil }
    if Self.attribute(field, kAXRoleAttribute) as? String == "AXWebArea" {
      return selection.isEmpty ? nil : selection
    }
    return Self.attribute(field, kAXSelectedTextAttribute) as? String
  }

  static func hoveredText(in app: NSRunningApplication?, at point: CGPoint?) -> String? {
    guard AXIsProcessTrusted(), let point, let app, app != .current, app.isActive else {
      return nil
    }
    var hit: AXUIElement?
    guard AXUIElementCopyElementAtPosition(
      AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit
    ) == .success, let hit else { return nil }

    func readable(_ element: AXUIElement) -> Bool {
      var pid: pid_t = 0
      return AXUIElementGetPid(element, &pid) == .success && pid == app.processIdentifier
        && attribute(element, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole
        && attribute(element, "AXProtectedContent") as? Bool != true
        && attribute(element, "AXEditable") as? Bool != true
    }

    var candidate: String?
    var node: AXUIElement? = hit
    for _ in 0..<7 {
      guard let current = node else { break }
      guard readable(current) else { return nil }
      let role = attribute(current, kAXRoleAttribute) as? String ?? ""
      let subrole = attribute(current, kAXSubroleAttribute) as? String ?? ""
      if [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role) { return nil }
      if role == kAXWindowRole || role == "AXWebArea" || role == kAXApplicationRole { break }
      if candidate == nil && role == kAXStaticTextRole {
        candidate = textBlock(attribute(current, kAXValueAttribute) as? String)
      }
      if role == "AXParagraph" || subrole == "AXParagraph" {
        let block = textBlock(attribute(current, kAXValueAttribute) as? String)
        if let block { candidate = block }
      }
      node = element(current, kAXParentAttribute)
    }
    return candidate
  }

  static func textBlock(_ text: String?) -> String? {
    guard let text else { return nil }
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return !trimmed.isEmpty && trimmed.utf16.count <= 4_000 ? trimmed : nil
  }
}
