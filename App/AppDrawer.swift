import SwiftUI

/// The drawer along the bottom: keyboard, favourite apps, and a pull-up list of every app.
struct AppDrawer: View {
    @Environment(RemoteModel.self) private var model

    var body: some View {
        VStack(spacing: 8) {
            Capsule()
                .fill(Color.white.opacity(0.3))
                .frame(width: 36, height: 5)
            header
            favourites
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .background { surface }
        .gesture(pullUp)
    }

    private var header: some View {
        HStack {
            Button { openApps() } label: {
                Label("Apps", systemImage: "chevron.up")
                    .font(.subheadline.weight(.semibold))
                    .frame(height: 30)
            }
            Spacer()
            Button { openKeyboard() } label: {
                Image(systemName: "keyboard")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 30)
            }
            .accessibilityLabel("Keyboard")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }

    @ViewBuilder
    private var favourites: some View {
        if model.favourites.isEmpty {
            Text("Pull up and star apps to keep them here.")
                .font(.footnote)
                .foregroundStyle(Palette.secondaryText)
                .frame(height: 48)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(model.favourites) { app in
                        favourite(app)
                    }
                }
            }
            .frame(height: 48)
        }
    }

    private func favourite(_ app: RokuApp) -> some View {
        Button {
            Haptics.tap()
            model.launch(app)
        } label: {
            AppIcon(app: app)
                .frame(width: 64, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(app.name)
        .contextMenu {
            Button("Remove Favourite", role: .destructive) { model.toggleFavourite(app) }
        }
    }

    private var surface: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 28, bottomLeadingRadius: 0,
                                           bottomTrailingRadius: 0, topTrailingRadius: 28)
        return shape
            .fill(Color(white: 0.09))
            .ignoresSafeArea(edges: .bottom)
    }

    private var pullUp: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { (value: DragGesture.Value) in
                if value.translation.height < -30 { openApps() }
            }
    }

    private func openApps() {
        if model.device == nil { model.showPicker = true } else { model.showApps = true }
    }

    private func openKeyboard() {
        if model.device == nil { model.showPicker = true } else { model.showKeyboard = true }
    }
}
