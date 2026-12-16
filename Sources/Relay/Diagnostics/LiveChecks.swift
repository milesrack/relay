#if DEBUG
  import AppKit
  import RelayCore
  import Translation

  extension Controller {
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
      @MainActor func find(_ e: AXUIElement, _ depth: Int = 0) -> AXUIElement? {
        if Target.attribute(e, kAXRoleAttribute) as? String == kAXTextAreaRole
          && Target.attribute(e, kAXValueAttribute) as? String == editor.string
        {
          return e
        }
        if depth < 5, let children = Target.attribute(e, kAXChildrenAttribute) as? [AXUIElement] {
          for child in children { if let match = find(child, depth + 1) { return match } }
        }
        return nil
      }
      guard let field = find(root), let original = Target.inspect(.current, field) else {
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
      guard await Pair(from: "en", to: "ar").status() == .installed,
        await Pair(from: "ar", to: "en").status() == .installed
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
      host.orderOut(nil)
    }
  }
#endif
