@preconcurrency import ApplicationServices
import AppKit
import RelayCore

extension Target {
  var explicitSelection: String? {
    if let draft { return draft.scope == .selection ? draft.text : nil }
    if Self.attribute(field, kAXRoleAttribute) as? String == "AXWebArea" {
      return selection.isEmpty ? nil : selection
    }
    return Self.attribute(field, kAXSelectedTextAttribute) as? String
  }

  static func hoveredText(in app: NSRunningApplication?, at point: CGPoint?) -> String? {
    guard AXIsProcessTrusted(), let point else { return nil }
    var hit: AXUIElement?
    guard AXUIElementCopyElementAtPosition(
      AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit
    ) == .success, let hit else { return nil }
    var owner: pid_t = 0
    guard AXUIElementGetPid(hit, &owner) == .success, owner > 0, owner != getpid()
    else { return nil }
    #if DEBUG
      if Diagnostics.integration && owner != app?.processIdentifier { return nil }
    #endif

    return hoveredText(from: hit, at: point, owner: owner)
  }

  static func hoveredText(from hit: AXUIElement, at point: CGPoint, owner: pid_t) -> String? {
    func readable(_ element: AXUIElement) -> Bool {
      var pid: pid_t = 0
      return AXUIElementGetPid(element, &pid) == .success && pid == owner
        && attribute(element, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole
        && attribute(element, "AXProtectedContent") as? Bool != true
        && attribute(element, "AXEditable") as? Bool != true
        && attribute(element, "AXHidden") as? Bool != true
    }

    // A native app may expose a message as a read-only terminal group with a
    // text value, rather than AXStaticText. Do not read values on layout groups.
    func terminalGroupText(_ element: AXUIElement) -> String? {
      guard attribute(element, kAXFocusedAttribute) as? Bool != true,
        !Self.canSet(element, kAXValueAttribute),
        !Self.canSet(element, kAXSelectedTextAttribute),
        (attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []).isEmpty,
        (attribute(element, "AXVisibleChildren") as? [AXUIElement] ?? []).isEmpty
      else { return nil }
      // A group description is narration, not the element's displayed text.
      return textBlock(textValue(element))
    }

    func inlineValue(_ element: AXUIElement) -> String? {
      if let value = textValue(element), !value.isEmpty { return value }
      return attribute(element, kAXTitleAttribute) as? String
    }

    func staticText(_ element: AXUIElement) -> String? { textBlock(inlineValue(element)) }

    // Keep whitespace from the source runs. Joining with inserted spaces would
    // separate punctuation and break scripts that don't put spaces between words.
    func paragraph(_ element: AXUIElement, children: [AXUIElement]) -> String? {
      var remaining = 32
      func fragments(_ element: AXUIElement, depth: Int) -> [String]? {
        remaining -= 1
        guard remaining >= 0, readable(element), depth <= 5 else { return nil }
        let role = attribute(element, kAXRoleAttribute) as? String
        if role == kAXStaticTextRole { return inlineValue(element).map { [$0] } ?? [] }
        guard role == kAXGroupRole || role == "AXLink" else { return nil }
        let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
        if children.isEmpty { return inlineValue(element).map { [$0] } ?? [] }
        return collect(children, depth: depth + 1)
      }
      func collect(_ children: [AXUIElement], depth: Int) -> [String]? {
        guard children.count <= remaining else { return nil }
        var result: [String] = []
        for child in children {
          guard let text = fragments(child, depth: depth) else { return nil }
          result += text
        }
        return result
      }
      if children.isEmpty { return staticText(element) }
      return textBlock(collect(children, depth: 0)?.joined())
    }

    func inlineParagraph(_ element: AXUIElement) -> String? {
      guard let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement],
        (2...20).contains(children.count) else { return nil }
      let roles = children.map { attribute($0, kAXRoleAttribute) as? String }
      // Some accessibility trees flatten a paragraph into a plain group of text
      // and link runs. Never treat a block with nested layout or controls as prose.
      guard roles.contains("AXLink"), roles.contains(kAXStaticTextRole),
        roles.allSatisfy({ $0 == kAXStaticTextRole || $0 == "AXLink" })
      else { return nil }
      return paragraph(element, children: children)
    }

    func semanticParagraph(_ element: AXUIElement) -> String? {
      paragraph(element, children: attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [])
    }

    func containsPoint(_ element: AXUIElement) -> Bool {
      guard let position = attribute(element, kAXPositionAttribute),
        let size = attribute(element, kAXSizeAttribute),
        CFGetTypeID(position) == AXValueGetTypeID(),
        CFGetTypeID(size) == AXValueGetTypeID()
      else { return false }
      var origin = CGPoint.zero
      var extent = CGSize.zero
      guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
        AXValueGetValue(size as! AXValue, .cgSize, &extent)
      else { return false }
      return CGRect(origin: origin, size: extent).contains(point)
    }

    func readOnlyParagraph(_ element: AXUIElement) -> String? {
      guard !Self.canSet(element, kAXValueAttribute),
        !Self.canSet(element, kAXSelectedTextAttribute)
      else { return nil }
      var location = point
      guard let position = AXValueCreate(.cgPoint, &location) else { return nil }
      var raw: CFTypeRef?
      guard AXUIElementCopyParameterizedAttributeValue(
        element, kAXRangeForPositionParameterizedAttribute as CFString, position, &raw
      ) == .success, let raw, CFGetTypeID(raw) == AXValueGetTypeID()
      else { return nil }
      var range = CFRange()
      guard AXValueGetValue(raw as! AXValue, .cfRange, &range), range.length > 0 else { return nil }
      var bounds: CFTypeRef?
      guard AXUIElementCopyParameterizedAttributeValue(
        element, kAXBoundsForRangeParameterizedAttribute as CFString, raw, &bounds
      ) == .success, let bounds, CFGetTypeID(bounds) == AXValueGetTypeID()
      else { return nil }
      var rect = CGRect.zero
      guard AXValueGetValue(bounds as! AXValue, .cgRect, &rect), rect.contains(point),
        let value = textValue(element)
      else { return nil }
      return HoverText.paragraph(in: value, at: range.location)
    }

    // Native conversation views can return a wrapper instead of the message text.
    // Follow only visible descendants whose bounds actually contain the pointer.
    let containers: Set<String> = [
      kAXGroupRole, kAXScrollAreaRole, kAXRowRole, kAXListRole, kAXTableRole,
      "AXLayoutItem", "AXLayoutArea", "AXCell", "AXUnknown",
    ]
    let deadline = ContinuousClock().now + .milliseconds(180)
    func textUnderContainer(_ root: AXUIElement) -> String? {
      var budget = 96
      var matches: [String] = []
      var complete = true
      func visit(_ element: AXUIElement, depth: Int) {
        guard complete, matches.count < 2 else { return }
        budget -= 1
        guard budget >= 0, ContinuousClock().now < deadline else {
          complete = false
          return
        }
        guard (depth == 0 || containsPoint(element)), readable(element) else { return }
        guard depth <= 10 else { complete = false; return }
        let role = attribute(element, kAXRoleAttribute) as? String ?? ""
        let text: String?
        switch role {
        case kAXStaticTextRole, "AXLink": text = staticText(element)
        case "AXParagraph": text = semanticParagraph(element)
        case kAXTextAreaRole, kAXTextFieldRole: text = readOnlyParagraph(element)
        case kAXGroupRole where
          (attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []).isEmpty:
          text = terminalGroupText(element)
        default:
          guard containers.contains(role) else { return }
          let children = attribute(element, "AXVisibleChildren") as? [AXUIElement]
          let visible = children.flatMap { $0.isEmpty ? nil : $0 }
            ?? (attribute(element, kAXChildrenAttribute) as? [AXUIElement]) ?? []
          guard visible.count <= budget else { complete = false; return }
          for child in visible { visit(child, depth: depth + 1) }
          return
        }
        if let text { matches.append(text) }
      }
      visit(root, depth: 0)
      return complete && matches.count == 1 ? matches.first : nil
    }

    let hitRole = attribute(hit, kAXRoleAttribute) as? String
    let inlineHit = hitRole == kAXStaticTextRole || hitRole == "AXLink"
    var candidate: String?
    var node: AXUIElement? = hit
    for _ in 0..<7 {
      guard let current = node else { break }
      guard readable(current) else { return nil }
      let role = attribute(current, kAXRoleAttribute) as? String ?? ""
      let subrole = attribute(current, kAXSubroleAttribute) as? String ?? ""
      if role == kAXComboBoxRole { return nil }
      if role == kAXTextAreaRole || role == kAXTextFieldRole {
        return readOnlyParagraph(current)
      }
      if role == kAXWindowRole || role == "AXWebArea" || role == kAXApplicationRole { break }
      if candidate == nil && (role == kAXStaticTextRole || role == "AXLink") {
        candidate = staticText(current)
      }
      if candidate == nil && CFEqual(current, hit) && containers.contains(role) {
        candidate = textUnderContainer(current)
      }
      if role == "AXParagraph" || subrole == "AXParagraph" {
        return semanticParagraph(current) ?? candidate
      }
      if role == kAXGroupRole && (inlineHit || candidate != nil || CFEqual(current, hit)),
        let block = inlineParagraph(current) {
        return block
      }
      node = element(current, kAXParentAttribute)
    }
    return candidate
  }

  static func textBlock(_ text: String?) -> String? { HoverText.block(text) }
}
