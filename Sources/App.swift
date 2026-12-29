import SwiftUI
#if os(iOS)
import UIKit
import AVFoundation

final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientations: UIInterfaceOrientationMask = .portrait

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        if UIDevice.current.userInterfaceIdiom == .pad { Self.orientations = .all }
        return true
    }
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Self.orientations
    }

    /// Rotates the screen from code, so it works even with the system rotation lock on.
    static func rotate(to mask: UIInterfaceOrientationMask) {
        orientations = mask
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
    }
}
#endif

@main
struct FalakApp: App {
    #if os(iOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    #endif
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                #if os(macOS)
                .frame(minWidth: 900, minHeight: 600)
                #endif
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) private var phase
    @AppStorage("lang") private var language = "ar"
    #if os(macOS)
    @StateObject private var updater = Updater()
    #endif
    private let ticker = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    var body: some View {
        content
            // Rebuild every screen when the language changes.
            .id(language)
            .environment(\.layoutDirection, language == "en" ? .leftToRight : .rightToLeft)
            .environment(\.locale, Locale(identifier: language))
            .task { await store.syncNow() }
            .onChange(of: phase) { _, value in
                if value == .active {
                    Task {
                        await store.syncNow()
                        await store.refreshIfStale()
                    }
                }
            }
            // Pick up what the other device watched without pressing anything.
            .onReceive(ticker) { _ in
                if store.playing == nil {
                    Task {
                        await store.syncNow()
                        await store.refreshIfStale()
                    }
                }
            }
            #if os(macOS)
            .environmentObject(updater)
            .background(WindowChrome(hidden: store.playing != nil))
            .task { await updater.check() }
            .alert(L("فيه تحديث جديد", "Update available"),
                   isPresented: Binding(get: { updater.available != nil && store.playing == nil && !updater.busy },
                                        set: { if !$0 { updater.available = nil } })) {
                Button(L("حدّث دلوقتي", "Update now")) { Task { await updater.install() } }
                Button(L("بعدين", "Later"), role: .cancel) {}
            }
            #endif
    }

    private var content: some View {
        ZStack {
            if store.account == nil {
                LoginView()
            } else {
                MainView()
                    #if os(macOS)
                    .toolbar(store.playing == nil ? .automatic : .hidden, for: .windowToolbar)
                    #endif
            }
            if let video = store.playing {
                PlayerScreen(video: video)
                    .id(video.id)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        #if os(iOS)
        .onChange(of: store.playing == nil) { _, closed in
            let pad = UIDevice.current.userInterfaceIdiom == .pad
            AppDelegate.rotate(to: closed ? (pad ? .all : .portrait) : .landscape)
            UIApplication.shared.isIdleTimerDisabled = !closed
        }
        #endif
    }
}

#if os(macOS)
/// Removes the title bar and toolbar while a video plays, so full screen is only video.
struct WindowChrome: NSViewRepresentable {
    let hidden: Bool

    final class Coordinator {
        var applied = false
        var hadFullSize = false
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        let state = context.coordinator
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            if hidden {
                if !state.applied {
                    state.hadFullSize = window.styleMask.contains(.fullSizeContentView)
                    state.applied = true
                }
                window.styleMask.insert(.fullSizeContentView)
                window.titleVisibility = .hidden
                window.titlebarAppearsTransparent = true
                window.toolbar?.isVisible = false
            } else if state.applied {
                state.applied = false
                if !state.hadFullSize { window.styleMask.remove(.fullSizeContentView) }
                window.titleVisibility = .visible
                window.titlebarAppearsTransparent = false
                window.toolbar?.isVisible = true
            }
        }
    }
}
#endif
