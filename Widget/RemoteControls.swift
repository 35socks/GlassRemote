import AppIntents
import SwiftUI
import WidgetKit

/// Control Center, Lock Screen and Action button controls (iOS 18+).
/// Add them from Control Center › Add a Control › Glass Remote.
@main
struct RemoteControlsBundle: WidgetBundle {
    var body: some Widget {
        OpenRemoteControl()
        PlayPauseControl()
        HomeControl()
        MuteControl()
        PowerControl()
    }
}

struct OpenRemoteControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.example.glassremote.open") {
            ControlWidgetButton(action: OpenRemoteIntent()) {
                Label("Remote", systemImage: "appletvremote.gen4.fill")
            }
        }
        .displayName("Roku Remote")
        .description("Open the full remote.")
    }
}

struct PlayPauseControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.example.glassremote.playpause") {
            ControlWidgetButton(action: PressRemoteButtonIntent(.playPause)) {
                Label("Play/Pause", systemImage: "playpause.fill")
            }
        }
        .displayName("Roku Play/Pause")
        .description("Play or pause what's on your Roku.")
    }
}

struct HomeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.example.glassremote.home") {
            ControlWidgetButton(action: PressRemoteButtonIntent(.home)) {
                Label("Home", systemImage: "house.fill")
            }
        }
        .displayName("Roku Home")
        .description("Go to the Roku home screen.")
    }
}

struct MuteControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.example.glassremote.mute") {
            ControlWidgetButton(action: PressRemoteButtonIntent(.mute)) {
                Label("Mute", systemImage: "speaker.slash.fill")
            }
        }
        .displayName("Roku Mute")
        .description("Mute or unmute your Roku TV.")
    }
}

struct PowerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.example.glassremote.power") {
            ControlWidgetButton(action: PressRemoteButtonIntent(.power)) {
                Label("Power", systemImage: "power")
            }
        }
        .displayName("Roku Power")
        .description("Turn your Roku TV on or off.")
    }
}
