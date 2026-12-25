import SwiftUI

struct RemoteView: View {
    @Environment(RemoteModel.self) private var model

    /// Where the touchpad sits, so that swipes on it stay arrow presses.
    @State private var padFrame: CGRect = .zero
    /// The side the apps screen slides in from.
    @State private var appsEdge: Edge = .trailing

    var body: some View {
        @Bindable var model = model

        GeometryReader { geo in
            // Three sizes: small phones (SE), regular, and tall.
            let small: Bool = geo.size.height < 660
            let compact: Bool = geo.size.height < 760
            let key: CGFloat = small ? 54 : (compact ? 62 : 70)
            let gap: CGFloat = small ? 10 : (compact ? 14 : 18)

            VStack(spacing: small ? 10 : 16) {
                topBar
                    .padding(.horizontal, 24)
                    .padding(.top, 6)

                Clickpad(onKey: { model.press($0) },
                         onHoldBegan: { model.holdBegan($0) },
                         onHoldEnded: { model.holdEnded($0) },
                         onTouch: { model.noteActivity() })
                    .overlay(alignment: .top) { DeviceNameTag() }
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .global)
                    } action: { frame in
                        padFrame = frame
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 20)

                buttonCluster(key: key, gap: gap)

                playbackRow(compact: compact)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(background)
        .contentShape(Rectangle())
        .simultaneousGesture(sideSwipe)
        .overlay { appsOverlay }
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: model.showApps)
        .sheet(isPresented: $model.showPicker) {
            DevicePickerView()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $model.showKeyboard) {
            KeyboardSheet()
                .presentationDetents([.height(200)])
                .presentationDragIndicator(.visible)
        }
        .alert("Can't Control Roku", isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
        .accessibilityAction(named: "Apps") { toggleApps(swipedLeft: true) }
        .task { model.start() }
    }

    private var topBar: some View {
        HStack {
            GlassIconButton(systemImage: "keyboard", label: "Keyboard") {
                if model.device == nil { model.showPicker = true } else { model.showKeyboard = true }
            }
            Spacer()
            GlassIconButton(systemImage: "power", label: "Power") {
                model.press(.power)
            }
        }
    }

    /// A long sideways slide anywhere off the touchpad opens or closes the apps screen.
    private var sideSwipe: some Gesture {
        DragGesture(minimumDistance: 30, coordinateSpace: .global)
            .onEnded { (value: DragGesture.Value) in
                let dx: CGFloat = value.translation.width
                let dy: CGFloat = value.translation.height
                if abs(dx) < 80 || abs(dx) < abs(dy) * 1.5 { return }
                if !model.showApps && padFrame.contains(value.startLocation) { return }
                toggleApps(swipedLeft: dx < 0)
            }
    }

    private func toggleApps(swipedLeft: Bool) {
        if model.showApps {
            model.showApps = false
        } else if model.device == nil {
            model.showPicker = true
        } else {
            appsEdge = swipedLeft ? .trailing : .leading
            model.showApps = true
        }
    }

    @ViewBuilder
    private var appsOverlay: some View {
        if model.showApps {
            AppsScreen()
                .simultaneousGesture(sideSwipe)
                .transition(.move(edge: appsEdge))
                .accessibilityAddTraits(.isModal)
        }
    }

    /// Siri Remote layout: back | TV, play/pause | volume, mute | volume
    private func buttonCluster(key: CGFloat, gap: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 44) {
            VStack(spacing: gap) {
                CircleKey(systemImage: "chevron.left", label: "Back", size: key,
                          longPress: hold(.back)) { model.press(.back) }
                CircleKey(systemImage: "playpause.fill", label: "Play or pause", size: key,
                          longPress: hold(.play)) { model.press(.play) }
                CircleKey(systemImage: "speaker.slash.fill", label: "Mute", size: key, iconSize: 20) {
                    model.press(.volumeMute)
                }
            }
            VStack(spacing: gap) {
                CircleKey(systemImage: "house.fill", label: "Home", size: key, iconSize: 21,
                          longPress: hold(.home)) { model.press(.home) }
                VolumeRocker(width: key, height: key * 2 + gap,
                             onUp: { model.press(.volumeUp) },
                             onDown: { model.press(.volumeDown) })
            }
        }
    }

    /// Playback row, quieter than the main keys. Hold rewind / fast forward to scan.
    private func playbackRow(compact: Bool) -> some View {
        HStack(spacing: compact ? 16 : 20) {
            playbackKey("backward.fill", "Rewind", .rewind)
            playbackKey("gobackward", "Instant replay", .instantReplay)
            playbackKey("asterisk", "Options", .options)
            playbackKey("forward.fill", "Fast forward", .forward)
        }
        .opacity(0.92)
    }

    private func playbackKey(_ systemImage: String, _ label: String, _ key: RokuKey) -> some View {
        CircleKey(systemImage: systemImage, label: label, size: 48, iconSize: 16,
                  longPress: hold(key)) { model.press(key) }
    }

    /// Long press for a key: held down on the Roku until the finger lifts.
    private func hold(_ key: RokuKey) -> LongPress {
        LongPress(began: { model.holdBegan(key) }, ended: { model.holdEnded(key) })
    }

    /// Black with soft light at the top and bottom so the glass has something to refract.
    private var background: some View {
        ZStack {
            Palette.background
            RadialGradient(colors: [Color.white.opacity(0.11), .clear],
                           center: .top, startRadius: 0, endRadius: 460)
            RadialGradient(colors: [Color.white.opacity(0.05), .clear],
                           center: .bottom, startRadius: 0, endRadius: 380)
        }
        .ignoresSafeArea()
    }
}

/// The TV's name, shown inside the top of the touchpad. It fades away when the remote is
/// idle and comes back on the next touch. Tap it while it's showing to choose a device.
struct DeviceNameTag: View {
    @Environment(RemoteModel.self) private var model
    @State private var awake: Bool = true

    private var statusText: String {
        switch model.status {
        case .online: return "Online"
        case .offline: return model.device == nil ? "No device" : "Offline"
        case .searching: return "Searching…"
        }
    }

    var body: some View {
        // Stays put while there is a problem to tell you about.
        let visible: Bool = awake || model.status != .online
        return Button {
            Haptics.tap()
            model.showPicker = true
        } label: {
            label
        }
        .buttonStyle(.plain)
        .padding(.top, 14)
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(visible)
        .animation(.easeInOut(duration: 0.5), value: visible)
        .task(id: model.activity) { await fadeLater() }
        .accessibilityLabel("\(model.device?.name ?? "No Roku selected"), \(statusText)")
        .accessibilityHint("Choose a Roku device")
    }

    private var label: some View {
        VStack(spacing: 2) {
            Text(model.device?.name ?? "Choose Roku")
                .font(.headline)
                .lineLimit(1)
            Text(statusText)
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private func fadeLater() async {
        awake = true
        try? await Task.sleep(for: .seconds(4))
        if !Task.isCancelled { awake = false }
    }
}
