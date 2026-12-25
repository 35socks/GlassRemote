import Foundation

/// Persists the selected Roku in the shared App Group so the Control Center controls
/// (which run in the widget extension) can reach the same device as the app.
enum DeviceStore {
    static let appGroup = "group.com.example.glassremote"

    private static let currentKey = "currentDevice"
    private static let knownKey = "knownDevices"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroup) ?? .standard
    }

    static var current: RokuDevice? {
        get { decode(RokuDevice.self, key: currentKey) }
        set {
            if let newValue {
                encode(newValue, key: currentKey)
                remember(newValue)
            } else {
                defaults.removeObject(forKey: currentKey)
            }
        }
    }

    static var favourites: [RokuApp] {
        get { decode([RokuApp].self, key: "favouriteApps") ?? [] }
        set { encode(newValue, key: "favouriteApps") }
    }

    static var known: [RokuDevice] {
        decode([RokuDevice].self, key: knownKey) ?? []
    }

    static func remember(_ device: RokuDevice) {
        var list = known.filter { $0.id != device.id }
        list.insert(device, at: 0)
        encode(Array(list.prefix(8)), key: knownKey)
    }

    static func forget(_ device: RokuDevice) {
        encode(known.filter { $0.id != device.id }, key: knownKey)
        if current?.id == device.id { defaults.removeObject(forKey: currentKey) }
    }

    private static func decode<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func encode<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }
}
