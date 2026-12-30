import SwiftUI

enum Route: Hashable {
    case home, search, settings
    case section(Kind)
    case list(Kind, Filter)
    case details(MediaItem)

    var isTab: Bool {
        switch self {
        case .home, .search, .settings, .section: return true
        case .list, .details: return false
        }
    }

    var title: String {
        switch self {
        case .home: return L("الرئيسية", "Home")
        case .search: return L("بحث", "Search")
        case .settings: return L("الإعدادات", "Settings")
        case .section(let kind): return kind.title
        case .list(_, let filter): return filter.title
        case .details(let item): return item.name
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .search: return "magnifyingglass"
        case .settings: return "gearshape.fill"
        case .section(let kind): return kind.icon
        case .list(let kind, _): return kind.icon
        case .details(let item): return item.kind.icon
        }
    }

    var colors: [Color] {
        switch self {
        case .home: return Theme.home
        case .search: return Theme.search
        case .settings: return Theme.settings
        case .section(let kind), .list(let kind, _): return Theme.colors(kind)
        case .details(let item): return Theme.colors(item.kind)
        }
    }

    static let tabs: [Route] = [.home, .section(.live), .section(.movie), .section(.series), .search, .settings]
}

/// Browser-like history: every page visited can be reached again with back and forward.
@MainActor
final class Nav: ObservableObject {
    struct Entry: Identifiable {
        let id = UUID()
        let route: Route
    }

    struct Page: Identifiable {
        let id: UUID
        let route: Route
        let position: Int
    }

    @Published private(set) var entries = [Entry(route: .home)]
    @Published private(set) var index = 0
    /// Bumped by the refresh button so an open series reloads its episodes.
    @Published private(set) var tick = 0
    @Published private(set) var refreshing = false
    @Published var toast = ""

    var route: Route { entries[index].route }
    var tab: Route { entries[0...index].last { $0.route.isTab }?.route ?? .home }
    var canGoBack: Bool { index > 0 }
    var canGoForward: Bool { index < entries.count - 1 }

    static let motion = Animation.spring(response: 0.45, dampingFraction: 0.84)

    /// Pages near the current one stay alive, so they keep their scroll position.
    var alive: [Page] {
        entries.enumerated().compactMap { offset, entry in
            abs(offset - index) <= 5 ? Page(id: entry.id, route: entry.route, position: offset - index) : nil
        }
    }

    func go(_ route: Route) {
        guard route != self.route else { return }
        withAnimation(Self.motion) {
            entries.removeSubrange((index + 1)...)
            entries.append(Entry(route: route))
            if entries.count > 40 { entries.removeFirst() }
            index = entries.count - 1
        }
    }

    func back() { if canGoBack { withAnimation(Self.motion) { index -= 1 } } }
    func forward() { if canGoForward { withAnimation(Self.motion) { index += 1 } } }

    /// Fetches what is new for the page on screen.
    func refresh(_ store: Store) {
        guard !refreshing else { return }
        refreshing = true
        let route = self.route
        let kinds: [Kind]
        switch route {
        case .home: kinds = [.movie, .series]
        case .section(let kind), .list(let kind, _): kinds = [kind]
        case .details(let item): kinds = [item.kind]
        case .search, .settings: kinds = Kind.allCases
        }
        Task {
            if case .details = route { tick += 1 }
            var failure = ""
            for kind in kinds {
                await store.load(kind, force: true)
                if let error = store.errors[kind] { failure = error }
            }
            if route == .home {
                await store.syncNow()
                await store.buildHome()
            }
            refreshing = false
            toast = failure.isEmpty ? L("المحتوى اتحدث ✓", "Content updated ✓") : failure
            let shown = toast
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if toast == shown { toast = "" }
        }
    }
}
