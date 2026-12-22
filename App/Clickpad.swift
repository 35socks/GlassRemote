import SwiftUI

/// Siri Remote–style clickpad.
/// - Tap the centre: OK
/// - Tap the ring top/bottom/left/right: arrow key (hold to repeat)
/// - Swipe anywhere: one arrow press per step travelled, like a trackpad
struct Clickpad: View {
    let onKey: (RokuKey) -> Void

    private enum Region: Equatable {
        case center, up, down, left, right

        var key: RokuKey {
            switch self {
            case .center: return .select
            case .up: return .up
            case .down: return .down
            case .left: return .left
            case .right: return .right
            }
        }
    }

    @State private var anchor: CGPoint?
    @State private var consumed = false
    @State private var pressed: Region?
    @State private var repeatTask: Task<Void, Never>?

    private static let swipeStep: CGFloat = 46

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)

            ZStack {
                Circle()
                    .fill(Palette.padOuter)
                    .frame(width: size, height: size)

                // Pressed direction: a soft wedge of light grey under the finger.
                if let pressed, pressed != .center {
                    Circle()
                        .trim(from: 0.0, to: 0.25)
                        .stroke(Palette.padPressed, style: StrokeStyle(lineWidth: size * 0.30, lineCap: .butt))
                        .rotationEffect(.degrees(rotation(for: pressed)))
                        .frame(width: size * 0.70, height: size * 0.70)
                        .transition(.opacity)
                }

                ForEach(0..<4, id: \.self) { index in
                    Circle()
                        .fill(Palette.marker)
                        .frame(width: 5, height: 5)
                        .offset(markerOffset(index, radius: size * 0.41))
                }

                Circle()
                    .fill(pressed == .center ? Palette.padPressed : Palette.padInner)
                    .frame(width: size * 0.40, height: size * 0.40)
                    .scaleEffect(pressed == .center ? 0.97 : 1)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.easeOut(duration: 0.12), value: pressed)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in handleChange(value, center: center, size: size) }
                    .onEnded { value in handleEnd(value, center: center, size: size) }
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Clickpad")
        .accessibilityHint("Swipe to move, double-tap to select")
        .accessibilityAction { onKey(.select) }
        .accessibilityAction(named: "Up") { onKey(.up) }
        .accessibilityAction(named: "Down") { onKey(.down) }
        .accessibilityAction(named: "Left") { onKey(.left) }
        .accessibilityAction(named: "Right") { onKey(.right) }
    }

    // MARK: Gesture handling

    private func handleChange(_ value: DragGesture.Value, center: CGPoint, size: CGFloat) {
        if anchor == nil {
            anchor = value.startLocation
            consumed = false
            let hit = region(at: value.startLocation, center: center, size: size)
            pressed = hit
            if let hit, hit != .center { scheduleRepeat(hit) }
            return
        }
        guard let start = anchor else { return }
        let dx = value.location.x - start.x
        let dy = value.location.y - start.y
        guard max(abs(dx), abs(dy)) >= Self.swipeStep else { return }

        // Movement turns the touch into a swipe.
        cancelRepeat()
        pressed = nil
        consumed = true
        let direction: Region = abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up)
        Haptics.tick()
        onKey(direction.key)
        anchor = value.location
    }

    private func handleEnd(_ value: DragGesture.Value, center: CGPoint, size: CGFloat) {
        cancelRepeat()
        if !consumed, let hit = region(at: value.startLocation, center: center, size: size) {
            if hit == .center { Haptics.click() } else { Haptics.tap() }
            onKey(hit.key)
        }
        anchor = nil
        consumed = false
        pressed = nil
    }

    private func scheduleRepeat(_ region: Region) {
        cancelRepeat()
        repeatTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(480))
            while !Task.isCancelled && pressed == region {
                consumed = true
                Haptics.tick()
                onKey(region.key)
                try? await Task.sleep(for: .milliseconds(130))
            }
        }
    }

    private func cancelRepeat() {
        repeatTask?.cancel()
        repeatTask = nil
    }

    // MARK: Geometry

    private func region(at point: CGPoint, center: CGPoint, size: CGFloat) -> Region? {
        let dx = point.x - center.x
        let dy = point.y - center.y
        let distance = (dx * dx + dy * dy).squareRoot()
        if distance > size / 2 { return nil }
        if distance < size * 0.20 { return .center }
        if abs(dx) > abs(dy) { return dx > 0 ? .right : .left }
        return dy > 0 ? .down : .up
    }

    /// Rotates the quarter-circle trim so it is centred on the pressed direction.
    /// A trim of 0–0.25 starts at 3 o'clock and runs clockwise to 6 o'clock (centred at 45°).
    private func rotation(for region: Region) -> Double {
        switch region {
        case .right: return -45
        case .down: return 45
        case .left: return 135
        case .up: return 225
        case .center: return 0
        }
    }

    private func markerOffset(_ index: Int, radius: CGFloat) -> CGSize {
        switch index {
        case 0: return CGSize(width: 0, height: -radius)
        case 1: return CGSize(width: radius, height: 0)
        case 2: return CGSize(width: 0, height: radius)
        default: return CGSize(width: -radius, height: 0)
        }
    }
}
