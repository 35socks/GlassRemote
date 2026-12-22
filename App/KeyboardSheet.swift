import SwiftUI

/// Types straight into the Roku's on-screen keyboard. Each change is diffed against the
/// previous text: new characters are sent as `Lit_` presses, deletions as `Backspace`.
struct KeyboardSheet: View {
    @Environment(RemoteModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Keyboard")
                    .font(.headline)
                Spacer()
                Button("Done") { dismiss() }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
            }

            TextField("Type on your TV", text: $text)
                .focused($focused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .padding(.horizontal, 16)
                .frame(height: 48)
                .background(Color(white: 0.14), in: Capsule())
                .onSubmit {
                    model.press(.enter)
                    dismiss()
                }
                .onChange(of: text) { oldValue, newValue in
                    send(from: oldValue, to: newValue)
                }

            Text("Open a search or sign-in box on your Roku first.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .onAppear { focused = true }
    }

    private func send(from old: String, to new: String) {
        if new.hasPrefix(old) {
            model.type(String(new.dropFirst(old.count)))
        } else if old.hasPrefix(new) {
            for _ in 0..<(old.count - new.count) { model.press(.backspace) }
        } else {
            // Text was replaced (paste over a selection, autocorrect): clear and retype.
            for _ in 0..<old.count { model.press(.backspace) }
            model.type(new)
        }
    }
}
