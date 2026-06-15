//
//  NetworkInfo.swift
//  DJIControlServer
//
//  Resolves the device's Wi-Fi IPv4 address so it can be displayed in the
//  UI (the address clients use to reach the control server). Equivalent to
//  the Android `WifiManager` / `Formatter.formatIpAddress` lookup.
//

import Foundation

enum NetworkInfo {

    /// Returns the IPv4 address of the Wi-Fi interface (`en0`), if connected.
    static func wifiIPv4Address() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let interface = current.pointee
            let family = interface.ifa_addr.pointee.sa_family
            if family == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(interface.ifa_addr,
                                socklen_t(interface.ifa_addr.pointee.sa_len),
                                &hostname, socklen_t(hostname.count),
                                nil, 0, NI_NUMERICHOST)
                    address = String(cString: hostname)
                }
            }
            pointer = interface.ifa_next
        }
        return address
    }
}
