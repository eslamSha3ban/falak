import SwiftUI

struct MainView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("الرئيسية", systemImage: "house.fill") }
            ForEach(Kind.allCases) { kind in
                SectionView(kind: kind)
                    .tabItem { Label(kind.title, systemImage: kind.icon) }
            }
            SettingsView()
                .tabItem { Label("الإعدادات", systemImage: "gearshape.fill") }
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

struct HomeView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if !store.continueWatching.isEmpty { continueRow }
                        ForEach(Kind.allCases) { kind in favoriteRow(kind) }
                        if store.continueWatching.isEmpty && store.favorites.isEmpty {
                            ContentUnavailableView("أهلاً بيك", systemImage: "sparkles.tv",
                                description: Text("اللي تتفرج عليه والمفضلة هيظهروا هنا"))
                        }
                    }
                    .padding(.vertical)
                }
            }
            .navigationTitle("Falak")
            .navigationDestination(for: MediaItem.self) { DetailsView(item: $0) }
        }
    }

    private var continueRow: some View {
        VStack(alignment: .leading) {
            Text("كمّل المشاهدة").font(.title3.bold()).padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(store.continueWatching) { saved in
                        Button { store.resume(saved) } label: { ContinueCard(saved: saved) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("شيل من القايمة", role: .destructive) { store.removeProgress(itemID: saved.item.id) }
                            }
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    @ViewBuilder
    private func favoriteRow(_ kind: Kind) -> some View {
        let list = store.favorites.filter { $0.kind == kind }
        if !list.isEmpty {
            VStack(alignment: .leading) {
                Text("المفضلة • " + kind.title).font(.title3.bold()).padding(.horizontal)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(list) { item in
                            ItemLink(item: item, queue: list) { Poster(item: item).frame(width: 115) }
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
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

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            Form {
                Section("الحساب") {
                    LabeledContent("المستخدم", value: store.account?.username ?? "")
                    LabeledContent("السيرفر", value: store.account?.server ?? "")
                    if let date = store.info.expires {
                        LabeledContent("الاشتراك لحد", value: date.formatted(date: .long, time: .omitted))
                    }
                    if !store.info.maxConnections.isEmpty {
                        LabeledContent("الأجهزة المتصلة", value: "\(store.info.active) / \(store.info.maxConnections)")
                    }
                }
                Section {
                    Button("تحديث القنوات والأفلام") {
                        Task { for kind in Kind.allCases { await store.load(kind, force: true) } }
                    }
                    if !store.loading.isEmpty { ProgressView() }
                    Button("مسح سجل المشاهدة") { store.clearHistory() }
                    Button("تسجيل خروج", role: .destructive) { confirmLogout = true }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("الإعدادات")
            .task { await store.refreshInfo() }
            .confirmationDialog("تسجيل خروج؟", isPresented: $confirmLogout) {
                Button("خروج", role: .destructive) { store.logout() }
            }
        }
    }
}
