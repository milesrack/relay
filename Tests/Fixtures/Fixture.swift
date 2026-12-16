import AppKit
import WebKit

@MainActor final class Fixture: NSObject, WKNavigationDelegate {
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 420, height: 160), styleMask: .titled,
    backing: .buffered, defer: false)
  let edit = NSTextView(frame: NSRect(x: 10, y: 10, width: 400, height: 140))
  let password = NSSecureTextField(frame: NSRect(x: 10, y: 50, width: 380, height: 32))
  let web = WKWebView(frame: NSRect(x: 10, y: 10, width: 400, height: 140))
  var current = ""
  func respond(_ value: String) { FileHandle.standardOutput.write(Data((value + "\n").utf8)) }
  func run() {
    window.title = "Relay integration test"
    window.isRestorable = false
    window.center()
    edit.isRichText = false
    password.stringValue = "synthetic"
    web.navigationDelegate = self
    web.loadHTMLString(
      "<p>A native <strong id='word'>translator</strong> for macOS.</p><textarea id='box'>Hello world</textarea>",
      baseURL: nil)
    DispatchQueue.main.asyncAfter(deadline: .now() + 90) { NSApp.terminate(nil) }
  }
  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    respond("ready")
    DispatchQueue.global().async {
      while let command = readLine() {
        DispatchQueue.main.async { self.handle(command) }
      }
      DispatchQueue.main.async { NSApp.terminate(nil) }
    }
  }
  func handle(_ command: String) {
    if command == "check" {
      if current == "web" {
        web.evaluateJavaScript("document.getElementById('box').value === 'Bonjour world'") {
          result, _ in self.respond(result as? Bool == true ? "ok" : "wrong")
        }
      } else {
        respond(
          edit.string
            == (current == "selection"
              ? "Bonjour world"
              : current == "stale" ? "Other draft" : current == "live" ? "שלום עולם" : "Bonjour")
            ? "ok" : "wrong")
      }
      return
    }
    if command == "mutate" {
      edit.string = "Other draft"
      edit.setSelectedRange(NSRange(location: 0, length: 0))
      respond("ok")
      return
    }
    current = command
    let view: NSView =
      ["web", "page", "unselected"].contains(command) ? web : command == "secure" ? password : edit
    window.contentView?.subviews.forEach { $0.removeFromSuperview() }
    window.contentView?.addSubview(view)
    window.makeKeyAndOrderFront(nil)
    NSApp.activate()
    window.makeFirstResponder(view)
    if command == "page" || command == "unselected" {
      let select = command == "page" ? "s.selectAllChildren(document.getElementById('word'))" : ""
      web.evaluateJavaScript("(()=>{const s=getSelection();s.removeAllRanges();\(select)})()") {
        _, error in self.respond(error == nil ? "ok" : "error")
      }
    } else if command == "web" {
      web.evaluateJavaScript(
        "const b=document.getElementById('box'); b.focus(); b.setSelectionRange(0,5);"
      ) { _, error in self.respond(error == nil ? "ok" : "error") }
    } else {
      edit.string = "Hello world"
      edit.setSelectedRange(NSRange(location: 0, length: command == "selection" ? 5 : 0))
      respond("ok")
    }
  }
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let test = MainActor.assumeIsolated { Fixture() }
DispatchQueue.main.async { test.run() }
app.run()
