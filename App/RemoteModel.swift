import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class RemoteModel {
    enum Status: Equatable {
        case online, offline, searching
    }

    private(set) var device: RokuDevice?
    private(set) var status: Status = .searching
    private(set) var discovered: [RokuDevice] = []
    private(set) var isScanning = false
    var showPicker = false
    var showKeyboard = false
    var alertMessage: String?

    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var commands: AsyncStream<Command>.Continuation?
    @ObservationIgnored private var started = false
    /// Keys currently held down on the Roku (long press). Released if the app leaves the foreground.
    @ObservationIgnored private var heldKeys: Set<RokuKey> = []

    private enum Command {
        case key(RokuKey)
        case down(RokuKey)
        case up(RokuKey)
        case text(String)
    }

    init() {
        device = DeviceStore.current
        discovered = DeviceStore.known
        status = device == nil ? .searching : .offline

        // Commands are sent one at a time, in order, so fast swipes never arrive scrambled.
        let (stream, continuation) = AsyncStream.makeStream(of: Command.self)
        commands = continuation
        Task { [weak self] in
            for await command in stream {
                await self?.perform(command)
            }
        }
    }

    // MARK: Lifecycle

    func start() {
        guard !started else { return }
        started = true
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshStatus()
                try? await Task.sleep(for: .seconds(5))
            }
        }
        if device == nil { scan(autoSelect: true) }
    }

    func stop() {
        releaseHeldKeys()
        started = false
        pollTask?.cancel()
        pollTask = nil
    }

    // MARK: Devices

    func scan(autoSelect: Bool = false) {
        guard !isScanning else { return }
        isScanning = true
        if device == nil { status = .searching }
        Task {
            for await found in RokuDiscovery.devices() {
                if let index = discovered.firstIndex(where: { $0.id == found.id }) {
                    discovered[index] = found
                } else {
                    discovered.append(found)
                }
                // Same Roku, new IP address (DHCP lease changed): follow it.
                if let current = device, current.id == found.id, current.host != found.host {
                    select(found)
                } else if autoSelect && device == nil {
                    select(found)
                }
            }
            isScanning = false
            if device == nil { status = .offline }
        }
    }

    func select(_ newDevice: RokuDevice) {
        device = newDevice
        DeviceStore.current = newDevice
        status = .online
        Task { await refreshStatus() }
    }

    func addManually(_ address: String) async -> Bool {
        let host = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return false }
        do {
            let info = try await RokuClient.deviceInfo(host: host)
            let newDevice = info.device(host: host)
            if !discovered.contains(where: { $0.id == newDevice.id }) { discovered.append(newDevice) }
            select(newDevice)
            return true
        } catch {
            alertMessage = (error as? LocalizedError)?.errorDescription ?? "No Roku answered at \(host)."
            return false
        }
    }

    func forget(_ old: RokuDevice) {
        DeviceStore.forget(old)
        discovered.removeAll { $0.id == old.id }
        if device?.id == old.id {
            device = nil
            status = .offline
        }
    }

    func refreshStatus() async {
        guard let current = device else { return }
        do {
            let info = try await RokuClient.deviceInfo(host: current.host, timeout: 2.5)
            status = .online
            if info.name != current.name {
                var renamed = current
                renamed.name = info.name
                device = renamed
                DeviceStore.current = renamed
            }
        } catch {
            status = .offline
            if !isScanning { scan() }
        }
    }

    // MARK: Commands

    func press(_ key: RokuKey) {
        guard device != nil else {
            showPicker = true
            return
        }
        commands?.yield(.key(key))
    }

    /// Long press: holds the key down on the Roku until `holdEnded` is called.
    func holdBegan(_ key: RokuKey) {
        guard device != nil else {
            showPicker = true
            return
        }
        guard heldKeys.insert(key).inserted else { return }
        commands?.yield(.down(key))
    }

    func holdEnded(_ key: RokuKey) {
        guard heldKeys.remove(key) != nil else { return }
        commands?.yield(.up(key))
    }

    /// Never leave a key stuck down on the TV.
    func releaseHeldKeys() {
        for key in heldKeys { commands?.yield(.up(key)) }
        heldKeys.removeAll()
    }

    func type(_ text: String) {
        guard device != nil, !text.isEmpty else { return }
        commands?.yield(.text(text))
    }

    private func perform(_ command: Command) async {
        guard let target = device else { return }
        do {
            switch command {
            case .key(let key):
                try await RokuClient.keypress(key, on: target)
            case .down(let key):
                try await RokuClient.keydown(key, on: target)
            case .up(let key):
                try await RokuClient.keyup(key, on: target)
            case .text(let text):
                for character in text {
                    try await RokuClient.literal(character, on: target)
                }
            }
            if status != .online { status = .online }
        } catch RokuError.limitedMode {
            alertMessage = RokuError.limitedMode.errorDescription
        } catch {
            status = .offline
        }
    }
}
