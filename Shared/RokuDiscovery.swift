import Foundation
import Darwin

/// Finds Roku devices on the local network using two strategies in parallel:
///
/// 1. SSDP (`M-SEARCH` with `ST: roku:ecp`), Roku's documented discovery method.
///    iOS only allows multicast for apps holding Apple's multicast entitlement, so in an
///    unsigned / sideloaded build this usually fails silently.
/// 2. A subnet sweep that asks every address on the Wi-Fi /24 for `/query/device-info`
///    on port 8060. This needs only Local Network permission, so it always works.
enum RokuDiscovery {

    /// Streams each Roku as soon as it answers. The stream finishes when both strategies are done.
    static func devices() -> AsyncStream<RokuDevice> {
        AsyncStream { continuation in
            let task = Task {
                await scan { continuation.yield($0) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Returns the device with `preferredID` if it is found, otherwise the first Roku that answers.
    static func findFirst(preferring preferredID: String? = nil) async -> RokuDevice? {
        var firstAny: RokuDevice?
        for await device in devices() {
            if preferredID == nil || device.id == preferredID { return device }
            if firstAny == nil { firstAny = device }
        }
        return firstAny
    }

    static func scan(onFound: @escaping @Sendable (RokuDevice) -> Void) async {
        async let viaSSDP: Void = runSSDP(onFound: onFound)
        async let viaSweep: Void = sweepSubnet(onFound: onFound)
        _ = await (viaSSDP, viaSweep)
    }

    /// Probes a single address. Used for manual entry and by the sweep.
    static func probe(_ host: String, timeout: TimeInterval = 1.2) async -> RokuDevice? {
        guard let info = try? await RokuClient.deviceInfo(host: host, timeout: timeout) else { return nil }
        return info.device(host: host)
    }

    // MARK: SSDP

    private static func runSSDP(onFound: @escaping @Sendable (RokuDevice) -> Void) async {
        let hosts = await Task.detached(priority: .userInitiated) { ssdpSearch(timeout: 2.0) }.value
        for host in hosts {
            if Task.isCancelled { return }
            if let device = await probe(host, timeout: 2.5) { onFound(device) }
        }
    }

    private static func ssdpSearch(timeout: TimeInterval) -> [String] {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return [] }
        defer { close(fd) }

        var tv = timeval(tv_sec: 0, tv_usec: 250_000)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(1900).bigEndian
        addr.sin_addr.s_addr = inet_addr("239.255.255.250")

        let message = "M-SEARCH * HTTP/1.1\r\nHost: 239.255.255.250:1900\r\nMan: \"ssdp:discover\"\r\nST: roku:ecp\r\nMX: 1\r\n\r\n"
        let bytes = Array(message.utf8)

        var anySent = false
        for _ in 0..<2 {
            let sent = bytes.withUnsafeBytes { raw -> Int in
                withUnsafePointer(to: &addr) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                        sendto(fd, raw.baseAddress, raw.count, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
            if sent > 0 { anySent = true }
        }
        guard anySent else { return [] }

        var hosts = Set<String>()
        var buffer = [UInt8](repeating: 0, count: 2048)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let count = buffer.withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, 0) }
            guard count > 0 else { continue }
            let reply = String(decoding: buffer[0..<count], as: UTF8.self)
            if let host = locationHost(in: reply) { hosts.insert(host) }
        }
        return Array(hosts)
    }

    private static func locationHost(in reply: String) -> String? {
        for line in reply.components(separatedBy: "\r\n") {
            let lower = line.lowercased()
            guard lower.hasPrefix("location:") else { continue }
            let value = line.dropFirst("location:".count).trimmingCharacters(in: .whitespaces)
            return URL(string: value)?.host
        }
        return nil
    }

    // MARK: Subnet sweep

    private static func sweepSubnet(onFound: @escaping @Sendable (RokuDevice) -> Void) async {
        let hosts = localSubnetHosts()
        guard !hosts.isEmpty else { return }
        let width = 48

        await withTaskGroup(of: RokuDevice?.self) { group in
            var iterator = hosts.makeIterator()
            for _ in 0..<width {
                guard let host = iterator.next() else { break }
                group.addTask { await probe(host) }
            }
            while let result = await group.next() {
                if let device = result { onFound(device) }
                if Task.isCancelled { group.cancelAll(); return }
                if let host = iterator.next() {
                    group.addTask { await probe(host) }
                }
            }
        }
    }

    /// Every other address on the Wi-Fi subnet, capped to a /24 around the phone's address.
    static func localSubnetHosts() -> [String] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }

        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let sa = entry.ifa_addr, let maskSA = entry.ifa_netmask,
                  sa.pointee.sa_family == sa_family_t(AF_INET) else { continue }
            let name = String(cString: entry.ifa_name)
            guard name.hasPrefix("en") else { continue }

            let ip = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
            }
            var mask = maskSA.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
            }
            // Skip link-local 169.254.x.x
            if ip >> 16 == 0xA9FE { continue }
            if mask < 0xFFFF_FF00 { mask = 0xFFFF_FF00 }

            let network = ip & mask
            let broadcast = network | ~mask
            guard broadcast > network + 1 else { continue }

            var result: [String] = []
            var address = network + 1
            while address < broadcast {
                if address != ip { result.append(ipString(address)) }
                address += 1
            }
            return result
        }
        return []
    }

    private static func ipString(_ value: UInt32) -> String {
        "\((value >> 24) & 0xFF).\((value >> 16) & 0xFF).\((value >> 8) & 0xFF).\(value & 0xFF)"
    }
}
