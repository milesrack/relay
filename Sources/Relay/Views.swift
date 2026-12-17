import RelayCore
import SwiftUI

struct Composer: View {
  @ObservedObject var m: Model
  @FocusState var focus: Bool
  @Environment(\.colorScheme) var scheme
  var muted: Color { scheme == .dark ? .white.opacity(0.76) : .black.opacity(0.68) }
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 10) {
        Image(systemName: m.read ? "text.viewfinder" : "square.and.pencil").foregroundStyle(muted)
        if m.read {
          Menu {
            Button {
              m.selectSource(nil)
            } label: {
              if m.sourceOverride == nil {
                Label("Detect Automatically", systemImage: "checkmark")
              } else {
                Text("Detect Automatically")
              }
            }
            Divider()
            ForEach(m.available, id: \.self) { code in
              Button {
                m.selectSource(code)
              } label: {
                if m.sourceOverride == code {
                  Label(name(code), systemImage: "checkmark")
                } else {
                  Text(name(code))
                }
              }
            }
          } label: {
            Text(m.source.isEmpty ? "Detect Language" : name(m.source)).foregroundStyle(muted)
          }.menuStyle(.borderlessButton).menuIndicator(.visible)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("Source language")
        } else {
          Text(name(m.source)).foregroundStyle(muted)
        }
        Image(systemName: "arrow.right").font(.caption).foregroundStyle(muted)
        Destinations(m: m)
        Spacer()
        Button {
          Controller.shared.close()
        } label: {
          Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(muted)
        }.buttonStyle(.plain).accessibilityLabel("Close").help("Close (Esc)")
      }.padding(.bottom, 12)
      TextField(
        m.read ? "Paste text to translate" : "Type a message",
        text: Binding(
          get: { m.input },
          set: {
            m.input = $0
            m.update()
          }), axis: .vertical
      )
      .font(.system(size: 21)).textFieldStyle(.plain).lineLimit(1...4).focused($focus)
      .multilineTextAlignment(rtl(m.source) ? .trailing : .leading)
      .onAppear { if !m.smoke { DispatchQueue.main.async { focus = true } } }

      switch m.state.preview {
      case .idle:
        if m.captureMiss {
          HStack {
            if !m.trusted {
              Button("Allow text access…") { m.requestAccess() }.buttonStyle(.link)
            } else {
              Text(m.read ? "No text found. Select some text and try again." : "No draft found. Click in the text field and try again.")
                .foregroundStyle(muted)
            }
          }.padding(.top, 10)
        }
      case .download:
        HStack {
          let missing = m.nextDownload(m.pair) ?? m.pair
          Text(
            !Offline.enabled ? "Set up Argos in Settings."
              : m.statuses[m.pair] == .unsupported ? "No translation available for this pair."
              : "Download " + name(missing.from) + " → " + name(missing.to) + " in Settings."
          )
          .foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
          Spacer()
          if m.read && m.sourceOverride == nil && m.source != m.prefs.source
            && m.statuses[Pair(from: m.prefs.source, to: m.output)] == .installed
          {
            Button("Use " + name(m.prefs.source)) { m.selectSource(m.prefs.source) }.buttonStyle(
              .link
            ).fixedSize()
          } else {
            Button("Languages…") { Destinations(m: m).settings() }.buttonStyle(.link).fixedSize()
          }
        }.padding(.top, 12)
      case .waiting: ProgressView().controlSize(.small).padding(.top, 10)
      case .unsupported:
        Text("The source and translation languages are the same. Choose another language above.")
          .foregroundStyle(muted).padding(.top, 12)
      case .failed:
        Text(m.issue.isEmpty ? "Couldn’t translate. Check the language or try more text." : m.issue).padding(.top, 12)
      case .ready(let value):
        Divider().padding(.vertical, 12)
        ViewThatFits(in: .vertical) {
          result(value).fixedSize(horizontal: false, vertical: true)
          ScrollView { result(value) }
        }.frame(maxHeight: 150)
        if !m.issue.isEmpty {
          Text(m.issue).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true).padding(
            .top, 8)
        }
        HStack(spacing: 8) {
          Spacer()
          if m.target != nil {
            Button {
              Controller.shared.copyResult()
            } label: {
              Image(systemName: "doc.on.doc").font(.system(size: 15, weight: .medium))
                .foregroundStyle(scheme == .dark ? Color.white : Color.black)
                .frame(width: 40, height: 30)
                .background(
                  (scheme == .dark ? Color.white : Color.black).opacity(0.11), in: Capsule()
                )
                .contentShape(Capsule())
            }.buttonStyle(.plain).accessibilityLabel("Copy translation").help("Copy translation")
          }
          let action = m.target?.action ?? "Copy"
          let icon =
            m.target == nil
            ? "doc.on.doc" : (action == "Replace" ? "arrow.left.arrow.right" : "text.insert")
          Button {
            Controller.shared.commit()
          } label: {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold))
              .foregroundStyle(.white).frame(width: 40, height: 30)
              .background(Color(red: 0.04, green: 0.39, blue: 0.85), in: Capsule())
              .contentShape(Capsule())
          }.buttonStyle(.plain).accessibilityLabel(action + " translation").help(
            (action == "Replace" ? "Replace original text" : action + " translation") + " (Return)")
        }.padding(.top, 12)
      }
    }.padding(20).fixedSize(horizontal: false, vertical: true)
      .onGeometryChange(for: CGFloat.self) {
        $0.size.height
      } action: { height in
        guard let window = Controller.shared.panel, window.isVisible,
          abs(window.frame.height - height) > 0.5
        else { return }
        var frame = window.frame
        frame.origin.y = frame.maxY - ceil(height)
        frame.size.height = ceil(height)
        if let screen = window.screen { frame.origin.y = max(frame.minY, screen.visibleFrame.minY) }
        window.setFrame(frame, display: true)
      }
      .task { await m.watchAvailability() }
      .glassEffect(.regular, in: .rect(cornerRadius: 26))

  }
  func result(_ value: String) -> some View {
    Text(value).font(.system(size: 20)).textSelection(.enabled).frame(
      maxWidth: .infinity, alignment: .leading
    )
    .environment(\.layoutDirection, rtl(m.output) ? .rightToLeft : .leftToRight)
  }
}

struct Setup: View {
  @ObservedObject var m: Model
  func picker(_ label: String, _ value: Binding<String>) -> some View {
    Picker(label, selection: value) { ForEach(m.available, id: \.self) { Text(name($0)).tag($0) } }
  }
  func normalized(_ selection: Binding<String>) -> Binding<String> {
    Binding(get: { canonical(language(selection.wrappedValue)) }, set: { selection.wrappedValue = $0 })
  }
  func key(_ label: String, _ value: Binding<String>, _ other: String) -> some View {
    Picker(label, selection: value) {
      ForEach(Shortcuts.codes.keys.sorted(), id: \.self) { c in
        Text("⌃⌥" + c).tag(c).disabled(c == other)
      }
    }
  }
  var body: some View {
    Form {
      Section("General") {
        picker("Type in", normalized($m.prefs.source))
        picker("Translate to", normalized($m.prefs.reader))
      }
      Section("Languages") {
        if !Offline.enabled {
          Link("Set up Argos…", destination: URL(string: "https://github.com/milesrack/relay#installation")!)
        }
        Catalogue(m: m)
      }
      Section("Keyboard shortcuts") {
        key("Read selection", $m.prefs.readKey, m.prefs.writeKey)
        key("Compose", $m.prefs.writeKey, m.prefs.readKey)
        if !m.shortcutError.isEmpty { Text(m.shortcutError).foregroundStyle(.orange) }
      }
      Section("Permissions") {
        HStack {
          Text("Read and replace text in other apps")
          Spacer()
          if m.trusted {
            Image(systemName: "checkmark").foregroundStyle(.secondary).accessibilityLabel(
              "Enabled")
          } else {
            Button("Open System Settings…") { m.requestAccess() }
          }
        }
      }
    }.formStyle(.grouped).frame(
      width: 500, height: min(662, (NSScreen.main?.visibleFrame.height ?? 720) - 70)
    )
    .onAppear { m.refresh() }
    .onReceive(
      NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
    ) { _ in m.refresh() }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) {
      _ in if !m.smoke { m.refresh() }
    }
    .task { await m.watchAvailability(settings: true) }
  }
}
