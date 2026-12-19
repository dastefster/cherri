// ===================================
// Phone Model Name
// v0.0.2 BUILD 2026-12-18 21:45
// Turns this iPhone's hardware code (like iPhone18,1) into the name people know it by (iPhone 17 Pro), so the Mac can show which phone it is paired with.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation


// ===================================
// MODEL NAME
// ===================================

// iOS hides the name people gave their phone from apps that don't hold a special Apple entitlement, so this sends the model instead. It also keeps the Mac's menu line a predictable length.
nonisolated enum PhoneModelName {
    // A new iPhone that isn't in the table yet falls back to plain "iPhone" until the next app update adds it.
    static var current: String {
        name(forCode: identifier)
    }

    // The raw hardware code, like iPhone18,2. Bug reports want it because two phones with the same name can be different hardware.
    static var identifier: String {
        var system = utsname()
        uname(&system)
        return withUnsafePointer(to: &system.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
    }

    static func name(forCode code: String) -> String {
        if let known = names[code] { return known }
        return code.hasPrefix("iPad") ? "iPad" : "iPhone"
    }

    private static let names: [String: String] = [
        "iPhone12,1": "iPhone 11",
        "iPhone12,3": "iPhone 11 Pro",
        "iPhone12,5": "iPhone 11 Pro Max",
        "iPhone12,8": "iPhone SE (2nd generation)",
        "iPhone13,1": "iPhone 12 mini",
        "iPhone13,2": "iPhone 12",
        "iPhone13,3": "iPhone 12 Pro",
        "iPhone13,4": "iPhone 12 Pro Max",
        "iPhone14,4": "iPhone 13 mini",
        "iPhone14,5": "iPhone 13",
        "iPhone14,2": "iPhone 13 Pro",
        "iPhone14,3": "iPhone 13 Pro Max",
        "iPhone14,6": "iPhone SE (3rd generation)",
        "iPhone14,7": "iPhone 14",
        "iPhone14,8": "iPhone 14 Plus",
        "iPhone15,2": "iPhone 14 Pro",
        "iPhone15,3": "iPhone 14 Pro Max",
        "iPhone15,4": "iPhone 15",
        "iPhone15,5": "iPhone 15 Plus",
        "iPhone16,1": "iPhone 15 Pro",
        "iPhone16,2": "iPhone 15 Pro Max",
        "iPhone17,1": "iPhone 16 Pro",
        "iPhone17,2": "iPhone 16 Pro Max",
        "iPhone17,3": "iPhone 16",
        "iPhone17,4": "iPhone 16 Plus",
        "iPhone17,5": "iPhone 16e",
        "iPhone18,1": "iPhone 17 Pro",
        "iPhone18,2": "iPhone 17 Pro Max",
        "iPhone18,3": "iPhone 17",
        "iPhone18,4": "iPhone Air",
        "iPhone18,5": "iPhone 17e",
        "iPhone19,2": "iPhone 18 Pro",
        "iPhone19,3": "iPhone 18 Pro Max",
        "iPhone19,7": "iPhone 18 Pro Max",
        "iPhone19,4": "iPhone Duo",
    ]
}
