import Foundation

// MARK: - Model

/// A Roku device on the local network, addressed through the External Control Protocol (ECP) on port 8060.
struct RokuDevice: Codable, Hashable, Identifiable, Sendable {
    var host: String
    var port: Int = 8060
    var name: String
    var model: String
    var serial: String
    var isTV: Bool

    var id: String { serial.isEmpty ? host : serial }

    var baseURLString: String { "http://\(host):\(port)" }
}

/// ECP key names. See "Keypress key values" in Roku's External Control Protocol documentation.
enum RokuKey: String, Sendable {
    case home = "Home"
    case back = "Back"
    case select = "Select"
    case up = "Up"
    case down = "Down"
    case left = "Left"
    case right = "Right"
    case play = "Play"
    case rewind = "Rev"
    case forward = "Fwd"
    case instantReplay = "InstantReplay"
    case options = "Info"
    case volumeUp = "VolumeUp"
    case volumeDown = "VolumeDown"
    case volumeMute = "VolumeMute"
    case power = "Power"
    case powerOff = "PowerOff"
    case powerOn = "PowerOn"
    case backspace = "Backspace"
    case enter = "Enter"
}

/// An installed channel, from `/query/apps`.
struct RokuApp: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
}

private final class AppListCollector: NSObject, XMLParserDelegate {
    var apps: [RokuApp] = []
    private var id: String?
    private var name = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        id = elementName == "app" ? attributeDict["id"] : nil
        name = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        name += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?) {
        if elementName == "app", let id { apps.append(RokuApp(id: id, name: name)) }
        id = nil
    }
}

enum RokuError: LocalizedError {
    case badResponse(Int)
    case limitedMode
    case invalidAddress

    var errorDescription: String? {
        switch self {
        case .badResponse(let code):
            return "The Roku replied with an error (\(code))."
        case .limitedMode:
            return "This Roku is blocking remote apps. On the Roku, open Settings › System › Advanced system settings › Control by mobile apps and set Network access to Default or Enabled."
        case .invalidAddress:
            return "That doesn't look like a valid IP address."
        }
    }
}

// MARK: - Device info

/// Parsed `/query/device-info` response.
struct DeviceInfo: Sendable {
    let fields: [String: String]

    private func value(_ key: String) -> String? {
        guard let v = fields[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else { return nil }
        return v
    }

    var name: String {
        value("user-device-name")
            ?? value("friendly-device-name")
            ?? value("default-device-name")
            ?? value("friendly-model-name")
            ?? "Roku"
    }
    var model: String { value("friendly-model-name") ?? value("model-name") ?? "Roku" }
    var serial: String { value("serial-number") ?? value("device-id") ?? "" }
    var isTV: Bool { value("is-tv") == "true" }
    var powerMode: String { value("power-mode") ?? "PowerOn" }

    func device(host: String) -> RokuDevice {
        RokuDevice(host: host, name: name, model: model, serial: serial, isTV: isTV)
    }
}

/// Collects leaf element text from a flat XML document such as `<device-info>`.
private final class FlatXMLCollector: NSObject, XMLParserDelegate {
    var fields: [String: String] = [:]
    private var text = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { fields[elementName] = trimmed }
        text = ""
    }
}

// MARK: - Client

enum RokuClient {
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3
        config.timeoutIntervalForResource = 5
        config.waitsForConnectivity = false
        config.httpMaximumConnectionsPerHost = 2
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    /// Sends a single key press (`POST /keypress/<key>`).
    static func keypress(_ key: RokuKey, on device: RokuDevice) async throws {
        try await post("/keypress/\(key.rawValue)", to: device)
    }

    /// Starts holding a key down (`POST /keydown/<key>`). Always pair with `keyup`.
    static func keydown(_ key: RokuKey, on device: RokuDevice) async throws {
        try await post("/keydown/\(key.rawValue)", to: device)
    }

    /// Releases a key held with `keydown` (`POST /keyup/<key>`).
    static func keyup(_ key: RokuKey, on device: RokuDevice) async throws {
        try await post("/keyup/\(key.rawValue)", to: device)
    }

    /// Types one character into an on-screen keyboard (`POST /keypress/Lit_<char>`).
    static func literal(_ character: Character, on device: RokuDevice) async throws {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        guard let encoded = String(character).addingPercentEncoding(withAllowedCharacters: allowed) else { return }
        try await post("/keypress/Lit_\(encoded)", to: device)
    }

    static func apps(on device: RokuDevice) async throws -> [RokuApp] {
        guard let url = URL(string: device.baseURLString + "/query/apps") else { throw RokuError.invalidAddress }
        let (data, response) = try await session.data(from: url)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 403 { throw RokuError.limitedMode }
        guard (200..<300).contains(code) else { throw RokuError.badResponse(code) }

        let collector = AppListCollector()
        let parser = XMLParser(data: data)
        parser.delegate = collector
        parser.parse()
        return collector.apps
    }

    static func launch(_ app: RokuApp, on device: RokuDevice) async throws {
        try await post("/launch/\(app.id)", to: device)
    }

    static func iconURL(for app: RokuApp, on device: RokuDevice) -> URL? {
        URL(string: device.baseURLString + "/query/icon/\(app.id)")
    }

    static func deviceInfo(host: String, port: Int = 8060, timeout: TimeInterval = 3) async throws -> DeviceInfo {
        guard let url = URL(string: "http://\(host):\(port)/query/device-info") else { throw RokuError.invalidAddress }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 403 { throw RokuError.limitedMode }
        guard (200..<300).contains(code) else { throw RokuError.badResponse(code) }

        let collector = FlatXMLCollector()
        let parser = XMLParser(data: data)
        parser.delegate = collector
        parser.parse()
        guard !collector.fields.isEmpty else { throw RokuError.badResponse(code) }
        return DeviceInfo(fields: collector.fields)
    }

    private static func post(_ path: String, to device: RokuDevice) async throws {
        guard let url = URL(string: device.baseURLString + path) else { throw RokuError.invalidAddress }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = Data()
        let (_, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 403 { throw RokuError.limitedMode }
        guard (200..<300).contains(code) else { throw RokuError.badResponse(code) }
    }

    /// Presses a key on the saved device. If it can't be reached (for example its IP changed),
    /// the network is scanned and the press is retried on the device that is found.
    /// Used by Control Center and Shortcuts, which run without the app open.
    static func pressResolvingDevice(_ key: RokuKey) async throws {
        let saved = DeviceStore.current
        if let saved {
            do {
                try await keypress(key, on: saved)
                return
            } catch RokuError.limitedMode {
                throw RokuError.limitedMode
            } catch {
                // Fall through to rediscovery.
            }
        }
        guard let found = await RokuDiscovery.findFirst(preferring: saved?.id) else {
            throw RemoteIntentError.noDevice
        }
        DeviceStore.current = found
        try await keypress(key, on: found)
    }
}
