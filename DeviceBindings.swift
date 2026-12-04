import Foundation

enum AudioTarget: Hashable, Codable {
    case playbackOutput(uid: String)
    case bluetooth(address: String)

    var id: String {
        switch self {
        case .playbackOutput(let uid):
            // Swift String equality treats canonically equivalent Unicode as equal.
            return "output:\(Data(uid.utf8).base64EncodedString())"
        case .bluetooth(let address): return "bluetooth:\(address)"
        }
    }

    static func == (lhs: AudioTarget, rhs: AudioTarget) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct DeviceBinding: Codable, Equatable {
    var target: AudioTarget
    var hotkey: AudioHotkey
}

enum DeviceBindings {
    private struct LegacyBinding: Decodable {
        let deviceID: String
        let shortcut: String
    }

    private enum SettingsError: LocalizedError {
        case invalidBindings

        var errorDescription: String? { "The saved shortcut settings could not be read." }
    }

    private static let key = "DeviceBindingsV2"
    private static let legacyKey = "DeviceBindings"

    static func load(from defaults: UserDefaults) throws -> [DeviceBinding] {
        if let saved = defaults.object(forKey: key) {
            guard let data = saved as? Data,
                  let bindings = try? JSONDecoder().decode([DeviceBinding].self, from: data) else {
                throw SettingsError.invalidBindings
            }
            try validate(bindings)
            if defaults.object(forKey: legacyKey) != nil {
                defaults.removeObject(forKey: legacyKey)
            }
            return bindings
        }
        guard let saved = defaults.object(forKey: legacyKey) else { return [] }
        guard let data = saved as? Data,
              let legacy = try? JSONDecoder().decode([LegacyBinding].self, from: data) else {
            throw SettingsError.invalidBindings
        }
        let bindings = try legacy.map { binding -> DeviceBinding in
            guard let address = canonicalBluetoothAddress(binding.deviceID),
                  let hotkey = try? AudioHotkey(binding.shortcut) else {
                throw SettingsError.invalidBindings
            }
            return DeviceBinding(target: .bluetooth(address: address), hotkey: hotkey)
        }
        try save(bindings, to: defaults)
        defaults.removeObject(forKey: legacyKey)
        return bindings
    }

    static func save(_ bindings: [DeviceBinding], to defaults: UserDefaults) throws {
        try validate(bindings)
        defaults.set(try JSONEncoder().encode(bindings), forKey: key)
    }

    private static func validate(_ bindings: [DeviceBinding]) throws {
        var targets = Set<AudioTarget>()
        var hotkeys = Set<AudioHotkey>()
        for binding in bindings {
            switch binding.target {
            case .playbackOutput(let uid):
                guard !uid.isEmpty else { throw SettingsError.invalidBindings }
            case .bluetooth(let address):
                guard canonicalBluetoothAddress(address) == address else { throw SettingsError.invalidBindings }
            }
            guard targets.insert(binding.target).inserted, hotkeys.insert(binding.hotkey).inserted else {
                throw SettingsError.invalidBindings
            }
        }
    }

    private static func canonicalBluetoothAddress(_ address: String) -> String? {
        let separator: Character = address.contains(":") ? ":" : "-"
        let parts = address.split(separator: separator, omittingEmptySubsequences: false)
        let digits = Array(parts.joined().utf8)
        guard parts.count == 1 || (parts.count == 6 && parts.allSatisfy({ $0.utf8.count == 2 })),
              digits.count == 12,
              digits.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else {
            return nil
        }
        return stride(from: 0, to: digits.count, by: 2)
            .map { String(decoding: digits[$0..<($0 + 2)], as: UTF8.self).uppercased() }
            .joined(separator: ":")
    }
}
