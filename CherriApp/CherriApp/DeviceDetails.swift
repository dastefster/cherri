// ===================================
// Device Details
// v0.0.1 BUILD 2026-12-18 21:45
// The developer information a log line can carry when a Log action's Include Device Details option is on: iOS, hardware, app, network, battery, Low Power Mode and thermal state. Read only at the moment a line is written, and never when the option is off.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation
import Network
import UIKit

// ===================================
// MODEL
// ===================================

// A label and a value, kept in order, so the card shows them the way they were collected and an older build can still read a line from a newer one.
nonisolated struct DeviceDetail: Codable, Hashable, Sendable {
    let label: String
    let value: String
}

// ===================================
// COLLECT
// ===================================

nonisolated enum DeviceDetails {
    static func collect() async -> [DeviceDetail] {
        var details = [
            DeviceDetail(label: "iOS", value: osVersion),
            DeviceDetail(label: "Device", value: hardware),
            DeviceDetail(label: "App", value: appVersion),
        ]

        if let path = await networkPath() {
            details.append(DeviceDetail(label: "Network", value: networkType(of: path)))
            details.append(DeviceDetail(label: "Constrained", value: path.isConstrained ? "Yes" : "No"))
            details.append(DeviceDetail(label: "Expensive", value: path.isExpensive ? "Yes" : "No"))
        } else {
            details.append(DeviceDetail(label: "Network", value: "Unknown"))
        }

        details.append(DeviceDetail(label: "Battery", value: await battery()))
        details.append(DeviceDetail(label: "Low Power Mode", value: ProcessInfo.processInfo.isLowPowerModeEnabled ? "On" : "Off"))
        details.append(DeviceDetail(label: "Thermal State", value: thermalState))
        return details
    }

    // ===================================
    // SYSTEM AND APP
    // ===================================

    private static var osVersion: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        var text = "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        if let build = sysctlString("kern.osversion") {
            text += " (\(build))"
        }
        return text
    }

    // The marketing name for people, the identifier for bug reports: the identifier is what tells two phones of the same name apart.
    private static var hardware: String {
        "\(PhoneModelName.current) (\(PhoneModelName.identifier))"
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    // ===================================
    // NETWORK
    // ===================================

    // Hands out true once, so the first path update and the timeout can't both resume the same continuation.
    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var taken = false

        func take() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if taken { return false }
            taken = true
            return true
        }
    }

    // A monitor reports its first path right after it starts. One second is plenty, and a log line must never hang on the network.
    private static func networkPath() async -> NWPath? {
        await withCheckedContinuation { continuation in
            let monitor = NWPathMonitor()
            let queue = DispatchQueue(label: "cherri.devicedetails.network")
            let once = Once()

            monitor.pathUpdateHandler = { path in
                guard once.take() else { return }
                monitor.cancel()
                continuation.resume(returning: path)
            }
            monitor.start(queue: queue)

            queue.asyncAfter(deadline: .now() + 1) {
                guard once.take() else { return }
                monitor.cancel()
                continuation.resume(returning: nil)
            }
        }
    }

    private static func networkType(of path: NWPath) -> String {
        guard path.status == .satisfied else { return "None" }
        if path.usesInterfaceType(.wifi) { return "Wi-Fi" }
        if path.usesInterfaceType(.cellular) { return "Cellular" }
        if path.usesInterfaceType(.wiredEthernet) { return "Ethernet" }
        return "Other"
    }

    // ===================================
    // BATTERY AND THERMAL
    // ===================================

    // UIDevice only answers on the main actor. Monitoring is switched on just for the read and put back, so nothing else in the app is affected.
    private static func battery() async -> String {
        await MainActor.run {
            let device = UIDevice.current
            let wasMonitoring = device.isBatteryMonitoringEnabled
            device.isBatteryMonitoringEnabled = true
            defer { device.isBatteryMonitoringEnabled = wasMonitoring }

            let state: String
            switch device.batteryState {
            case .charging: state = "Charging"
            case .full: state = "Full"
            case .unplugged: state = "Unplugged"
            default: state = "Unknown"
            }

            // A level of -1 means iOS couldn't say.
            guard device.batteryLevel >= 0 else { return "Unknown · \(state)" }
            return "\(Int((device.batteryLevel * 100).rounded()))% · \(state)"
        }
    }

    private static var thermalState: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: "Nominal"
        case .fair: "Fair"
        case .serious: "Serious"
        case .critical: "Critical"
        @unknown default: "Unknown"
        }
    }
}
