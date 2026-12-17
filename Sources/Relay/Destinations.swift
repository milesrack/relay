import SwiftUI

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
      ForEach(m.destinations, id: \.self) { code in
        Button {
          m.select(code)
        } label: {
          if code == m.output {
            Label(name(code), systemImage: "checkmark")
          } else {
            Text(name(code))
          }
        }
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
    if m.downloading == code {
      Button(action: m.cancelDownload) {
        ProgressView().controlSize(.small).frame(width: 28, height: 28)
      }.buttonStyle(.borderless).accessibilityLabel("Cancel download for " + name(code))
        .help("Cancel download")
    } else if !pending.isEmpty {
      let action = m.retry == code ? "Retry download" : "Download"
      let detail = action + " " + name(code)
      Button {
        m.startDownload(code)
      } label: {
        Image(systemName: m.retry == code ? "arrow.clockwise.circle" : "arrow.down.circle")
          .font(.system(size: 16, weight: .medium)).foregroundStyle(Color.accentColor).frame(
            width: 28, height: 28
          ).contentShape(Rectangle())
      }.buttonStyle(.borderless).disabled(m.downloading != nil || !Offline.enabled)
        .accessibilityLabel(detail)
        .help(m.retry == code ? m.downloadError ?? detail : detail)
    } else if !pairs.isEmpty && pairs.allSatisfy({ m.statuses[$0] == .unsupported }) {
      Image(systemName: "minus.circle").foregroundStyle(.secondary).help(
        "Unavailable with the selected languages"
      ).accessibilityLabel("Unavailable")
    }
  }
}
