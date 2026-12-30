import SwiftUI

enum Theme {
    static let accent = Color(red: 1.0, green: 0.36, blue: 0.62)

    private static func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }

    static let home = [c(124, 77, 255), c(255, 64, 160)]
    static let search = [c(0, 184, 169), c(41, 121, 255)]
    static let settings = [c(88, 101, 242), c(0, 172, 193)]
    static func colors(_ kind: Kind) -> [Color] {
        switch kind {
        case .live: return [c(255, 82, 82), c(255, 152, 0)]
        case .movie: return [c(41, 121, 255), c(0, 188, 212)]
        case .series: return [c(233, 30, 140), c(156, 39, 176)]
        }
    }
    static let palette = [home, colors(.movie), colors(.live), colors(.series), search,
                          [c(67, 160, 71), c(38, 198, 218)], [c(255, 112, 67), c(236, 64, 122)]]
}

struct Backdrop: View {
    var colors = Theme.home

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.09, green: 0.07, blue: 0.20),
                                    Color(red: 0.05, green: 0.04, blue: 0.12),
                                    Color(red: 0.13, green: 0.05, blue: 0.19)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            // Soft colour pools give the glass something to refract.
            RadialGradient(colors: [colors[0].opacity(0.42), .clear], center: .topTrailing, startRadius: 0, endRadius: 620)
            RadialGradient(colors: [colors[1].opacity(0.34), .clear], center: .bottomLeading, startRadius: 0, endRadius: 640)
            RadialGradient(colors: [colors[0].opacity(0.16), .clear], center: .center, startRadius: 0, endRadius: 500)
        }
        .ignoresSafeArea()
    }
}

/// Cards rise a little under the pointer.
struct HoverLift: ViewModifier {
    @State private var over = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(over ? 1.05 : 1)
            .shadow(color: .black.opacity(over ? 0.45 : 0), radius: 14, y: 8)
            .zIndex(over ? 1 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: over)
            .onHover { over = $0 }
    }
}

extension View {
    func hoverLift() -> some View { modifier(HoverLift()) }

    /// Liquid Glass on iOS/macOS 26; a frosted, lit-edge imitation on older systems.
    @ViewBuilder
    func glass<S: Shape>(_ shape: S, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self
                .background {
                    shape.fill(.ultraThinMaterial)
                        .shadow(color: .black.opacity(0.3), radius: 10, y: 5)
                }
                .overlay {
                    shape.fill(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .top, endPoint: .center))
                        .allowsHitTesting(false)
                }
                .overlay {
                    shape.stroke(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.08), .white.opacity(0.25)],
                                                startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                        .allowsHitTesting(false)
                }
        }
    }
    func card(_ radius: CGFloat = 18) -> some View {
        glass(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct RemoteImage: View {
    let url: String
    var fill = true
    var placeholder = "photo"

    var body: some View {
        AsyncImage(url: URL(string: url)) { phase in
            if let image = phase.image {
                image.resizable().aspectRatio(contentMode: fill ? .fill : .fit)
            } else {
                Image(systemName: placeholder).font(.title).foregroundStyle(.secondary)
            }
        }
    }
}

struct Poster: View {
    @EnvironmentObject var store: Store
    let item: MediaItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.white.opacity(0.06)
                .aspectRatio(item.kind == .live ? 1.3 : 0.67, contentMode: .fit)
                .overlay {
                    RemoteImage(url: item.image, fill: item.kind != .live, placeholder: item.kind.icon)
                        .padding(item.kind == .live ? 10 : 0)
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if store.isFavorite(item) {
                        Image(systemName: "heart.fill").foregroundStyle(.pink).padding(6).glass(Circle()).padding(4)
                    }
                }
            Text(item.name).font(.caption).lineLimit(2, reservesSpace: true)
        }
        .contentShape(Rectangle())
    }
}

struct FavoriteButton: View {
    @EnvironmentObject var store: Store
    let item: MediaItem

    var body: some View {
        Button { store.toggleFavorite(item) } label: {
            Label(store.isFavorite(item) ? L("شيل من المفضلة", "Remove from favorites") : L("ضيف للمفضلة", "Add to favorites"),
                  systemImage: store.isFavorite(item) ? "heart.fill" : "heart")
        }
    }
}
