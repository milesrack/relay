import Carbon
import Cocoa
import RelayCore

@MainActor
struct Target {
  let app: NSRunningApplication
  let field: AXUIElement
  let draft: Draft?
  let selection: String
  var webField = false
  var initialText: String { draft?.text ?? selection }
  static func attribute(_ field: AXUIElement, _ key: String) -> CFTypeRef? {
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(field, key as CFString, &result) == .success else {
      return nil
    }
    return result
  }
  static func element(_ field: AXUIElement, _ key: String) -> AXUIElement? {
    guard let raw = attribute(field, key), CFGetTypeID(raw) == AXUIElementGetTypeID() else {
      return nil
    }
    return (raw as! AXUIElement)
  }
  static func capture(_ app: NSRunningApplication?) -> Target? {
    guard AXIsProcessTrusted(), let app, !app.isTerminated, app != .current, app.isActive else {
      return nil
    }
    let root = AXUIElementCreateApplication(app.processIdentifier)
    let system = AXUIElementCreateSystemWide()
    guard
      // A nonactivating Relay panel owns system focus while the source app remains active.
      let field = element(root, kAXFocusedUIElementAttribute)
        ?? element(system, kAXFocusedUIElementAttribute)
    else { return nil }
    return inspect(app, field)
  }
  static func inspect(_ app: NSRunningApplication, _ focused: AXUIElement) -> Target? {
    var node: AXUIElement? = focused
    var chain = [AXUIElement]()
    for _ in 0..<5 {
      guard let field = node else { break }
      var pid: pid_t = 0
      guard AXUIElementGetPid(field, &pid) == .success, pid == app.processIdentifier,
        attribute(field, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
        attribute(field, "AXProtectedContent") as? Bool != true
      else { return nil }
      chain.append(field)
      node = element(field, kAXParentAttribute)
    }
    for field in chain {
      let role = attribute(field, kAXRoleAttribute) as? String ?? ""
      let textRole = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role)
      let editable =
        textRole
        && (canSet(field, kAXValueAttribute) || canSet(field, kAXSelectedTextAttribute)
          || attribute(field, "AXEditable") as? Bool == true)
      var selected = attribute(field, kAXSelectedTextAttribute) as? String ?? ""
      var range: NSRange?
      if let raw = attribute(field, kAXSelectedTextRangeAttribute),
        CFGetTypeID(raw) == AXValueGetTypeID()
      {
        var r = CFRange()
        if AXValueGetValue(raw as! AXValue, .cfRange, &r), r.location >= 0, r.length >= 0 {
          range = NSRange(location: r.location, length: r.length)
          if selected.isEmpty && r.length > 0 {
            var result: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(
              field, kAXStringForRangeParameterizedAttribute as CFString, raw, &result) == .success
            {
              selected = result as? String ?? ""
            }
          }
        }
      }
      // Safari exposes static page selections through text markers, not AXSelectedText.
      // Keep page selections read-only even when the browser reports a writable range.
      if role == "AXWebArea" {
        if selected.isEmpty, let markers = attribute(field, "AXSelectedTextMarkerRange") {
          var result: CFTypeRef?
          if AXUIElementCopyParameterizedAttributeValue(
            field, "AXStringForTextMarkerRange" as CFString, markers, &result) == .success
          {
            selected = result as? String ?? ""
          }
        }
        guard !selected.isEmpty else { return nil }
        return Target(app: app, field: field, draft: nil, selection: selected)
      }
      // Never use a window, document or web page's entire contents as a draft.
      let value = editable ? attribute(field, kAXValueAttribute) as? String : nil
      let draft = range.flatMap {
        Draft(selection: selected, value: value, range: $0, editable: editable, secure: false)
      }
      if draft != nil || !selected.isEmpty || editable {
        return Target(
          app: app, field: field, draft: draft,
          selection: selected.isEmpty && range == nil ? value ?? "" : selected,
          webField: textRole
            && chain.contains { attribute($0, kAXRoleAttribute) as? String == "AXWebArea" })
      }
    }
    return nil
  }
  static func canSet(_ field: AXUIElement, _ key: String) -> Bool {
    var flag: DarwinBoolean = false
    return AXUIElementIsAttributeSettable(field, key as CFString, &flag) == .success
      && flag.boolValue
  }
  private var writeKey: String? {
    guard let draft else { return nil }
    // WebKit can acknowledge AXSelectedText without editing a textarea.
    // Use the verified value snapshot only for a plain HTML input/textarea.
    if webField,
      draft.valueReplacingText(with: "") != nil, Self.canSet(field, kAXValueAttribute)
    {
      return kAXValueAttribute
    }
    if draft.scope != .field && Self.canSet(field, kAXSelectedTextAttribute) {
      return kAXSelectedTextAttribute
    }
    if draft.valueReplacingText(with: "") != nil && Self.canSet(field, kAXValueAttribute) {
      return kAXValueAttribute
    }
    return nil
  }
  var writable: Bool { writeKey != nil }
  var action: String { draft?.scope == .caret ? "Insert" : "Replace" }
  func replace(_ text: String, current: Bool) -> Bool {
    guard current, let now = Self.capture(app) else { return false }
    return apply(
      text, to: now, active: app.isActive && NSWorkspace.shared.frontmostApplication == app)
  }
  func apply(_ text: String, to now: Target, active: Bool) -> Bool {
    guard let draft, let key = now.writeKey, app == now.app,
      safeInsertion(
        active: active, sameField: CFEqual(field, now.field), sameRange: draft == now.draft,
        current: true)
    else { return false }
    let expected = draft.valueReplacingText(with: text)
    guard let result = key == kAXValueAttribute ? expected : text else { return false }
    let outcome = AXUIElementSetAttributeValue(field, key as CFString, result as CFString)
    guard outcome == .success else { return false }
    if let expected, let actual = Self.attribute(field, kAXValueAttribute) as? String {
      return expected == actual
    }
    return true
  }
}

final class Shortcuts {
  static let codes: [String: UInt32] = [
    "A": 0, "S": 1, "D": 2, "F": 3, "H": 4, "G": 5, "Z": 6, "X": 7, "C": 8, "V": 9, "B": 11,
    "Q": 12, "W": 13, "E": 14, "R": 15, "Y": 16, "T": 17, "O": 31, "U": 32, "I": 34, "P": 35,
    "L": 37, "J": 38, "K": 40, "N": 45, "M": 46,
  ]
  private var refs = [EventHotKeyRef]()
  init() {
    var event = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var key = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr
        else { return OSStatus(eventNotHandledErr) }
        let read = key.id == 1
        DispatchQueue.main.async { Controller.shared.show(read) }
        return noErr
      }, 1, &event, nil, nil)
  }
  func bind(_ keys: [String]) -> String {
    refs.forEach { UnregisterEventHotKey($0) }
    refs = []
    var errors = [String]()
    for (i, key) in keys.enumerated() {
      var ref: EventHotKeyRef?
      if let code = Self.codes[key],
        RegisterEventHotKey(
          code, UInt32(controlKey | optionKey),
          EventHotKeyID(signature: 0x524C_4159, id: UInt32(i + 1)), GetApplicationEventTarget(), 0,
          &ref) == noErr, let ref
      {
        refs.append(ref)
      } else {
        errors.append("⌃⌥" + key)
      }
    }
    return errors.isEmpty ? "" : "Shortcut unavailable: " + errors.joined(separator: ", ")
  }
}
