import SwiftUI

/// The channels installed on the Roku. Tap one to launch it.
struct AppsSheet: View {
    @Environment(RemoteModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var apps: [RokuApp] = []
    @State private var message: String? = "Loading apps…"

    private let columns: [GridItem] = [GridItem(.adaptive(minimum: 100), spacing: 14)]

    var body: some View {
        ScrollView {
            if let message {
                Text(message)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 40)
            }
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(apps) { app in
                    tile(app)
                }
            }
            .padding(20)
        }
        .task { await load() }
        .safeAreaInset(edge: .top) { header }
    }

    private var header: some View {
        Text("Tap a star to add a favourite")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.top, 18)
    }

    private func tile(_ app: RokuApp) -> some View {
        launcher(app)
            .overlay(alignment: .topTrailing) { star(app) }
    }

    private func star(_ app: RokuApp) -> some View {
        let isFavourite: Bool = model.isFavourite(app)
        return Button {
            Haptics.tap()
            model.toggleFavourite(app)
        } label: {
            Image(systemName: isFavourite ? "star.fill" : "star")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .padding(7)
                .background(.black.opacity(0.65), in: Circle())
                .padding(4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFavourite ? "Remove \(app.name) from favourites" : "Add \(app.name) to favourites")
    }

    private func launcher(_ app: RokuApp) -> some View {
        Button {
            Haptics.tap()
            model.launch(app)
            dismiss()
        } label: {
            VStack(spacing: 6) {
                AppIcon(app: app)
                    .aspectRatio(4.0 / 3.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(app.name)
                    .font(.caption)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        do {
            apps = try await model.apps()
            message = apps.isEmpty ? "No apps found." : nil
        } catch {
            message = (error as? RokuError)?.errorDescription ?? "Couldn't reach your Roku."
        }
    }
}

/// A channel's artwork, loaded from the selected Roku.
struct AppIcon: View {
    @Environment(RemoteModel.self) private var model
    let app: RokuApp

    var body: some View {
        let url: URL? = model.device.flatMap { RokuClient.iconURL(for: app, on: $0) }
        AsyncImage(url: url) { image in
            image.resizable()
        } placeholder: {
            Color(white: 0.14)
        }
    }
}
