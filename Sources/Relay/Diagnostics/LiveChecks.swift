#if DEBUG
  import AppKit
  import RelayCore
  import WebKit

  final class ReadOnlyMessageView: NSView {
    let message: String
    init(frame: NSRect, message: String) {
      self.message = message
      super.init(frame: frame)
      setAccessibilityElement(true)
      setAccessibilityRole(.group)
    }
    required init?(coder: NSCoder) { nil }
    override func accessibilityValue() -> Any? { message }
  }

  final class LabelOnlyMessageView: NSView {
    let message: String
    init(frame: NSRect, message: String) {
      self.message = message
      super.init(frame: frame)
      setAccessibilityElement(true)
      setAccessibilityRole(.group)
    }
    required init?(coder: NSCoder) { nil }
    override func accessibilityLabel() -> String? { message }
  }

  extension Controller {
    @MainActor func hoverChecks() async {
      let area = NSRect(x: 0, y: 0, width: 420, height: 180)
      let host = NSWindow(
        contentRect: NSRect(x: -20000, y: -20000, width: 420, height: 180),
        styleMask: .titled, backing: .buffered, defer: false)
      let token = "Bonsoir, voici le texte d’un message."
      let label = ReadOnlyMessageView(
        frame: NSRect(x: 30, y: 120, width: 350, height: 26), message: token)
      let decoy = NSTextField(labelWithString: "This neighbouring message must not be read.")
      decoy.frame = NSRect(x: 30, y: 70, width: 350, height: 26)
      let description = "Sample sender, Hola, received at nine forty-nine."
      let descriptionOnly = LabelOnlyMessageView(
        frame: NSRect(x: 30, y: 90, width: 350, height: 22), message: description)
      let draft = NSTextField(string: "A private editable draft")
      draft.frame = NSRect(x: 30, y: 20, width: 350, height: 26)

      var child: NSView?
      for _ in 0..<7 {
        let group = NSView(frame: area)
        group.setAccessibilityElement(true)
        group.setAccessibilityRole(.group)
        let children = child.map { [$0] } ?? [label, decoy, descriptionOnly, draft]
        for view in children { group.addSubview(view) }
        group.setAccessibilityChildren(children)
        child = group
      }
      guard let child else { preconditionFailure("Missing hover fixture") }
      host.contentView = child
      host.orderBack(nil)

      let application = AXUIElementCreateApplication(getpid())
      func findGroup(_ element: AXUIElement, depth: Int) -> AXUIElement? {
        if Target.attribute(element, kAXRoleAttribute) as? String == kAXGroupRole {
          return element
        }
        guard depth < 5 else { return nil }
        let children = Target.attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
        return children.lazy.compactMap { findGroup($0, depth: depth + 1) }.first
      }
      func point(_ view: NSView) -> CGPoint {
        let local = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
        let screen = host.convertPoint(toScreen: local)
        return CGPoint(x: screen.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - screen.y)
      }
      var exposed: AXUIElement?
      for _ in 0..<30 {
        let windows = Target.attribute(application, kAXWindowsAttribute) as? [AXUIElement] ?? []
        exposed = windows.lazy.compactMap { findGroup($0, depth: 0) }.first
        if exposed != nil { break }
        try? await Task.sleep(for: .milliseconds(100))
      }
      guard let group = exposed else { preconditionFailure("Missing AX group") }
      precondition(Target.hoveredText(from: group, at: point(label), owner: getpid()) == token)
      precondition(Target.hoveredText(from: group, at: point(draft), owner: getpid()) == nil)
      func findLabelOnly(_ node: AXUIElement, depth: Int = 0) -> AXUIElement? {
        guard depth < 12 else { return nil }
        if Target.attribute(node, kAXDescriptionAttribute) as? String == description { return node }
        let children = Target.attribute(node, kAXChildrenAttribute) as? [AXUIElement] ?? []
        return children.lazy.compactMap { findLabelOnly($0, depth: depth + 1) }.first
      }
      guard let label = findLabelOnly(group) else { preconditionFailure("Missing label-only leaf") }
      precondition(Target.textValue(label) == nil)
      precondition(Target.hoveredText(from: label, at: point(descriptionOnly), owner: getpid()) == nil)
      precondition(Target.hoveredText(from: group, at: point(descriptionOnly), owner: getpid()) == nil)
      print("Hover rejects accessibility narration containing sender or time")
      host.orderOut(nil)
      print("Nested hover reads only the pointed message, not neighbours or an editable draft")
    }

    @MainActor func inlineHoverChecks() async {
      let rect = NSRect(x: 0, y: 0, width: 420, height: 240)
      let host = NSWindow(contentRect: rect, styleMask: .titled, backing: .buffered, defer: false)
      let web = WKWebView(frame: rect)
      host.contentView = web
      host.setFrameOrigin(NSPoint(x: -20000, y: -20000))
      host.orderBack(nil)
      defer { host.orderOut(nil) }
      web.loadHTMLString("""
        <p>Lire <a href="#example">la documentation</a>, puis tester <strong>l’exemple</strong>.</p>
        <p>Ce paragraphe doit rester séparé.</p>
        """, baseURL: nil)
      let root = AXUIElementCreateApplication(getpid())
      func findLink(_ element: AXUIElement, depth: Int = 0) -> AXUIElement? {
        guard depth <= 12 else { return nil }
        if Target.attribute(element, kAXRoleAttribute) as? String == "AXLink" { return element }
        let children = Target.attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
        return children.lazy.compactMap { findLink($0, depth: depth + 1) }.first
      }
      for _ in 0..<100 {
        if let link = findLink(root) {
          let value = Target.hoveredText(from: link, at: .zero, owner: getpid())
          if value != "Lire la documentation, puis tester l’exemple." {
            var node: AXUIElement? = link
            for _ in 0..<5 {
              guard let current = node else { break }
              let role = Target.attribute(current, kAXRoleAttribute) as? String ?? "?"
              let subrole = Target.attribute(current, kAXSubroleAttribute) as? String ?? "?"
              let children = Target.attribute(current, kAXChildrenAttribute) as? [AXUIElement] ?? []
              let shape = children.map {
                (Target.attribute($0, kAXRoleAttribute) as? String ?? "?") + ":" +
                (Target.textValue($0) ?? (Target.attribute($0,kAXTitleAttribute) as? String ?? ""))
              }
              FileHandle.standardError.write(Data("Synthetic AX \(role) \(subrole) \(shape)\n".utf8))
              node = Target.element(current, kAXParentAttribute)
            }
            preconditionFailure("Wrong inline span: \(value as Any)")
          }
          print("WebKit inline link and punctuation stay in the same paragraph")
          return
        }
        try? await Task.sleep(for: .milliseconds(100))
      }
      preconditionFailure("WebKit did not expose the synthetic link")
    }

    @MainActor func liveChecks() async {
      let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 160))
      editor.isRichText = false
      let host = NSWindow(
        contentRect: NSRect(x: -20000, y: -20000, width: 400, height: 160), styleMask: .titled,
        backing: .buffered, defer: false)
      host.contentView = editor
      host.orderBack(nil)
      host.makeFirstResponder(editor)
      let sample = "Good morning. How are you today?"
      editor.string = "Before " + sample + " After"
      editor.setSelectedRange((editor.string as NSString).range(of: sample))
      try? await Task.sleep(for: .milliseconds(200))
      let root = AXUIElementCreateApplication(getpid())
      @MainActor func findEditor(_ e: AXUIElement, value: String, _ depth: Int = 0) -> AXUIElement? {
        if Target.attribute(e, kAXRoleAttribute) as? String == kAXTextAreaRole
          && Target.textValue(e) == value
        {
          return e
        }
        if depth < 5, let children = Target.attribute(e, kAXChildrenAttribute) as? [AXUIElement] {
          for child in children { if let match = findEditor(child, value: value, depth + 1) { return match } }
        }
        return nil
      }
      guard let field = findEditor(root, value: editor.string), let original = Target.inspect(.current, field) else {
        preconditionFailure("Native AX lookup failed")
      }
      precondition(original.initialText == sample && original.writable)
      editor.setSelectedRange(NSRange(location: 1, length: 0))
      let caret = Target.inspect(.current, field)!
      precondition(
        caret.initialText == editor.string && !original.apply("bad", to: caret, active: true))
      editor.setSelectedRange((editor.string as NSString).range(of: sample))
      let current = Target.inspect(.current, field)!
      precondition(!original.apply("bad", to: current, active: false))
      print("Native AX selection, draft and stale checks passed")
      guard Pair(from: "en", to: "ar").status() == .installed,
        Pair(from: "ar", to: "en").status() == .installed
      else {
        print("SKIP live Arabic round trip (models unavailable)")
        host.orderOut(nil)
        return
      }
      let test = Model()
      test.prefs = Preferences()
      test.history = LanguageHistory()
      test.input = original.initialText
      test.update()
      for _ in 0..<300 where test.state.preview == .waiting {
        try? await Task.sleep(for: .milliseconds(100))
      }
      guard let arabic = test.state.preview.output,
        arabic.range(of: "[ء-ي]", options: .regularExpression) != nil
      else {
        preconditionFailure("LIVE translation not ready")
      }
      precondition(original.apply(arabic, to: Target.inspect(.current, field)!, active: true))
      precondition(editor.string == "Before " + arabic + " After")
      print("LIVE English to Arabic, verified selection replacement:", arabic)
      editor.string = arabic
      editor.setSelectedRange(NSRange(location: 0, length: 0))
      let whole = Target.inspect(.current, field)!
      test.read = true
      test.input = whole.initialText
      test.update()
      for _ in 0..<300 where test.state.preview == .waiting {
        try? await Task.sleep(for: .milliseconds(100))
      }
      guard let english = test.state.preview.output,
        english.range(of: "[a-zA-Z]", options: .regularExpression) != nil
      else {
        preconditionFailure("LIVE reverse failed")
      }
      precondition(whole.apply(english, to: Target.inspect(.current, field)!, active: true))
      precondition(editor.string == english)
      print("LIVE Arabic to English, verified whole draft replacement:", english)
      test.reset()

      editor.isRichText = true
      editor.string = sample
      editor.setSelectedRange(NSRange(location: 0, length: 0))
      guard let draft = Target.inspect(.current, field) else {
        preconditionFailure("Rich-text draft capture failed")
      }
      precondition(draft.replaceWholeFieldThroughSelection(with: "Bonjour"))
      precondition(editor.string == "Bonjour")
      print("Native rich-text replacement through selection passed")
      host.orderOut(nil)
    }
  }
#endif
