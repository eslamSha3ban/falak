import SwiftUI

enum Theme {
    static let accent = Color(red: 0.36, green: 0.62, blue: 1.0)
}

struct Backdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.07, green: 0.09, blue: 0.20),
                                    Color(red: 0.03, green: 0.03, blue: 0.07),
                                    Color(red: 0.10, green: 0.04, blue: 0.16)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            // Soft colour pools give the glass something to refract.
            RadialGradient(colors: [Theme.accent.opacity(0.28), .clear], center: .topTrailing, startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Color.purple.opacity(0.25), .clear], center: .bottomLeading, startRadius: 0, endRadius: 560)
        }
        .ignoresSafeArea()
    }
}

extension View {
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
    @ViewBuilder
    func inlineTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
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
