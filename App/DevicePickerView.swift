import SwiftUI

struct DevicePickerView: View {
    @Environment(RemoteModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var manualAddress = ""
    @State private var isAdding = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if model.discovered.isEmpty {
                        HStack(spacing: 12) {
                            if model.isScanning { ProgressView() }
                            Text(model.isScanning ? "Looking for Roku devices…" : "No Roku devices found.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    ForEach(model.discovered) { device in
                        Button {
                            model.select(device)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name)
                                        .foregroundStyle(.primary)
                                    Text("\(device.model) · \(device.host)")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if device.id == model.device?.id {
                                    Image(systemName: "checkmark")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                        .swipeActions {
                            Button("Forget", role: .destructive) { model.forget(device) }
                        }
                    }
                } header: {
                    Text("On This Network")
                }

                Section {
                    HStack {
                        TextField("IP address, e.g. 192.168.1.40", text: $manualAddress)
                            .keyboardType(.decimalPad)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        if isAdding {
                            ProgressView()
                        } else {
                            Button("Add") { add() }
                                .disabled(manualAddress.isEmpty)
                        }
                    }
                } header: {
                    Text("Add Manually")
                } footer: {
                    Text("If buttons don't respond, on your Roku open Settings › System › Advanced system settings › Control by mobile apps, and set Network access to Default or Enabled.")
                }
            }
            .navigationTitle("Devices")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        model.scan()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(model.isScanning)
                    .accessibilityLabel("Scan again")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
            }
            .tint(.white)
        }
        .onAppear {
            if model.discovered.isEmpty || model.status != .online { model.scan() }
        }
    }

    private func add() {
        isAdding = true
        Task {
            let ok = await model.addManually(manualAddress)
            isAdding = false
            if ok {
                manualAddress = ""
                dismiss()
            }
        }
    }
}
