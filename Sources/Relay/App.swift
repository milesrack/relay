import RelayCore
import SwiftUI

enum Diagnostics {
  #if DEBUG
    static let offscreen = CommandLine.arguments.contains("--smoke") || sourceCheck
    static let sourceCheck = CommandLine.arguments.contains("--check-source")
    static let integration = CommandLine.arguments.contains("--integration")
  #else
    static let offscreen = false
    static let integration = false
  #endif
}

final class Panel: NSPanel {
  override var canBecomeKey: Bool { !Diagnostics.offscreen }
  override func sendEvent(_ event: NSEvent) {
    if event.type == .keyDown, !((firstResponder as? NSTextView)?.hasMarkedText() ?? false) {
      let flags = event.modifierFlags.intersection([.command, .option, .shift, .control])
      if event.keyCode == 53 {
        Controller.shared.close()
        return
      }
      if [36, 76].contains(event.keyCode), flags.isEmpty {
        Controller.shared.commit()
        return
      }
      if flags == .command, let key = event.charactersIgnoringModifiers {
        if let action = [
          "a": "selectAll:", "c": "copy:", "v": "paste:", "x": "cut:", "z": "undo:",
        ][key], firstResponder?.tryToPerform(NSSelectorFromString(action), with: nil) == true {
          return
        }
        if let index = Int(key), index > 0 {
          Controller.shared.choose(index - 1)
          return
        }
      }
    }
    super.sendEvent(event)
  }
}
@MainActor final class Controller: NSObject, NSWindowDelegate {
  static let shared = Controller()
  let model = Model()
  var panel: Panel?
  private var settingsWindow: NSWindow?
  func showSettings() {
    if settingsWindow == nil {
      let window = RelaySettingsWindow(
        contentViewController: NSHostingController(rootView: Setup(m: model)))
      window.title = "Relay Settings"
      window.styleMask = [.titled, .closable, .miniaturizable]
      window.isReleasedWhenClosed = false
      window.isRestorable = false
      window.center()
      settingsWindow = window
    }
    model.refresh()
    if model.smoke {
      settingsWindow?.setFrameOrigin(NSPoint(x: -20000, y: -20000))
      settingsWindow?.orderBack(nil)
    } else {
      NSApp.activate()
      settingsWindow?.makeKeyAndOrderFront(nil)
    }
  }
  var displayedSettings: NSWindow? { settingsWindow }
  var smokeBoard: NSPasteboard?
  var fixturePID: pid_t?
  var previous: NSRunningApplication?
  func show(_ read: Bool) {
    let front =
      Diagnostics.offscreen ? nil : NSWorkspace.shared.frontmostApplication
    if Diagnostics.integration {
      guard let fixturePID, front?.processIdentifier == fixturePID, smokeBoard != nil else {
        return
      }
    }
    previous = front == .current ? nil : front
    model.reset()
    model.statuses = [:]
    model.read = read
    model.refresh()
    let capture = Target.capture(previous)
    if capture == nil, let app = previous, model.trusted {
      // WebKit can expose the text area only after the first accessibility query.
      let version = model.state.version
      Task {
        for _ in 0..<3 {
          try? await Task.sleep(for: .milliseconds(60))
          guard model.state.version == version, previous == app,
            NSWorkspace.shared.frontmostApplication == app
          else { return }
          if let field = Target.capture(app) {
            present(read, field)
            return
          }
        }
        present(read, nil)
      }
      return
    }
    present(read, capture)
  }
  private func present(_ read: Bool, _ capture: Target?) {
    model.input = capture?.initialText ?? ""
    model.captureMiss = model.input.isEmpty && (read || (!model.trusted && previous != nil))
    if !read, let capture, capture.writable { model.target = capture }
    model.update()
    let screen =
      NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main!
    let bounds = screen.visibleFrame
    let width = min(576, bounds.width - 32)
    let window =
      panel
      ?? Panel(
        contentRect: NSRect(x: 0, y: 0, width: width, height: 260),
        styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView], backing: .buffered,
        defer: false)
    panel = window
    window.delegate = self
    window.isRestorable = false
    window.level = .floating
    window.backgroundColor = .clear
    window.isOpaque = false
    window.hasShadow = true
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    window.isMovableByWindowBackground = true
    window.hidesOnDeactivate = false
    let smoke = Diagnostics.offscreen
    let host = NSHostingView(
      rootView: Composer(m: model).frame(minWidth: 320, maxWidth: width).background(
        smoke ? Color(nsColor: .windowBackgroundColor) : .clear,
        in: RoundedRectangle(cornerRadius: 26)))
    host.sizingOptions = [.preferredContentSize, .minSize]
    window.contentView = host
    window.setContentSize(NSSize(width: width, height: host.fittingSize.height))
    window.setFrameTopLeftPoint(
      NSPoint(x: bounds.midX - width / 2, y: bounds.midY + window.frame.height * 0.65))
    if smoke {
      window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
      window.orderBack(nil)
    } else {
      window.makeKeyAndOrderFront(nil)
    }
  }
  func windowDidResignKey(_ notification: Notification) {
    guard !model.smoke else { return }
    if panel?.attachedSheet == nil { close() }
  }
  func close() {
    panel?.orderOut(nil)
    panel?.contentView = nil
    model.reset()
    previous = nil
  }
  func choose(_ index: Int) {
    guard model.destinations.indices.contains(index) else { return }
    model.select(model.destinations[index])
  }
  func commit() {
    guard let result = model.state.preview.output else {

      return
    }
    guard let target = model.target else {
      copyResult()
      return
    }
    if target.replace(result, current: panel?.isKeyWindow == true) {
      close()
    } else {
      model.target = nil
      model.issue = "Couldn’t update the original field. Copy instead."
    }
  }
  func copyResult() {
    guard let text = model.state.preview.output else { return }
    let board = smokeBoard ?? NSPasteboard.general
    board.clearContents()
    if board.setString(text, forType: .string) {
      close()
    } else {
      model.issue = "Copy failed. Select the translation to copy."
    }
  }
}
@main struct RelayApp: App {
  @StateObject var m = Controller.shared.model
  init() {
    #if DEBUG
      if Diagnostics.integration {
        DispatchQueue.main.async { Controller.shared.crossChecks() }
        return
      }
      if Diagnostics.sourceCheck {
        DispatchQueue.main.async { Controller.shared.checkSourceOverride() }
        return
      }
      if Diagnostics.offscreen {
        DispatchQueue.main.async { Controller.shared.smoke() }
        return
      }
    #endif
    Controller.shared.model.bind()
    Controller.shared.model.refresh()
  }
  var body: some Scene {
    MenuBarExtra {
      Button("Read Selection") { Controller.shared.show(true) }.keyboardShortcut(
        KeyEquivalent(Character(m.prefs.readKey.lowercased())), modifiers: [.control, .option])
      Button("Compose") { Controller.shared.show(false) }.keyboardShortcut(
        KeyEquivalent(Character(m.prefs.writeKey.lowercased())), modifiers: [.control, .option])
      Divider()
      Button("Settings…") { Controller.shared.showSettings() }.keyboardShortcut(",")
      Button("Quit Relay") { NSApp.terminate(nil) }.keyboardShortcut("q")
    } label: {
      Image(nsImage: RelayMark.menu).accessibilityLabel("Relay")
    }

  }
}
