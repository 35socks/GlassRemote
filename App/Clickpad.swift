import SwiftUI

/// Siri Remote–style clickpad.
/// - Tap the centre: OK. Hold the centre: long-press OK (held down on the Roku until you let go)
/// - Tap the ring top/bottom/left/right: arrow key (hold to repeat)
/// - Swipe anywhere: one arrow press per step travelled, like a trackpad
struct Clickpad: View {
    let onKey: (RokuKey) -> Void
    var onHoldBegan: (RokuKey) -> Void = { _ in }
    var onHoldEnded: (RokuKey) -> Void = { _ in }

    fileprivate enum Region: Equatable, CaseIterable {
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

        static let directions: [Region] = [.up, .right, .down, .left]
    }

    @State private var anchor: CGPoint?
    @State private var consumed = false
    @State private var pressed: Region?
    @State private var holdingCenter = false
    @State private var holdTask: Task<Void, Never>?
    @GestureState private var touching = false

    private static let swipeStep: CGFloat = 46

    var body: some View {
        GeometryReader { geo in
            pad(in: geo.size)
        }
        .aspectRatio(1, contentMode: .fit)
        .onChange(of: touching) { _, isTouching in
            // A cancelled touch never reaches onEnded: tidy up (and release a held OK).
            guard !isTouching else { return }
            Task { @MainActor in if anchor != nil { reset() } }
        }
        .onDisappear { reset() }
        .accessibilityElement()
        .accessibilityLabel("Clickpad")
        .accessibilityHint("Swipe to move, double-tap to select")
        .accessibilityAction { onKey(.select) }
        .accessibilityAction(named: "Up") { onKey(.up) }
        .accessibilityAction(named: "Down") { onKey(.down) }
        .accessibilityAction(named: "Left") { onKey(.left) }
        .accessibilityAction(named: "Right") { onKey(.right) }
    }

    private func pad(in area: CGSize) -> some View {
        let size: CGFloat = min(area.width, area.height)
        let center = CGPoint(x: area.width / 2, y: area.height / 2)
        return ClickpadFace(size: size, pressed: pressed, holdingCenter: holdingCenter)
            .frame(width: area.width, height: area.height)
            .contentShape(Circle())
            .gesture(dragGesture(center: center, size: size))
    }

    private func dragGesture(center: CGPoint, size: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($touching) { _, state, _ in state = true }
            .onChanged { value in handleChange(value, center: center, size: size) }
            .onEnded { value in handleEnd(value, center: center, size: size) }
    }

    // MARK: Gesture handling

    private func handleChange(_ value: DragGesture.Value, center: CGPoint, size: CGFloat) {
        if anchor == nil {
            anchor = value.startLocation
            consumed = false
            let hit = region(at: value.startLocation, center: center, size: size)
            pressed = hit
            if hit == .center { scheduleCenterHold() } else if let hit { scheduleRepeat(hit) }
            return
        }
        // While OK is held down, sliding the finger doesn't swipe.
        guard !holdingCenter, let start = anchor else { return }
        let dx = value.location.x - start.x
        let dy = value.location.y - start.y
        guard max(abs(dx), abs(dy)) >= Self.swipeStep else { return }

        // Movement turns the touch into a swipe.
        cancelHoldTask()
        pressed = nil
        consumed = true
        let direction: Region = abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up)
        Haptics.tick()
        onKey(direction.key)
        anchor = value.location
    }

    private func handleEnd(_ value: DragGesture.Value, center: CGPoint, size: CGFloat) {
        cancelHoldTask()
        if !consumed, let hit = region(at: value.startLocation, center: center, size: size) {
            if hit == .center { Haptics.click() } else { Haptics.tap() }
            onKey(hit.key)
        }
        reset()
    }

    /// Ends the touch: stops repeats and releases a held OK.
    private func reset() {
        cancelHoldTask()
        if holdingCenter { onHoldEnded(.select) }
        holdingCenter = false
        anchor = nil
        consumed = false
        pressed = nil
    }

    private func scheduleCenterHold() {
        cancelHoldTask()
        holdTask = Task { @MainActor in
            try? await Task.sleep(for: Timing.longPress)
            guard !Task.isCancelled, pressed == .center else { return }
            consumed = true
            holdingCenter = true
            Haptics.hold()
            onHoldBegan(.select)
        }
    }

    private func scheduleRepeat(_ region: Region) {
        cancelHoldTask()
        holdTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(480))
            while !Task.isCancelled && pressed == region {
                consumed = true
                Haptics.tick()
                onKey(region.key)
                try? await Task.sleep(for: .milliseconds(130))
            }
        }
    }

    private func cancelHoldTask() {
        holdTask?.cancel()
        holdTask = nil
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

}

/// The clickpad's drawing, split into small pieces so the compiler can type-check it quickly.
private struct ClickpadFace: View {
    let size: CGFloat
    let pressed: Clickpad.Region?
    let holdingCenter: Bool

    var body: some View {
        ZStack {
            disc
            wedge
            groove
            markers
            centerButton
        }
        .animation(.easeOut(duration: 0.12), value: pressed)
        .animation(.easeOut(duration: 0.15), value: holdingCenter)
    }

    /// The glass disc.
    private var disc: some View {
        Color.clear
            .frame(width: size, height: size)
            .glassSurface(Circle(), interactive: false)
    }

    /// Pressed direction: a soft wedge of light under the finger.
    @ViewBuilder
    private var wedge: some View {
        if let pressed, pressed != .center {
            let style = StrokeStyle(lineWidth: size * 0.30, lineCap: .butt)
            Circle()
                .trim(from: 0.0, to: 0.25)
                .stroke(Palette.pressed, style: style)
                .rotationEffect(.degrees(Self.rotation(for: pressed)))
                .frame(width: size * 0.70, height: size * 0.70)
                .transition(.opacity)
        }
    }

    /// A faint groove between the ring and the centre button.
    private var groove: some View {
        let diameter: CGFloat = size * 0.48
        return Circle()
            .stroke(Color.white.opacity(0.07), lineWidth: 1)
            .frame(width: diameter, height: diameter)
    }

    private var markers: some View {
        ForEach(Clickpad.Region.directions, id: \.self) { region in
            marker(region)
        }
    }

    private func marker(_ region: Clickpad.Region) -> some View {
        let color: Color = pressed == region ? .white : Palette.marker
        return Image(systemName: Self.chevron(for: region))
            .font(.system(size: size * 0.05, weight: .semibold))
            .foregroundStyle(color)
            .offset(Self.markerOffset(region, radius: size * 0.37))
    }

    /// Centre (OK) button.
    private var centerButton: some View {
        let isPressed: Bool = pressed == .center
        let pressTint: Color = isPressed ? Palette.pressed : .clear
        let ringOpacity: Double = holdingCenter ? 1 : 0
        let diameter: CGFloat = size * 0.40
        return Circle()
            .fill(Palette.sheen)
            .overlay { Circle().fill(pressTint) }
            .overlay { Circle().stroke(Palette.rim, lineWidth: 1) }
            .overlay { Circle().stroke(Palette.heldRing, lineWidth: 1.5).opacity(ringOpacity) }
            .shadow(color: .black.opacity(0.45), radius: 12, y: 5)
            .frame(width: diameter, height: diameter)
            .scaleEffect(isPressed ? 0.96 : 1)
    }

    /// Rotates the quarter-circle trim so it is centred on the pressed direction.
    /// A trim of 0–0.25 starts at 3 o'clock and runs clockwise to 6 o'clock (centred at 45°).
    private static func rotation(for region: Clickpad.Region) -> Double {
        switch region {
        case .right: return -45
        case .down: return 45
        case .left: return 135
        case .up: return 225
        case .center: return 0
        }
    }

    private static func chevron(for region: Clickpad.Region) -> String {
        switch region {
        case .up: return "chevron.up"
        case .down: return "chevron.down"
        case .left: return "chevron.left"
        case .right: return "chevron.right"
        case .center: return "circle"
        }
    }

    private static func markerOffset(_ region: Clickpad.Region, radius: CGFloat) -> CGSize {
        switch region {
        case .up: return CGSize(width: 0, height: -radius)
        case .right: return CGSize(width: radius, height: 0)
        case .down: return CGSize(width: 0, height: radius)
        case .left: return CGSize(width: -radius, height: 0)
        case .center: return .zero
        }
    }
}
