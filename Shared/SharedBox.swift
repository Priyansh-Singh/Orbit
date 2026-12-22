import Foundation
import Security

/// The place the app and its widgets both can reach. With an app group in the signing profile that's a shared folder.
/// A copy signed without one tries the keychain, which some profiles share between an app and its widgets.
enum SharedBox {
    enum Name: String { case plan, taps }

    private static let service = "app.orbit.shared"

    static func write(_ data: Data, as name: Name) {
        for folder in folders {
            try? data.write(to: folder.appendingPathComponent("orbit-\(name.rawValue).json"), options: .atomic)
        }
        // The keychain is meant for small things, so it's only the second choice.
        guard folders.isEmpty else { return }
        SecItemDelete(query(name) as CFDictionary)
        for group in [nil] + keychainGroups.map(Optional.some) {
            var item = query(name)
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            if let group = group { item[kSecAttrAccessGroup as String] = group }
            SecItemAdd(item as CFDictionary, nil)
        }
    }

    static func read(_ name: Name) -> Data? {
        for folder in folders {
            if let data = try? Data(contentsOf: folder.appendingPathComponent("orbit-\(name.rawValue).json")) { return data }
        }
        guard folders.isEmpty else { return nil }
        var search = query(name)
        search[kSecReturnData as String] = true
        search[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        return SecItemCopyMatching(search as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
    }

    static func clear(_ name: Name) {
        for folder in folders { try? FileManager.default.removeItem(at: folder.appendingPathComponent("orbit-\(name.rawValue).json")) }
        if folders.isEmpty { SecItemDelete(query(name) as CFDictionary) }
    }

    /// The keychain holds a few kilobytes comfortably, a folder any size.
    static var isRoomy: Bool { !folders.isEmpty }

    private static func query(_ name: Name) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name.rawValue]
    }

    // MARK: What this copy was signed with

    /// Whoever signs Orbit decides the name of the app group, so it's read from the signing profile inside the app.
    private static let folders: [URL] = {
        var names = profile["com.apple.security.application-groups"] as? [String] ?? []
        // AltStore and SideStore write the group they made here.
        names += Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        names.append("group.com.orbitplanner.app")
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }.sorted()
            .compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
    }()

    private static let keychainGroups = profile["keychain-access-groups"] as? [String] ?? []

    /// The entitlements in the signing profile: this bundle's own, or the app's when a widget has none.
    private static let profile: [String: Any] = {
        let here = Bundle.main.bundleURL
        for bundle in [here, here.deletingLastPathComponent().deletingLastPathComponent()] {
            if let data = try? Data(contentsOf: bundle.appendingPathComponent("embedded.mobileprovision")), let found = entitlements(in: data) { return found }
        }
        return [:]
    }()

    /// A signing profile is a property list wrapped in a signature.
    static func entitlements(in data: Data) -> [String: Any]? {
        guard let from = data.range(of: Data("<?xml".utf8)), let to = data.range(of: Data("</plist>".utf8), in: from.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data.subdata(in: from.lowerBound..<to.upperBound), format: nil) as? [String: Any] else { return nil }
        return plist["Entitlements"] as? [String: Any]
    }
}

extension SharedBox {
    static func plan() -> PlanSnapshot? { read(.plan).flatMap { try? JSONDecoder().decode(PlanSnapshot.self, from: $0) } }
    static func taps() -> [WidgetTap] { read(.taps).flatMap { try? JSONDecoder().decode([WidgetTap].self, from: $0) } ?? [] }

    static func save(_ plan: PlanSnapshot) {
        if let data = try? JSONEncoder().encode(plan) { write(data, as: .plan) }
    }

    /// The last tap on a task is the one that counts.
    static func add(_ tap: WidgetTap) {
        let all = taps().filter { $0.id != tap.id || $0.day != tap.day } + [tap]
        if let data = try? JSONEncoder().encode(all) { write(data, as: .taps) }
    }
}
