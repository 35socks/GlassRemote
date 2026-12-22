import SwiftUI
import UIKit

// MARK: - Palette (black and white only)

enum Palette {
    static let background = Color.black
    static let key = Color(white: 0.13)
    static let keyPressed = Color(white: 0.24)
    static let padOuter = Color(white: 0.11)
    static let padInner = Color(white: 0.16)
    static let padPressed = Color(white: 0.24)
    static let marker = Color(white: 0.42)
    static let icon = Color.white
    static let secondaryText = Color(white: 0.62)
}

// MARK: - Haptics

enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)

    static func tick() { soft.impactOccurred(intensity: 0.7) }
    static func tap() { light.impactOccurred() }
    static func click() { rigid.impactOccurred(intensity: 0.9) }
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

/// A press-and-release key in the style of the Siri Remote's buttons.
/// Optionally repeats while held (used for volume).
struct RemoteKey<Label: View, S: Shape>: View {
    let shape: S
    var repeats: Bool = false
    let accessibilityName: String
    let action: () -> Void
    @ViewBuilder let label: Label

    @State private var isPressed = false
    @State private var repeatTask: Task<Void, Never>?

    var body: some View {
        label
            .foregroundStyle(Palette.icon)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(isPressed ? Palette.keyPressed : Palette.key, in: shape)
            .contentShape(shape)
            .scaleEffect(isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: isPressed)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isPressed else { return }
                        isPressed = true
                        Haptics.tap()
                        action()
                        if repeats { startRepeating() }
                    }
                    .onEnded { _ in
                        isPressed = false
                        repeatTask?.cancel()
                        repeatTask = nil
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(accessibilityName)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }

    private func startRepeating() {
        repeatTask?.cancel()
        repeatTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            while !Task.isCancelled && isPressed {
                Haptics.tick()
                action()
                try? await Task.sleep(for: .milliseconds(140))
            }
        }
    }
}

/// Circular icon key.
struct CircleKey: View {
    let systemImage: String
    let label: String
    var size: CGFloat = 70
    var iconSize: CGFloat = 22
    var repeats: Bool = false
    let action: () -> Void

    var body: some View {
        RemoteKey(shape: Circle(), repeats: repeats, accessibilityName: label, action: action) {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: .medium))
        }
        .frame(width: size, height: size)
    }
}

/// The tall volume rocker from the Siri Remote: one capsule, + on top, − below.
struct VolumeRocker: View {
    var width: CGFloat = 70
    var height: CGFloat
    let onUp: () -> Void
    let onDown: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            RemoteKey(shape: UnevenRoundedRectangle(topLeadingRadius: width / 2, bottomLeadingRadius: 0,
                                                    bottomTrailingRadius: 0, topTrailingRadius: width / 2),
                      repeats: true, accessibilityName: "Volume up", action: onUp) {
                Image(systemName: "plus").font(.system(size: 22, weight: .medium))
            }
            Rectangle()
                .fill(Palette.background.opacity(0.6))
                .frame(height: 1)
            RemoteKey(shape: UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: width / 2,
                                                    bottomTrailingRadius: width / 2, topTrailingRadius: 0),
                      repeats: true, accessibilityName: "Volume down", action: onDown) {
                Image(systemName: "minus").font(.system(size: 22, weight: .medium))
            }
        }
        .frame(width: width, height: height)
    }
}

/// Small glass circle used in the top bar.
struct GlassIconButton: View {
    let systemImage: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .liquidGlass(in: Circle())
        .accessibilityLabel(label)
    }
}
