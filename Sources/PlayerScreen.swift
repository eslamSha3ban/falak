import SwiftUI
#if os(macOS)
import AppKit
#endif

struct PlayerScreen: View {
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) private var phase
    let video: Playable

    @StateObject private var model = PlayerModel()
    @State private var controls = true
    @State private var locked = false
    @State private var fill = false
    @State private var scrubbing: Double?
    @State private var programs: [Program] = []
    @State private var hideTask: Task<Void, Never>?
    @State private var portrait = false
    @State private var lastSaved = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                VideoSurface(view: model.surface)
                    .scaleEffect(fill ? fillScale(geo.size) : 1)
                    .allowsHitTesting(false)
                tapAreas
                if model.buffering && !model.failed { ProgressView().controlSize(.large).tint(.white) }
                if model.failed { failure }
            }
            .clipped()
        }
        .ignoresSafeArea()
        .overlay { if controls || model.failed { controlsLayer } }
        .environment(\.layoutDirection, .leftToRight)
        #if os(iOS)
        .statusBarHidden(!controls)
        .persistentSystemOverlays(.hidden)
        #endif
        .onAppear(perform: begin)
        .onDisappear(perform: end)
        .onChange(of: model.position) { _, value in
            if abs(value - lastSaved) > 5_000 { save() }
        }
        .onChange(of: model.ended) { _, done in if done { finished() } }
        .onChange(of: phase) { _, value in if value != .active { save() } }
        .task { await loadGuide() }
    }

    private var hasQueue: Bool { store.queue.count > 1 }

    private func fillScale(_ area: CGSize) -> CGFloat {
        let v = model.videoSize
        guard v.width > 0, v.height > 0, area.width > 0, area.height > 0 else { return 1 }
        let a = area.width / area.height, b = v.width / v.height
        return max(a / b, b / a)
    }

    private var tapAreas: some View {
        HStack(spacing: 0) {
            tapArea(seconds: -10)
            tapArea(seconds: 10)
        }
    }
    private func tapArea(seconds: Int) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { if !locked && !video.isLive { model.skip(seconds) } }
            .onTapGesture { toggleControls() }
    }

    private var failure: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").font(.largeTitle)
            Text("مش قادر أشغّل الفيديو ده")
            Button("حاول تاني") { model.retry() }.buttonStyle(.borderedProminent)
        }
        .padding(24)
        .card()
    }

    @ViewBuilder
    private var controlsLayer: some View {
        if locked {
            VStack {
                Spacer()
                circle("lock.fill") { locked = false; scheduleHide() }
            }
            .padding()
        } else {
            VStack {
                topBar
                Spacer()
                if !model.failed { centerButtons }
                Spacer()
                bottomBar
            }
            .padding()
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            circle("xmark") { close() }
            VStack(alignment: .leading, spacing: 2) {
                Text(video.title).font(.headline).lineLimit(1)
                if let now = programs.first {
                    Text("دلوقتي: " + now.title).font(.caption).lineLimit(1)
                }
                if programs.count > 1 {
                    Text("بعده: " + programs[1].title).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .card(14)
            Spacer()
            circle(store.isFavorite(video.item) ? "heart.fill" : "heart") { store.toggleFavorite(video.item) }
            tracksMenu
            circle(fill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") { fill.toggle() }
            #if os(iOS)
            circle("rotate.right") {
                portrait.toggle()
                AppDelegate.rotate(to: portrait ? .portrait : .landscape)
            }
            circle("lock.open") { locked = true; scheduleHide() }
            #else
            circle("macwindow") { NSApp.keyWindow?.toggleFullScreen(nil) }
            #endif
        }
    }

    private var tracksMenu: some View {
        Menu {
            Menu("الصوت") {
                ForEach(model.audioTracks) { track in
                    Button(track.name) { model.selectAudio(track.id) }
                }
            }
            Menu("الترجمة") {
                ForEach(model.subtitleTracks) { track in
                    Button(track.name) { model.selectSubtitle(track.id) }
                }
            }
            if !video.isLive {
                Menu("السرعة") {
                    ForEach([Float(0.5), 0.75, 1, 1.25, 1.5, 2], id: \.self) { value in
                        Button(String(format: "%gx", Double(value)) + (value == model.rate ? " ✓" : "")) { model.setRate(value) }
                    }
                }
            }
        } label: {
            Image(systemName: "captions.bubble").frame(width: 40, height: 40).glass(Circle(), interactive: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var centerButtons: some View {
        HStack(spacing: 36) {
            if hasQueue { circle("backward.end.fill", size: 52) { store.step(-1) } }
            if !video.isLive { circle("gobackward.10", size: 56) { model.skip(-10) } }
            circle(model.isPlaying ? "pause.fill" : "play.fill", size: 72) { model.toggle() }
            if !video.isLive { circle("goforward.10", size: 56) { model.skip(10) } }
            if hasQueue { circle("forward.end.fill", size: 52) { store.step(1) } }
        }
    }

    @ViewBuilder
    private var bottomBar: some View {
        if video.isLive {
            Label("مباشر", systemImage: "dot.radiowaves.left.and.right")
                .font(.caption.bold()).foregroundStyle(.red)
                .padding(.horizontal, 14).padding(.vertical, 8).card(20)
        } else if model.duration > 0 {
            HStack(spacing: 12) {
                Text(clock(Int(scrubbing ?? Double(model.position))))
                Slider(value: Binding(get: { scrubbing ?? Double(min(model.position, model.duration)) },
                                      set: { scrubbing = $0 }),
                       in: 0...Double(model.duration)) { editing in
                    if editing {
                        hideTask?.cancel()
                    } else {
                        if let target = scrubbing { model.seek(to: Int(target)) }
                        scrubbing = nil
                        scheduleHide()
                    }
                }
                Text(clock(model.duration))
            }
            .font(.caption.monospacedDigit())
            .padding(.horizontal, 16).padding(.vertical, 8)
            .card(24)
        }
    }

    private func circle(_ icon: String, size: CGFloat = 40, action: @escaping () -> Void) -> some View {
        Button {
            action()
            scheduleHide()
        } label: {
            Image(systemName: icon)
                .font(.system(size: size * 0.42, weight: .semibold))
                .frame(width: size, height: size)
                .contentShape(Circle())
                .glass(Circle(), interactive: true)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(shortcut(icon))
    }

    private func shortcut(_ icon: String) -> KeyboardShortcut? {
        switch icon {
        case "xmark": return .cancelAction
        case "play.fill", "pause.fill": return KeyboardShortcut(.space, modifiers: [])
        case "gobackward.10": return KeyboardShortcut(.leftArrow, modifiers: [])
        case "goforward.10": return KeyboardShortcut(.rightArrow, modifiers: [])
        default: return nil
        }
    }

    private func clock(_ ms: Int) -> String {
        let s = ms / 1000
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%02d:%02d", s / 60, s % 60)
    }

    private func toggleControls() {
        withAnimation { controls.toggle() }
        if controls { scheduleHide() }
    }
    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled && model.isPlaying { withAnimation { controls = false } }
        }
    }

    private func begin() {
        let saved = store.progress[video.id]
        let resumeAt = (saved?.finished ?? true) ? 0 : saved?.position ?? 0
        model.start(urls: video.urls, isLive: video.isLive, resumeAt: resumeAt)
        scheduleHide()
    }
    private func save() {
        lastSaved = model.position
        store.record(video, position: model.position, duration: model.duration)
    }
    private func end() {
        save()
        hideTask?.cancel()
        model.stop()
    }
    private func close() { store.playing = nil }

    /// Marks the video watched, then plays the next episode if there is one.
    private func finished() {
        store.record(video, position: model.duration, duration: model.duration)
        model.position = model.duration
        if video.episodeID != nil, let i = store.queue.firstIndex(where: { $0.id == video.id }), i + 1 < store.queue.count {
            store.step(1)
        } else {
            close()
        }
    }

    private func loadGuide() async {
        guard video.isLive, let api = store.api else { return }
        programs = (try? await api.epg(video.item.streamID))?.filter { $0.end > Date() } ?? []
    }
}
