#if DEBUG
  import AppKit
  import Carbon
  import RelayCore

  extension Controller {
    func crossChecks() {
      Task {
        let fixture = Process()
        let input = Pipe()
        let output = Pipe()
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
          .resolvingSymlinksInPath()
        let path = root.appendingPathComponent(
          ".build/RelayFixture.app/Contents/MacOS/RelayFixture")
        guard model.smoke,
          Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            .standardizedFileURL.path == root.path,
          path.resolvingSymlinksInPath().path == path.path
        else { exit(2) }
        fixture.executableURL = path
        fixture.standardInput = input
        fixture.standardOutput = output
        let board = NSPasteboard.withUniqueName()
        smokeBoard = board
        board.setString("sentinel", forType: .string)
        var failed = false
        do {
          try fixture.run()
          fixturePID = fixture.processIdentifier
          var reader = output.fileHandleForReading.bytes.lines.makeAsyncIterator()
          guard try await reader.next() == "ready" else { throw CocoaError(.fileReadUnknown) }
          model.prefs = Preferences()
          model.prefs.destination = "he"
          model.history = LanguageHistory()
          let trusted = AXIsProcessTrusted()
          print("Relay AX trusted", trusted)
          for (scenario, read) in [
            ("selection", true), ("selection", false), ("draft", false), ("live", false),
            ("stale", false),
            ("secure", false), ("page", true), ("unselected", true), ("page", false),
            ("web", false),
          ] {
            if scenario == "live", await Pair(from: "en", to: "he").status() != .installed {
              print("SKIP live replacement (English to Hebrew unavailable)")
              continue
            }
            try input.fileHandleForWriting.write(contentsOf: Data((scenario + "\n").utf8))
            guard try await reader.next() == "ok" else { throw CocoaError(.fileReadUnknown) }
            try await Task.sleep(for: .milliseconds(600))
            guard let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier == fixturePID,
              front.executableURL?.resolvingSymlinksInPath().path == path.path
            else { throw CocoaError(.userCancelled) }
            var event: EventRef?
            var key = EventHotKeyID(signature: 0x524C_4159, id: read ? 1 : 2)
            CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event)
            SetEventParameter(
              event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
              MemoryLayout<EventHotKeyID>.size, &key)
            SendEventToEventTarget(event, GetApplicationEventTarget())
            ReleaseEvent(event)
            for _ in 0..<40 where panel?.isVisible != true {
              try await Task.sleep(for: .milliseconds(50))
            }
            try await Task.sleep(for: .milliseconds(250))
            guard panel?.isVisible == true, model.read == read,
              previous?.processIdentifier == fixturePID
            else { throw CocoaError(.userCancelled) }
            let empty = !trusted || scenario == "secure" || scenario == "unselected"
            let expected =
              empty
              ? ""
              : scenario == "page"
                ? "translator"
                : scenario == "selection" || scenario == "web" ? "Hello" : "Hello world"
            var ok = model.input == expected
            if empty || read || scenario == "page" {
              ok = ok && model.target == nil && board.string(forType: .string) == "sentinel"
            } else if ok, model.target?.app.processIdentifier == fixturePID {
              if scenario == "stale" {
                try input.fileHandleForWriting.write(contentsOf: Data("mutate\n".utf8))
                guard try await reader.next() == "ok" else { throw CocoaError(.fileReadUnknown) }
              }
              if scenario == "live" {
                for _ in 0..<60 where model.state.preview == .waiting {
                  try await Task.sleep(for: .milliseconds(100))
                }
                guard model.state.preview.output == "שלום עולם" else {
                  throw CocoaError(.fileReadUnknown)
                }
              } else {
                let token = model.state.start(false)
                model.state.finish(.ready("Bonjour"), for: token)
              }
              commit()
              try await Task.sleep(for: .milliseconds(200))
              try input.fileHandleForWriting.write(contentsOf: Data("check\n".utf8))
              let checked = try await reader.next() == "ok"
              print("readback", checked, "visible", panel?.isVisible as Any)
              ok =
                checked && board.string(forType: .string) == "sentinel"
                && panel?.isVisible == (scenario == "stale")
            } else {
              ok = false
            }
            print(
              scenario, read ? "read" : "compose", ok ? "PASS" : "FAIL",
              trusted ? "AX" : "denied fallback")
            if !ok { failed = true }
            close()
          }
        } catch {
          print("Integration stopped", error)
          failed = true
        }
        input.fileHandleForWriting.closeFile()
        if fixture.isRunning { fixture.terminate() }
        board.releaseGlobally()
        fflush(stdout)
        exit(failed ? 1 : 0)
      }
    }
  }
#endif
