import SwiftUI

struct RemoteView: View {
    @Environment(RemoteModel.self) private var model

    var body: some View {
        @Bindable var model = model

        GeometryReader { geo in
            let compact = geo.size.height < 700
            let key: CGFloat = compact ? 62 : 70
            let gap: CGFloat = compact ? 14 : 18

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, 6)

                Spacer(minLength: compact ? 10 : 20)

                // The remote itself: one glass slab holding every control.
                VStack(spacing: compact ? 18 : 26) {
                    Clickpad(onKey: { model.press($0) },
                             onHoldBegan: { model.holdBegan($0) },
                             onHoldEnded: { model.holdEnded($0) })
                        .frame(maxWidth: compact ? 220 : 250)

                    buttonCluster(key: key, gap: gap)
                    playbackRow(compact: compact)
                }
                .padding(.horizontal, compact ? 22 : 28)
                .padding(.vertical, compact ? 18 : 24)
                .background { remoteBody }
                .padding(.horizontal, 20)

                Spacer(minLength: 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(background)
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
        .sheet(isPresented: $model.showApps) {
            AppsSheet()
                .presentationDetents([.medium, .large])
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
        .task { model.start() }
    }

    private var topBar: some View {
        GlassGroup(spacing: 16) {
            HStack(spacing: 12) {
                GlassIconButton(systemImage: "keyboard", label: "Keyboard") {
                    if model.device == nil { model.showPicker = true } else { model.showKeyboard = true }
                }
                GlassIconButton(systemImage: "square.grid.2x2", label: "Apps") {
                    if model.device == nil { model.showPicker = true } else { model.showApps = true }
                }
                Spacer(minLength: 0)
                StatusPill(name: model.device?.name, status: model.status) {
                    model.showPicker = true
                }
                Spacer(minLength: 0)
                GlassIconButton(systemImage: "power", label: "Power") {
                    model.press(.power)
                }
            }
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

    /// The remote's body: a dark slab with a lit edge, like the aluminium Siri Remote seen at night.
    private var remoteBody: some View {
        let shape = RoundedRectangle(cornerRadius: 46, style: .continuous)
        return shape
            .fill(LinearGradient(colors: [Color.white.opacity(0.075), Color.white.opacity(0.015)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay { shape.stroke(Palette.rim, lineWidth: 1) }
            .shadow(color: .black.opacity(0.6), radius: 30, y: 16)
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

/// Device name and Online/Offline in a Liquid Glass capsule. Tap to choose a device.
struct StatusPill: View {
    let name: String?
    let status: RemoteModel.Status
    let action: () -> Void

    private var statusText: String {
        switch status {
        case .online: return "Online"
        case .offline: return name == nil ? "No device" : "Offline"
        case .searching: return "Searching…"
        }
    }

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            VStack(spacing: 1) {
                HStack(spacing: 4) {
                    Text(name ?? "Choose Roku")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Palette.secondaryText)
                }
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(status == .online ? Color.white.opacity(0.85) : Palette.secondaryText)
                    .contentTransition(.opacity)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .frame(height: 46)
            .frame(maxWidth: 220)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .liquidGlass(in: Capsule())
        .animation(.easeInOut(duration: 0.2), value: status)
        .accessibilityLabel("\(name ?? "No Roku selected"), \(statusText)")
        .accessibilityHint("Choose a Roku device")
    }
}
