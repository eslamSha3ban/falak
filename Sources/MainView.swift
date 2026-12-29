import SwiftUI

struct MainView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label(L("الرئيسية", "Home"), systemImage: "house.fill") }
            ForEach(Kind.allCases) { kind in
                SectionView(kind: kind)
                    .tabItem { Label(kind.title, systemImage: kind.icon) }
            }
            SettingsView()
                .tabItem { Label(L("الإعدادات", "Settings"), systemImage: "gearshape.fill") }
        }
    }
}

/// Destination for any item: series and movies get a details page.
struct ItemLink<Content: View>: View {
    @EnvironmentObject var store: Store
    let item: MediaItem
    var queue: [MediaItem] = []
    @ViewBuilder var content: () -> Content

    var body: some View {
        Group {
            if item.kind == .live {
                Button(action: playLive, label: content)
            } else {
                NavigationLink(value: item, label: content)
            }
        }
        .buttonStyle(.plain)
        .contextMenu { FavoriteButton(item: item) }
    }

    private func playLive() {
        guard let video = store.playable(item) else { return }
        store.play(video, queue: queue.compactMap { store.playable($0) })
    }
}

struct ContinueCard: View {
    let saved: WatchProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.white.opacity(0.06)
                .frame(width: 210, height: 118)
                .overlay { RemoteImage(url: saved.item.image, placeholder: saved.item.kind.icon) }
                .overlay { Image(systemName: "play.fill").font(.title2).padding(14).glass(Circle()) }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            ProgressView(value: saved.fraction)
            Text(saved.title).font(.caption).lineLimit(1)
        }
        .frame(width: 210)
    }
}

