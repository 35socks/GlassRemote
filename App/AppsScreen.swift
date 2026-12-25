import PhotosUI
import SwiftUI

/// Every app on the Roku, on a translucent panel over a wallpaper you choose.
/// Slide left or right on the remote to open it, and slide again to go back.
struct AppsScreen: View {
    @Environment(RemoteModel.self) private var model
    @State private var apps: [RokuApp] = []
    @State private var message: String? = "Loading apps…"
    @State private var wallpaper: UIImage? = Wallpaper.load()
    @State private var photo: PhotosPickerItem?
    /// The app whose preview card is showing.
    @State private var preview: RokuApp?

    private let columns: [GridItem] = [GridItem(.adaptive(minimum: 96), spacing: 14)]

    var body: some View {
        VStack(spacing: 12) {
            bar
            panel
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .background { backdrop }
        .overlay { previewCard }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: preview)
        .task { await load() }
        .onChange(of: photo) { (_: PhotosPickerItem?, item: PhotosPickerItem?) in
            if let item { choose(item) }
        }
    }

    // MARK: Pieces

    private var bar: some View {
        HStack(spacing: 12) {
            GlassIconButton(icon: "x", label: "Back to remote") { close() }
            Spacer()
            Text("Apps")
                .font(.headline)
            Spacer()
            wallpaperMenu
        }
    }

    private var wallpaperMenu: some View {
        HStack(spacing: 8) {
            if wallpaper != nil {
                GlassIconButton(icon: "trash-2", label: "Remove wallpaper") {
                    Wallpaper.remove()
                    wallpaper = nil
                }
            }
            PhotosPicker(selection: $photo, matching: .images) {
                Icon(name: "image", size: 20)
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .liquidGlass(in: Circle())
            }
            .accessibilityLabel("Choose wallpaper")
        }
    }

    private var panel: some View {
        let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)
        return ScrollView {
            content
                .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial, in: shape)
        .clipShape(shape)
        .overlay { shape.stroke(Palette.rim, lineWidth: 1) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let message {
                Text(message)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
            }
            if !model.favourites.isEmpty {
                section("Favourites", model.favourites)
            }
            if !apps.isEmpty {
                section("All Apps", apps)
            }
        }
    }

    private func section(_ title: String, _ list: [RokuApp]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(list) { app in
                    tile(app)
                }
            }
        }
    }

    private var backdrop: some View {
        Color.black
            .overlay {
                if let wallpaper {
                    Image(uiImage: wallpaper)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(colors: [Color(white: 0.28), Color.black],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .clipped()
            .ignoresSafeArea()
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
            Icon(name: isFavourite ? "star-filled" : "star", size: 14)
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
            preview = app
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

    @ViewBuilder
    private var previewCard: some View {
        if let app = preview {
            AppPreview(app: app,
                       onOpen: { open(app) },
                       onDismiss: { preview = nil })
                .transition(.scale(scale: 0.92).combined(with: .opacity))
        }
    }

    // MARK: Actions

    private func open(_ app: RokuApp) {
        model.launch(app)
        close()
    }

    private func close() {
        model.showApps = false
    }

    private func load() async {
        do {
            apps = try await model.apps()
            message = apps.isEmpty ? "No apps found." : nil
        } catch {
            message = (error as? RokuError)?.errorDescription ?? "Couldn't reach your Roku."
        }
    }

    private func choose(_ item: PhotosPickerItem) {
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            wallpaper = Wallpaper.save(image)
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

/// The photo behind the apps screen, kept as a JPEG in the app's documents.
private enum Wallpaper {
    private static var url: URL {
        URL.documentsDirectory.appending(path: "wallpaper.jpg")
    }

    static func load() -> UIImage? {
        UIImage(contentsOfFile: url.path)
    }

    /// Shrinks large photos before saving and returns what was saved.
    static func save(_ image: UIImage) -> UIImage {
        let longest: CGFloat = max(image.size.width, image.size.height)
        let scale: CGFloat = min(1, 2000 / max(longest, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let small: UIImage = image.preparingThumbnail(of: size) ?? image
        try? small.jpegData(compressionQuality: 0.85)?.write(to: url, options: .atomic)
        return small
    }

    static func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
