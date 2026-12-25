import SwiftUI

/// A full touchpad.
/// - Tap anywhere: OK. Press and hold: long-press OK (held down on the Roku until you let go)
/// - Swipe: exactly one arrow press per swipe. Rest your finger after it to hold that arrow
struct Clickpad: View {
    let onKey: (RokuKey) -> Void
    var onHoldBegan: (RokuKey) -> Void = { _ in }
    var onHoldEnded: (RokuKey) -> Void = { _ in }
    var onTouch: () -> Void = {}

    /// What this touch means so far: OK until it moves, then the swiped arrow.
    @State private var target: RokuKey?
    @State private var held: RokuKey?
    @State private var swiped: Bool = false
    @State private var touchPoint: CGPoint = .zero
    @State private var restPoint: CGPoint = .zero
    @State private var holdTask: Task<Void, Never>?
    @GestureState private var touching: Bool = false

    private static let swipeDistance: CGFloat = 28

    var body: some View {
        surface
            .contentShape(shape)
            .gesture(drag)
            .onChange(of: touching) { (_: Bool, isTouching: Bool) in
                if !isTouching { touchCancelled() }
            }
            .onDisappear { reset() }
            .modifier(ClickpadAccessibility(onKey: onKey))
    }

    // MARK: Drawing

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 36, style: .continuous)
    }

    private var surface: some View {
        Color.clear
            .glassSurface(shape, pressed: target == .select, held: held != nil, interactive: false)
            .overlay { glow }
            .clipShape(shape)
            .animation(.easeOut(duration: 0.12), value: target)
            .animation(.easeOut(duration: 0.15), value: held)
    }

    /// A soft light that follows the finger.
    private var glow: some View {
        let strength: Double = target == nil ? 0 : 0.18
        return Circle()
            .fill(Color.white.opacity(strength))
            .frame(width: 90, height: 90)
            .blur(radius: 28)
            .position(touchPoint)
            .allowsHitTesting(false)
    }

    // MARK: Gesture handling

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($touching) { (_: DragGesture.Value, state: inout Bool, _: inout Transaction) in
                state = true
            }
            .onChanged { (value: DragGesture.Value) in handleChange(value) }
            .onEnded { (_: DragGesture.Value) in handleEnd() }
    }

    private func handleChange(_ value: DragGesture.Value) {
        touchPoint = value.location
        if target == nil {
            onTouch()
            target = .select
            swiped = false
            scheduleHold(.select)
            return
        }
        // While a key is held down, sliding the finger does nothing.
        if held != nil { return }

        if swiped {
            // The hold only starts once the finger comes to rest.
            let drift: CGFloat = hypot(value.location.x - restPoint.x, value.location.y - restPoint.y)
            if drift > 8, let key: RokuKey = target {
                restPoint = value.location
                scheduleHold(key)
            }
            return
        }

        let dx: CGFloat = value.translation.width
        let dy: CGFloat = value.translation.height
        if max(abs(dx), abs(dy)) < Self.swipeDistance { return }

        let key: RokuKey = Self.arrow(dx: dx, dy: dy)
        swiped = true
        target = key
        restPoint = value.location
        Haptics.tick()
        onKey(key)
        scheduleHold(key)
    }

    private static func arrow(dx: CGFloat, dy: CGFloat) -> RokuKey {
        if abs(dx) > abs(dy) {
            return dx > 0 ? RokuKey.right : RokuKey.left
        }
        return dy > 0 ? RokuKey.down : RokuKey.up
    }

    private func handleEnd() {
        if held == nil && !swiped {
            Haptics.click()
            onKey(.select)
        }
        reset()
    }

    /// A cancelled touch never reaches onEnded. Wait one turn so onEnded can run first.
    private func touchCancelled() {
        Task { @MainActor () -> Void in
            if target != nil { reset() }
        }
    }

    /// Ends the touch and releases a held key.
    private func reset() {
        cancelHoldTask()
        if let key: RokuKey = held { onHoldEnded(key) }
        held = nil
        target = nil
        swiped = false
    }

    private func scheduleHold(_ key: RokuKey) {
        cancelHoldTask()
        holdTask = Task { @MainActor () -> Void in
            try? await Task.sleep(for: Timing.longPress)
            if Task.isCancelled || target != key { return }
            held = key
            Haptics.hold()
            onHoldBegan(key)
        }
    }

    private func cancelHoldTask() {
        holdTask?.cancel()
        holdTask = nil
    }
}

private struct ClickpadAccessibility: ViewModifier {
    let onKey: (RokuKey) -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityElement()
            .accessibilityLabel(Text("Clickpad"))
            .accessibilityHint(Text("Swipe to move, double-tap to select"))
            .accessibilityAction { onKey(.select) }
            .accessibilityAction(named: Text("Up")) { onKey(.up) }
            .accessibilityAction(named: Text("Down")) { onKey(.down) }
            .accessibilityAction(named: Text("Left")) { onKey(.left) }
            .accessibilityAction(named: Text("Right")) { onKey(.right) }
    }
}
