import AppIntents
import SwiftUI

@main
struct GlassRemoteApp: App {
    @State private var model = RemoteModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RemoteView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(.white)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.start() } else if phase == .background { model.stop() }
                    if phase != .active { model.releaseHeldKeys() }
                }
        }
    }
}

/// Siri, Spotlight, Shortcuts and the Action button.
struct GlassRemoteShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PressRemoteButtonIntent(),
            phrases: [
                "Press \(\.$button) on \(.applicationName)",
                "\(.applicationName) \(\.$button)"
            ],
            shortTitle: "Press Button",
            systemImageName: "appletvremote.gen4"
        )
        AppShortcut(
            intent: OpenRemoteIntent(),
            phrases: ["Open \(.applicationName)"],
            shortTitle: "Open Remote",
            systemImageName: "appletvremote.gen4.fill"
        )
    }
}
