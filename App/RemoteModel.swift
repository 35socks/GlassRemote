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
    var showApps = false
    /// Counts button presses and touches, so on-screen labels know when the remote is idle.
    private(set) var activity = 0
    private(set) var favourites: [RokuApp] = DeviceStore.favourites
    var alertMessage: String?

    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var commands: AsyncStream<(Command, RokuDevice)>.Continuation?
    @ObservationIgnored private var started = false
    /// Keys currently held down on the Roku (long press). Released if the app leaves the foreground.
    @ObservationIgnored private var heldKeys: [RokuKey: RokuDevice] = [:]
    @ObservationIgnored private var lastAutoScan: Date = .distantPast

    private enum Command {
        case key(RokuKey)
        case down(RokuKey)
        case up(RokuKey)
        case text(String)
        case launch(RokuApp)
        case finish(UIBackgroundTaskIdentifier)
    }

    init() {
        device = DeviceStore.current
        discovered = DeviceStore.known
        status = device == nil ? .searching : .offline

        // Commands are sent one at a time, in order, so fast swipes never arrive scrambled.
        let (stream, continuation) = AsyncStream.makeStream(of: (Command, RokuDevice).self)
        commands = continuation
        Task { [weak self] in
            for await (command, target) in stream {
                await self?.perform(command, on: target)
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
        // The decimal pad types "," in some regions.
        let host = address.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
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
            // The selection may have changed while we were waiting.
            guard device?.id == current.id else { return }
            status = .online
            if info.name != current.name {
                var renamed = current
                renamed.name = info.name
                device = renamed
                DeviceStore.current = renamed
            }
        } catch {
            guard device?.id == current.id else { return }
            status = .offline
            // A sweep probes the whole subnet, so don't repeat it on every poll.
            if !isScanning && Date().timeIntervalSince(lastAutoScan) > 30 {
                lastAutoScan = Date()
                scan()
            }
        }
    }

    // MARK: Commands

    func noteActivity() {
        activity += 1
    }

    func press(_ key: RokuKey) {
        noteActivity()
        guard let target = device else {
            showPicker = true
            return
        }
        commands?.yield((.key(key), target))
    }

    /// Long press: holds the key down on the Roku until `holdEnded` is called.
    func holdBegan(_ key: RokuKey) {
        noteActivity()
        guard let target = device else {
            showPicker = true
            return
        }
        guard heldKeys[key] == nil else { return }
        heldKeys[key] = target
        commands?.yield((.down(key), target))
    }

    /// Releases on the Roku that received the press, even if the selection has changed since.
    func holdEnded(_ key: RokuKey) {
        guard let target = heldKeys.removeValue(forKey: key) else { return }
        commands?.yield((.up(key), target))
    }

    /// Never leave a key stuck down on the TV. Asks iOS for a moment to finish sending.
    func releaseHeldKeys() {
        guard !heldKeys.isEmpty else { return }
        let background = UIApplication.shared.beginBackgroundTask()
        for (key, target) in heldKeys { commands?.yield((.up(key), target)) }
        if let last = heldKeys.values.first { commands?.yield((.finish(background), last)) }
        heldKeys.removeAll()
    }

    func type(_ text: String) {
        guard let target = device, !text.isEmpty else { return }
        commands?.yield((.text(text), target))
    }

    func isFavourite(_ app: RokuApp) -> Bool {
        favourites.contains { $0.id == app.id }
    }

    func toggleFavourite(_ app: RokuApp) {
        if isFavourite(app) {
            favourites.removeAll { $0.id == app.id }
        } else {
            favourites.append(app)
        }
        DeviceStore.favourites = favourites
    }

    func launch(_ app: RokuApp) {
        guard let target = device else { return }
        commands?.yield((.launch(app), target))
    }

    func apps() async throws -> [RokuApp] {
        guard let target = device else { return [] }
        return try await RokuClient.apps(on: target)
    }

    private func perform(_ command: Command, on target: RokuDevice) async {
        do {
            switch command {
            case .key(let key):
                try await RokuClient.keypress(key, on: target)
            case .down(let key):
                try await RokuClient.keydown(key, on: target)
            case .up(let key):
                // A lost release would leave the key stuck, so try twice.
                do {
                    try await RokuClient.keyup(key, on: target)
                } catch {
                    try await RokuClient.keyup(key, on: target)
                }
            case .text(let text):
                for character in text {
                    try await RokuClient.literal(character, on: target)
                }
            case .launch(let app):
                try await RokuClient.launch(app, on: target)
            case .finish(let background):
                UIApplication.shared.endBackgroundTask(background)
                return
            }
            if status != .online { status = .online }
        } catch RokuError.limitedMode {
            alertMessage = RokuError.limitedMode.errorDescription
        } catch {
            status = .offline
        }
    }
}
