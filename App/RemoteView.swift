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

                Spacer(minLength: compact ? 12 : 24)

                Clickpad { model.press($0) }
                    .frame(maxWidth: compact ? 250 : 300)
                    .padding(.horizontal, 40)

                Spacer(minLength: compact ? 18 : 32)

                // Siri Remote layout: back | TV, play/pause | volume, mute | volume
                HStack(alignment: .top, spacing: 44) {
                    VStack(spacing: gap) {
                        CircleKey(systemImage: "chevron.left", label: "Back", size: key) { model.press(.back) }
                        CircleKey(systemImage: "playpause.fill", label: "Play or pause", size: key) { model.press(.play) }
                        CircleKey(systemImage: "speaker.slash.fill", label: "Mute", size: key, iconSize: 20) { model.press(.volumeMute) }
                    }
                    VStack(spacing: gap) {
                        CircleKey(systemImage: "house.fill", label: "Home", size: key, iconSize: 21) { model.press(.home) }
                        VolumeRocker(width: key, height: key * 2 + gap,
                                     onUp: { model.press(.volumeUp) },
                                     onDown: { model.press(.volumeDown) })
                    }
                }

                Spacer(minLength: compact ? 16 : 28)

                // Playback row, quieter than the main keys.
                HStack(spacing: compact ? 18 : 24) {
                    CircleKey(systemImage: "backward.fill", label: "Rewind", size: 52, iconSize: 17) { model.press(.rewind) }
                    CircleKey(systemImage: "gobackward", label: "Instant replay", size: 52, iconSize: 17) { model.press(.instantReplay) }
                    CircleKey(systemImage: "asterisk", label: "Options", size: 52, iconSize: 17) { model.press(.options) }
                    CircleKey(systemImage: "forward.fill", label: "Fast forward", size: 52, iconSize: 17) { model.press(.forward) }
                }
                .opacity(0.92)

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

    /// Pure black with a faint white lift at the top so the glass has something to refract.
    private var background: some View {
        ZStack {
            Palette.background
            RadialGradient(colors: [Color.white.opacity(0.09), .clear],
                           center: .top, startRadius: 0, endRadius: 420)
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
