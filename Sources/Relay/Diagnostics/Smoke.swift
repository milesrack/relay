#if DEBUG
  import AppKit
  import RelayCore
  import SwiftUI

  extension Controller {
    func checkSourceOverride() {
      model.prefs = Preferences()
      model.read = true
      for word in ["translator", "translation"] {
        model.input = word
        model.update()
        precondition(model.source == "en", "Ambiguous English selection")
      }
      model.selectSource("id")
      precondition(model.source == "id")
      model.selectSource(nil)
      precondition(model.source == "en")
      model.input = "مرحبا"
      model.update()
      precondition(model.source == "ar", "Read should start with the detected language")
      model.selectSource("en")
      precondition(model.source == "en", "Explicit source should replace automatic detection")
      model.input = "صباح الخير"
      model.update()
      precondition(model.source == "en", "Editing should not reset the source override")
      model.selectSource(nil)
      precondition(model.source == "ar", "Automatic should restore detection")
      model.selectSource("en")
      model.reset()
      model.input = "مرحبا"
      model.update()
      precondition(model.source == "ar", "A new panel should start in Automatic")
      precondition(model.prefs.source == Preferences().source, "Read must not change Type in")
      print("Read source override passed")
      precondition(Target.textBlock("  A whole paragraph.\nAnother sentence.  ") == "A whole paragraph.\nAnother sentence.")
      precondition(Target.textBlock("  ") == nil)
      precondition(Target.textBlock(String(repeating: "a", count: 4_001)) == nil)
      print("Hover text block normalization and bounds passed")
      NSApp.terminate(nil)
    }

    func smoke() {
      Task {
        NSApp.appearance = NSAppearance(named: .aqua)
        model.history = LanguageHistory()
        model.prefs = Preferences()
        model.prefs.source = "pt"
        precondition(model.prefs.reader == "en" && model.source == "pt")
        model.prefs.reader = "es"
        precondition(
          model.prefs.source == "pt"
            && model.cataloguePairs("de").first == Pair(from: "pt", to: "de")
        )
        precondition(model.cataloguePairs("de").last == Pair(from: "de", to: "es"))
        model.prefs.reader = "en"
        precondition(model.prefs.source == "pt")
        print("Independent defaults passed")
        model.prefs.destination = "de"
        let board = NSPasteboard.withUniqueName()
        smokeBoard = board
        board.setString("sentinel", forType: .string)
        @MainActor func snap(_ w: NSWindow, _ file: String) async {
          try? await Task.sleep(for: .milliseconds(420))
          guard let v = w.contentView else { fatalError(file) }
          v.layoutSubtreeIfNeeded()
          let bitmap = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
          if file == "general" || file == "catalogue" { print("Settings size", v.bounds.size) }
          v.cacheDisplay(in: v.bounds, to: bitmap)
          try! bitmap.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: ".build/" + file + ".png"))
        }
        @MainActor func waitScan() async {
          for _ in 0..<150 where model.statuses.isEmpty {
            try? await Task.sleep(for: .milliseconds(100))
          }
        }
        await hoverChecks()
        await inlineHoverChecks()
        await liveChecks()
        show(false)
        await waitScan()
        print(
          "Runtime catalogue", model.available.count, model.available, "installed",
          model.destinations, "AX", model.trusted)
        let actual = Engines().languages()
        precondition(Set(model.available) == actual && actual.count == 50)
        let routeEngine = Engines()
        var routesChecked = 0
        for from in actual {
          for to in actual where from != to {
            let legs = routeEngine.route(Pair(from: from, to: to)).legs
            precondition(legs.count == 1 || legs.count == 2)
            precondition(legs.first?.from == from && legs.last?.to == to)
            precondition(legs.count == 1 || legs.first?.to == legs.last?.from)
            routesChecked += 1
          }
        }
        print("Catalogue routes checked:", routesChecked)
        let he = Engines().route(Pair(from: "en", to: "he"))
        precondition(Engines().route(Pair(from: "zh-Hans", to: "he")).legs
          == [Pair(from: "zh-Hans", to: "en"), Pair(from: "en", to: "he")])
        let window = panel!
        if he.status == .installed && !he.legs.isEmpty {
          model.prefs.source = "en"
          model.prefs.destination = "he"
          model.input = "Good morning. How are you today?"
          model.update()
          for _ in 0..<100 where model.state.preview == .waiting {
            try? await Task.sleep(for: .milliseconds(100))
          }
          let hebrew = model.state.preview.output ?? ""
          precondition(hebrew.contains("בוקר"))
          await snap(window, "offlineHebrew")
          model.read = true
          model.input = hebrew
          model.update()
          for _ in 0..<100 where model.state.preview == .waiting {
            try? await Task.sleep(for: .milliseconds(100))
          }
          precondition(
            model.detected == "he" && model.state.preview.output?.contains("Good morning") == true)
          print("Offline Hebrew round trip PASS", hebrew, model.state.preview.output!)
          await snap(window, "offlineEnglish")
          model.reset()
          model.read = false
          model.prefs.source = "pt"
          model.prefs.destination = "de"
        }
        model.input = "Bom dia! Como vai?"
        model.update()
        try? await Task.sleep(for: .milliseconds(1000))
        print("Runtime pair", model.state.preview)
        model.statuses = [:]
        model.state.finish(.download, for: model.state.version)
        await snap(window, "zero")
        precondition(model.destinations.isEmpty && model.output == "de")
        commit()
        precondition(board.string(forType: .string) == "sentinel")
        let installed = Pair(from: "pt", to: "ar")
        model.statuses = [
          installed: .installed, Pair(from: "pt", to: "ja"): .installed, model.pair: .supported,
        ]
        precondition(model.destinations == ["ar", "ja"] && model.output == "de")
        await snap(window, "mixed")
        model.select("de")
        precondition(model.output == "de")
        model.select("ar")
        precondition(model.output == "ar")
        try? await Task.sleep(for: .milliseconds(1300))
        model.statuses = [installed: .installed]
        model.state.finish(.ready("صباح الخير، كيف حالك اليوم؟"), for: model.state.version)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        window.setContentSize(NSSize(width: 410, height: window.frame.height))
        await snap(window, "dark")
        let fixture = Target(
          app: .current,
          field: AXUIElementCreateApplication(ProcessInfo.processInfo.processIdentifier),
          draft: Draft(
            selection: "", value: model.input, range: NSRange(location: 3, length: 0),
            editable: true,
            secure: false), selection: "")
        precondition(fixture.initialText == model.input && fixture.action == "Replace")
        model.target = fixture
        await snap(window, "replace")
        NSApp.appearance = NSAppearance(named: .aqua)
        await snap(window, "replaceLight")
        for symbol in ["doc.on.doc", "arrow.left.arrow.right", "text.insert"] {
          precondition(
            NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, symbol)
        }
        NSApp.appearance = NSAppearance(named: .darkAqua)
        commit()
        precondition(
          model.target == nil && board.string(forType: .string) == "sentinel" && window.isVisible)
        commit()
        precondition(board.string(forType: .string) == "صباح الخير، كيف حالك اليوم؟")
        board.releaseGlobally()
        show(true)
        model.input = "שלום עולם"
        model.update()
        try? await Task.sleep(for: .milliseconds(1250))
        precondition(model.detected == "he")
        model.statuses = [Pair(from: "en", to: "he"): .installed]
        model.state.finish(.download, for: model.state.version)
        precondition(model.destinations.isEmpty)
        await snap(window, "readZero")
        model.statuses[model.pair] = .installed
        model.state.finish(.ready("Hello world"), for: model.state.version)
        precondition(model.destinations == ["en"])
        await snap(window, "read")
        close()
        NSApp.appearance = NSAppearance(named: .aqua)
        showSettings()
        let settings = displayedSettings!
        await snap(settings, "general")
        Destinations(m: model).settings()
        try? await Task.sleep(for: .milliseconds(1200))
        await snap(settings, "catalogue")
        guard let field = (settings as? RelaySettingsWindow)?.search else {
          fatalError("Missing search")
        }
        precondition(field.alignment == .left)
        let find = NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
          windowNumber: settings.windowNumber, context: nil, characters: "f",
          charactersIgnoringModifiers: "f", isARepeat: false, keyCode: 3)!
        precondition(settings.performKeyEquivalent(with: find))
        guard let editor = field.currentEditor() as? NSTextView else {
          fatalError("Search did not focus")
        }
        precondition(editor.alignment == .left)
        for letter in "Japanese" {
          editor.insertText(String(letter), replacementRange: editor.selectedRange())
        }
        try? await Task.sleep(for: .milliseconds(180))
        precondition(editor.selectedRange().location == 8)
        precondition(model.query == "Japanese" && Catalogue(m: model).filtered == ["ja"])
        await snap(settings, "search")
        NSApp.appearance = NSAppearance(named: .darkAqua)
        await snap(settings, "searchDark")
        precondition(settings.performKeyEquivalent(with: find))
        precondition(editor.selectedRange().length == 8)
        editor.deleteBackward(nil)
        try? await Task.sleep(for: .milliseconds(180))
        editor.insertText("Italy", replacementRange: editor.selectedRange())
        guard let cancel = (field.cell as? NSSearchFieldCell)?.cancelButtonCell else {
          fatalError("Missing clear button")
        }
        cancel.performClick(field)
        try? await Task.sleep(for: .milliseconds(180))
        precondition(field.stringValue.isEmpty)
        print("Search focus, typing, selection and clearing passed")
        precondition(model.query.isEmpty)
        await snap(settings, "settingsDark")
        model.query = "Hebrew"
        await snap(settings, "hebrew")
        model.query = ""
        NSApp.appearance = NSAppearance(named: .aqua)
        let test = Pair(from: "ar", to: "en")
        model.statuses[test] = .supported
        model.retry = "ar"
        model.downloading = "ar"
        model.statuses[Pair(from: "zh-Hans", to: "en")] = .installed
        model.statuses[Pair(from: "pt", to: "zh-Hans")] = .supported
        precondition(!model.missing("zh-Hans").isEmpty)
        model.statuses[Pair(from: "pt", to: "zh-Hans")] = .installed
        precondition(model.missing("zh-Hans").isEmpty)
        await snap(settings, "incoming")
        model.downloading = nil
        model.statuses[Pair(from: "pt", to: "ja")] = .installed
        model.refresh()
        try? await Task.sleep(for: .milliseconds(1500))
        let expected = Pair(from: "pt", to: "ja").status()
        precondition(model.statuses[Pair(from: "pt", to: "ja")] == expected)
        precondition(model.history.output(read: false, source: "pt", defaults: model.prefs) == "ar")
        await snap(settings, "generalAgain")
        print("Smoke passed", RelayMark.menu.isTemplate)
        settings.orderOut(nil)
        NSApp.terminate(nil)
      }
    }
  }
#endif
