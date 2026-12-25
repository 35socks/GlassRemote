import SwiftUI

/// A glass card about one app, with buttons to open it or make it a favourite.
struct AppPreview: View {
    @Environment(RemoteModel.self) private var model
    let app: RokuApp
    let onOpen: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }
                .accessibilityHidden(true)
            card
                .padding(.horizontal, 32)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { onDismiss() }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        return VStack(spacing: 16) {
            closeRow
            AppIcon(app: app)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .frame(maxWidth: 210)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            Text(app.name)
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
            Text(AppDescriptions.text(for: app))
                .font(.callout)
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            buttons
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(maxWidth: 360)
        .liquidGlass(in: shape, interactive: false)
        .overlay { shape.stroke(Palette.rim, lineWidth: 1) }
    }

    private var closeRow: some View {
        HStack {
            Spacer()
            Button { onDismiss() } label: {
                Icon(name: "x", size: 18)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close preview")
        }
    }

    private var buttons: some View {
        let isFavourite: Bool = model.isFavourite(app)
        return HStack(spacing: 12) {
            pill("Open", icon: "play", prominent: true) { onOpen() }
            pill("Favourite", icon: isFavourite ? "star-filled" : "star", prominent: false) {
                model.toggleFavourite(app)
            }
            .accessibilityAddTraits(isFavourite ? .isSelected : [])
        }
    }

    private func pill(_ title: String, icon: String, prominent: Bool,
                      action: @escaping () -> Void) -> some View {
        let fill: Color = prominent ? Color.white : Color.white.opacity(0.14)
        let ink: Color = prominent ? Color.black : Color.white
        return Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                Icon(name: icon, size: 18)
                Text(title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(fill, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Roku doesn't send descriptions, so common channels are described here.
private enum AppDescriptions {
    private static let known: [String: String] = [
        "netflix": "Films, series and documentaries with a Netflix subscription.",
        "youtube": "Videos, music and live streams from creators around the world.",
        "youtube tv": "Live TV channels and sports by subscription.",
        "prime video": "Films and series included with Prime, plus rentals and purchases.",
        "disney plus": "Disney, Pixar, Marvel, Star Wars and National Geographic.",
        "disney+": "Disney, Pixar, Marvel, Star Wars and National Geographic.",
        "hulu": "TV episodes, films and Hulu original series.",
        "max": "HBO series, films and originals.",
        "hbo max": "HBO series, films and originals.",
        "apple tv": "Apple originals, plus films to rent or buy.",
        "peacock tv": "NBCUniversal shows, films and live sports.",
        "paramount plus": "CBS, Paramount films and live sports.",
        "paramount+": "CBS, Paramount films and live sports.",
        "spotify music": "Music and podcasts on your TV.",
        "plex - free movies & tv": "Your own media library, plus free films and TV.",
        "tubi - free movies & tv": "Free films and series, supported by ads.",
        "pluto tv": "Free live channels and on-demand shows, supported by ads.",
        "the roku channel": "Roku's own mix of free films, series and live TV.",
        "crunchyroll": "Anime series and films.",
        "twitch": "Live streams of games, music and chat."
    ]

    static func text(for app: RokuApp) -> String {
        if let found = known[app.name.lowercased()] { return found }
        if app.id.hasPrefix("tvinput.") { return "An input on your TV. Open it to switch to that source." }
        return "An app installed on your Roku."
    }
}
