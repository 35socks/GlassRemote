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
    }

    private func tile(_ app: RokuApp) -> some View {
        Button {
            Haptics.tap()
            model.launch(app)
            dismiss()
        } label: {
            VStack(spacing: 6) {
                icon(app)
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

    private func icon(_ app: RokuApp) -> some View {
        let url: URL? = model.device.flatMap { RokuClient.iconURL(for: app, on: $0) }
        return AsyncImage(url: url) { image in
            image.resizable()
        } placeholder: {
            Color(white: 0.14)
        }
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
