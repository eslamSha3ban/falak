import SwiftUI

struct MainView: View {
    @EnvironmentObject var store: Store
    @StateObject private var nav = Nav()
    @Namespace private var pill

    var body: some View {
        ZStack {
            Backdrop(colors: nav.route.colors)
                .animation(.easeInOut(duration: 0.6), value: nav.tab)
            pages
                .safeAreaInset(edge: .top, spacing: 0) { topBar }
                #if os(iOS)
                .safeAreaInset(edge: .bottom, spacing: 0) { tabBar.padding(.horizontal, 8) }
                #endif
        }
        .overlay(alignment: .bottom) {
            if !nav.toast.isEmpty {
                Text(nav.toast).font(.callout.bold())
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .glass(Capsule())
                    .padding(.bottom, 90)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Nav.motion, value: nav.toast)
        .environmentObject(nav)
    }

    private var pages: some View {
        ZStack {
            ForEach(nav.alive) { page in
                content(page.route)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .scaleEffect(page.position < 0 ? 0.94 : 1)
                    .offset(x: page.position == 0 ? 0 : page.position < 0 ? -60 : 90)
                    .blur(radius: page.position == 0 ? 0 : 6)
                    .opacity(page.position == 0 ? 1 : 0)
                    .allowsHitTesting(page.position == 0)
                    .accessibilityHidden(page.position != 0)
                    .zIndex(page.position == 0 ? 1 : 0)
                    .transition(.asymmetric(insertion: .offset(x: 90).combined(with: .opacity), removal: .opacity))
            }
        }
    }

    @ViewBuilder
    private func content(_ route: Route) -> some View {
        switch route {
        case .home: HomeView()
        case .search: SearchView()
        case .settings: SettingsView()
        case .section(let kind): SectionView(kind: kind)
        case .list(let kind, let filter): ItemGrid(kind: kind, filter: filter)
        case .details(let item): DetailsView(item: item)
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            barButton("chevron.backward", L("رجوع", "Back"), nav.canGoBack) { nav.back() }
                .keyboardShortcut("[", modifiers: .command)
            barButton("chevron.forward", L("قدّام", "Forward"), nav.canGoForward) { nav.forward() }
                .keyboardShortcut("]", modifiers: .command)
            Spacer(minLength: 4)
            #if os(macOS)
            tabBar
            Spacer(minLength: 4)
            Button("") { nav.go(.search) }
                .keyboardShortcut("f", modifiers: .command)
                .frame(width: 0, height: 0).opacity(0)
            #else
            Text(nav.route.title).font(.headline).lineLimit(1)
            Spacer(minLength: 4)
            Color.clear.frame(width: 0, height: 1)
            #endif
            refreshButton
                .keyboardShortcut("r", modifiers: .command)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func barButton(_ icon: String, _ label: String, _ enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 36, height: 36)
                .contentShape(Circle())
                .glass(Circle(), interactive: true)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .help(label)
        .accessibilityLabel(label)
    }

    private var refreshButton: some View {
        Button { nav.refresh(store) } label: {
            Group {
                if nav.refreshing { ProgressView().controlSize(.small) }
                else { Image(systemName: "arrow.clockwise").font(.system(size: 15, weight: .bold)) }
            }
            .frame(width: 36, height: 36)
            .contentShape(Circle())
            .glass(Circle(), interactive: true)
        }
        .buttonStyle(.plain)
        .help(L("هات الجديد", "Check for new content"))
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(Route.tabs, id: \.self) { tab in tabButton(tab) }
        }
        .padding(5)
        .glass(Capsule())
    }

    private func tabButton(_ tab: Route) -> some View {
        let selected = nav.tab == tab
        return Button { nav.go(tab) } label: {
            Group {
                #if os(macOS)
                HStack(spacing: 6) {
                    Image(systemName: tab.icon)
                    Text(tab.title)
                }
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                #else
                VStack(spacing: 3) {
                    Image(systemName: tab.icon).font(.system(size: 17, weight: .semibold)).frame(height: 20)
                    Text(tab.title).font(.system(size: 9.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                #endif
            }
            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.65))
            .background {
                if selected {
                    Capsule()
                        .fill(LinearGradient(colors: tab.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .shadow(color: tab.colors[0].opacity(0.55), radius: 8, y: 3)
                        .matchedGeometryEffect(id: "pill", in: pill)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Destination for any item: series and movies get a details page.
struct ItemLink<Content: View>: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    let item: MediaItem
    var queue: [MediaItem] = []
    @ViewBuilder var content: () -> Content

    var body: some View {
        Button(action: open, label: content)
            .buttonStyle(.plain)
            .hoverLift()
            .contextMenu { FavoriteButton(item: item) }
    }

    private func open() {
        if item.kind != .live { nav.go(.details(item)) }
        else if let video = store.playable(item) {
            store.play(video, queue: queue.compactMap { store.playable($0) })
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
                .tint(Theme.colors(saved.item.kind)[0])
            Text(saved.title).font(.caption).lineLimit(1)
        }
        .frame(width: 210)
    }
}
