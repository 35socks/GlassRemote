import AppIntents
import Foundation

enum RemoteIntentError: Error, CustomLocalizedStringResourceConvertible {
    case noDevice

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noDevice: return "No Roku found on this Wi-Fi network."
        }
    }
}

/// The remote buttons that can be pressed from Control Center, Shortcuts, Siri and the Action button.
enum RemoteButton: String, AppEnum {
    case playPause
    case home
    case back
    case select
    case mute
    case volumeUp
    case volumeDown
    case power
    case replay

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Remote Button"

    static let caseDisplayRepresentations: [RemoteButton: DisplayRepresentation] = [
        .playPause: DisplayRepresentation(title: "Play/Pause", image: .init(systemName: "playpause.fill")),
        .home: DisplayRepresentation(title: "Home", image: .init(systemName: "house.fill")),
        .back: DisplayRepresentation(title: "Back", image: .init(systemName: "chevron.left")),
        .select: DisplayRepresentation(title: "OK", image: .init(systemName: "circle.fill")),
        .mute: DisplayRepresentation(title: "Mute", image: .init(systemName: "speaker.slash.fill")),
        .volumeUp: DisplayRepresentation(title: "Volume Up", image: .init(systemName: "speaker.plus.fill")),
        .volumeDown: DisplayRepresentation(title: "Volume Down", image: .init(systemName: "speaker.minus.fill")),
        .power: DisplayRepresentation(title: "Power", image: .init(systemName: "power")),
        .replay: DisplayRepresentation(title: "Instant Replay", image: .init(systemName: "gobackward"))
    ]

    var rokuKey: RokuKey {
        switch self {
        case .playPause: return .play
        case .home: return .home
        case .back: return .back
        case .select: return .select
        case .mute: return .volumeMute
        case .volumeUp: return .volumeUp
        case .volumeDown: return .volumeDown
        case .power: return .power
        case .replay: return .instantReplay
        }
    }
}

/// Presses one button on the saved Roku without opening the app.
struct PressRemoteButtonIntent: AppIntent {
    static let title: LocalizedStringResource = "Press Roku Button"
    static let description = IntentDescription("Presses a button on your Roku without opening the app.")

    @Parameter(title: "Button", default: .playPause)
    var button: RemoteButton

    init() {}

    init(_ button: RemoteButton) {
        self.button = button
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Press \(\.$button) on Roku")
    }

    func perform() async throws -> some IntentResult {
        try await RokuClient.pressResolvingDevice(button.rokuKey)
        return .result()
    }
}

/// Opens the full remote.
struct OpenRemoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Remote"
    static let description = IntentDescription("Opens the Glass Remote app.")
    static let openAppWhenRun: Bool = true

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        .result()
    }
}
