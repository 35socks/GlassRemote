import SwiftUI
import UIKit

// MARK: - Palette (black, white and glass)

enum Palette {
    static let background = Color.black
    static let icon = Color.white
    static let secondaryText = Color(white: 0.62)
    static let marker = Color.white.opacity(0.42)
    /// Tint laid over glass while a key is pressed.
    static let pressed = Color.white.opacity(0.16)
    /// Ring shown around a key while it is being long-pressed.
    static let heldRing = Color.white.opacity(0.8)
    /// Faint top-lit sheen inside every glass surface.
    static let sheen = LinearGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.015)],
                                      startPoint: .top, endPoint: .bottom)
    /// Hairline rim, bright on top and fading out below, like light catching an edge.
    static let rim = LinearGradient(colors: [Color.white.opacity(0.32), Color.white.opacity(0.04)],
                                    startPoint: .top, endPoint: .bottom)
}

enum Timing {
    /// How long a key must be held before it becomes a long press.
    static let longPress: Duration = .milliseconds(450)
}

// MARK: - Haptics

enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)

    static func tick() { soft.impactOccurred(intensity: 0.7) }
    static func tap() { light.impactOccurred() }
    static func click() { rigid.impactOccurred(intensity: 0.9) }
    /// A firmer bump when a press turns into a long press.
    static func hold() { medium.impactOccurred(intensity: 1) }
}

// MARK: - Icons

/// An icon from the Lucide set (lucide.dev), tinted by the surrounding foreground style.
struct Icon: View {
    let name: String
    var size: CGFloat = 22

    var body: some View {
        Image("lucide-\(name)")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
}

// MARK: - Liquid Glass

extension View {
    /// Liquid Glass on iOS 26+, falling back to a system material on iOS 18–25.
    @ViewBuilder
    func liquidGlass<S: Shape>(in shape: S, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
    }

    /// A finished glass surface: sheen, pressed tint, Liquid Glass, a lit rim and, while
    /// long-pressed, a bright ring.
    func glassSurface<S: Shape>(_ shape: S, pressed: Bool = false, held: Bool = false,
                                interactive: Bool = true) -> some View {
        self
            .background { shape.fill(pressed ? Palette.pressed : Color.clear) }
            .background { shape.fill(Palette.sheen) }
            .liquidGlass(in: shape, interactive: interactive)
            .overlay { shape.stroke(Palette.rim, lineWidth: 1) }
            .overlay { shape.stroke(Palette.heldRing, lineWidth: 1.5).opacity(held ? 1 : 0) }
    }
}

/// Groups glass shapes so they render together (and morph) on iOS 26+.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

// MARK: - Remote key

/// What a key does when it is held down instead of tapped.
struct LongPress {
    /// Called once the hold passes `Timing.longPress`.
    let began: () -> Void
    /// Called when the finger lifts (or the touch is cancelled) after `began`.
    let ended: () -> Void
}

/// A key in the style of the Siri Remote's buttons.
/// - Plain keys fire as soon as they are touched.
/// - `repeats` keys fire on touch and keep firing while held (volume).
/// - `longPress` keys fire on release if tapped, or call `longPress` if held.
struct RemoteKey<Label: View, S: Shape>: View {
    let shape: S
    var repeats: Bool = false
    var longPress: LongPress? = nil
    /// False when a parent draws one shared glass surface (the volume rocker).
    var drawsSurface: Bool = true
    let accessibilityName: String
    let action: () -> Void
    @ViewBuilder let label: Label

    @State private var isPressed = false
    @State private var isHeld = false
    /// Set once the finger slides off, so the rest of that touch is ignored.
    @State private var slidOff = false
    @State private var holdTask: Task<Void, Never>?
    @GestureState private var touching = false

    var body: some View {
        surface(
            label
                .foregroundStyle(Palette.icon)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        )
        .contentShape(shape)
        .scaleEffect(isPressed ? 0.94 : 1)
        .animation(.spring(response: 0.22, dampingFraction: 0.7), value: isPressed)
        .animation(.easeOut(duration: 0.15), value: isHeld)
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($touching) { _, state, _ in state = true }
                .onChanged { value in touchMoved(value.translation) }
                .onEnded { _ in
                    if !slidOff { touchUp(commit: true) }
                    slidOff = false
                }
        )
        .onChange(of: touching) { _, isTouching in
            // A cancelled touch (incoming call, sheet, app switch) never reaches onEnded.
            // Check on the next turn of the run loop, after onEnded would have run.
            guard !isTouching else { return }
            Task { @MainActor in
                if isPressed { touchUp(commit: false) }
                slidOff = false
            }
        }
        .onDisappear { if isPressed { touchUp(commit: false) } }
        .accessibilityElement()
        .accessibilityLabel(accessibilityName)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }

    @ViewBuilder
    private func surface(_ content: some View) -> some View {
        if drawsSurface {
            content.glassSurface(shape, pressed: isPressed, held: isHeld)
        } else {
            content.background { shape.fill(isPressed ? Palette.pressed : Color.clear) }
        }
    }

    private func touchMoved(_ translation: CGSize) {
        guard !slidOff else { return }
        if hypot(translation.width, translation.height) > 60 {
            slidOff = true
            touchUp(commit: false)
        } else {
            touchDown()
        }
    }

    private func touchDown() {
        guard !isPressed else { return }
        isPressed = true
        Haptics.tap()

        if repeats {
            action()
            holdTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                while !Task.isCancelled && isPressed {
                    Haptics.tick()
                    action()
                    try? await Task.sleep(for: .milliseconds(140))
                }
            }
        } else if let longPress {
            holdTask = Task { @MainActor in
                try? await Task.sleep(for: Timing.longPress)
                guard !Task.isCancelled, isPressed else { return }
                isHeld = true
                Haptics.hold()
                longPress.began()
            }
        } else {
            action()
        }
    }

    private func touchUp(commit: Bool) {
        holdTask?.cancel()
        holdTask = nil
        if isHeld {
            longPress?.ended()
        } else if commit, longPress != nil, !repeats {
            action()
        }
        isHeld = false
        isPressed = false
    }
}

/// Circular glass key.
struct CircleKey: View {
    let icon: String
    /// A second icon drawn beside the first, for play/pause.
    var secondIcon: String? = nil
    let label: String
    var size: CGFloat = 70
    var iconSize: CGFloat = 24
    var repeats: Bool = false
    var longPress: LongPress? = nil
    let action: () -> Void

    var body: some View {
        RemoteKey(shape: Circle(), repeats: repeats, longPress: longPress,
                  accessibilityName: label, action: action) {
            HStack(spacing: 0) {
                Icon(name: icon, size: iconSize)
                if let secondIcon {
                    Icon(name: secondIcon, size: iconSize)
                }
            }
        }
        .frame(width: size, height: size)
    }
}

/// The tall volume rocker from the Siri Remote: one glass capsule, + on top, − below.
struct VolumeRocker: View {
    var width: CGFloat = 70
    var height: CGFloat
    let onUp: () -> Void
    let onDown: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            RemoteKey(shape: UnevenRoundedRectangle(topLeadingRadius: width / 2, bottomLeadingRadius: 0,
                                                    bottomTrailingRadius: 0, topTrailingRadius: width / 2),
                      repeats: true, drawsSurface: false, accessibilityName: "Volume up", action: onUp) {
                Icon(name: "plus", size: 24)
            }
            Capsule()
                .fill(Color.white.opacity(0.14))
                .frame(width: width * 0.36, height: 1)
            RemoteKey(shape: UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: width / 2,
                                                    bottomTrailingRadius: width / 2, topTrailingRadius: 0),
                      repeats: true, drawsSurface: false, accessibilityName: "Volume down", action: onDown) {
                Icon(name: "minus", size: 24)
            }
        }
        .frame(width: width, height: height)
        .glassSurface(Capsule())
    }
}

/// Small glass circle used in the top bar.
struct GlassIconButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Icon(name: icon, size: 20)
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .liquidGlass(in: Circle())
        .overlay { Circle().stroke(Palette.rim, lineWidth: 1) }
        .accessibilityLabel(label)
    }
}
