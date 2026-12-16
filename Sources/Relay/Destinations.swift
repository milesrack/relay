import SwiftUI
import Translation

struct Destinations: View {
  @ObservedObject var m: Model
  func settings() {
    m.query = ""
    Controller.shared.showSettings()
  }
  var body: some View {
    Menu {
      if m.destinations.isEmpty {
        Text(
          m.source.isEmpty ? "Enter text to detect the language" : "No offline languages available")
      }
      ForEach(Array(m.destinations.enumerated()), id: \.element) { i, code in
        Button {
          m.select(code)
        } label: {
          if code == m.output {
            Label(name(code), systemImage: "checkmark")
          } else {
            Text(name(code))
          }
        }.keyboardShortcut(
          i < 9
            ? KeyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: .command) : nil)
      }
      Divider()
      Button("Manage Languages…", action: settings)
    } label: {
      HStack(spacing: 5) {
        Text(name(m.output)).fontWeight(.medium)

      }
    }.menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize(
      horizontal: true, vertical: false
    )
    .accessibilityLabel("Translate to " + name(m.output))
  }
}

struct Catalogue: View {
  @ObservedObject var m: Model
  var filtered: [String] {
    m.available.filter {
      m.query.isEmpty || name($0).localizedCaseInsensitiveContains(m.query)
        || $0.localizedCaseInsensitiveContains(m.query)
    }
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
        LanguageSearch(query: $m.query).frame(maxWidth: .infinity)
      }.frame(height: 30).padding(.bottom, 4)
      Divider()
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(filtered, id: \.self) { code in
            HStack {
              Text(name(code)).fixedSize(horizontal: false, vertical: true)
              Spacer()
              control(code)
            }.frame(minHeight: 34).contentShape(Rectangle())
            if code != filtered.last { Divider() }
          }
        }.padding(.trailing, 1)
      }.frame(height: min(174, max(104, (NSScreen.main?.visibleFrame.height ?? 740) - 558))).id(
        m.query
      )
      .overlay {
        if filtered.isEmpty && !m.query.isEmpty {
          Text("No languages found").foregroundStyle(.secondary)
        }
      }
    }
  }
  @ViewBuilder func control(_ code: String) -> some View {
    let pairs = m.cataloguePairs(code)
    let pending = m.missing(code)
    if let active = m.downloading, pairs.contains(active) {
      ProgressView().controlSize(.small).accessibilityLabel("Downloading " + name(code))
    } else if let first = pending.first {
      let item = m.retry.flatMap { pending.contains($0) ? $0 : nil } ?? first
      let action = m.retry == item ? "Retry download" : "Download"
      let next = m.nextDownload(item)
      let part = next?.pair ?? item
      let provider = next?.local == true ? "Argos" : "Apple"
      let detail = action + " " + provider + " " + name(part.from) + " → " + name(part.to)
      Button {
        m.startDownload(item)
      } label: {
        Image(systemName: m.retry == item ? "arrow.clockwise.circle" : "arrow.down.circle")
          .font(.system(size: 16, weight: .medium)).foregroundStyle(Color.accentColor).frame(
            width: 28, height: 28
          ).contentShape(Rectangle())
      }.buttonStyle(.borderless).disabled(m.downloading != nil)
        .accessibilityLabel(detail)
        .help(m.retry == item ? m.downloadError ?? detail : detail)
    } else if pairs.contains(where: { m.needsIntelligence.contains($0) }) {
      Text("Requires Apple Intelligence").font(.callout).foregroundStyle(.secondary)
    } else if !pairs.isEmpty && pairs.allSatisfy({ m.statuses[$0] == .unsupported }) {
      Image(systemName: "minus.circle").foregroundStyle(.secondary).help(
        "Unavailable with the selected languages"
      ).accessibilityLabel("Unavailable")
    }
  }
}
