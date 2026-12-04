import Foundation

private final class InMemoryDeviceDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    override func object(forKey key: String) -> Any? { values[key] }

    override func set(_ value: Any?, forKey key: String) { values[key] = value }

    override func removeObject(forKey key: String) { values[key] = nil }
}

private struct BindingTestFailure: Error, CustomStringConvertible {
    let description: String
}

private func expectBinding(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
    guard try condition() else { throw BindingTestFailure(description: message) }
}

private func expectBindingRejection(_ message: String, _ operation: () throws -> Void) throws {
    do { try operation() } catch { return }
    throw BindingTestFailure(description: message)
}

func testDeviceBindings() throws {
    let currentKey = "DeviceBindingsV2"
    let legacyKey = "DeviceBindings"
    let defaults = InMemoryDeviceDefaults()
    try expectBinding(try DeviceBindings.load(from: defaults).isEmpty, "Fresh installs must have no shortcuts.")
    try expectBinding(defaults.object(forKey: currentKey) == nil, "A fresh load must not create bindings.")

    let addressParts = ["02", "00", "00", "00", "00", "AB"]
    let address = addressParts.joined(separator: ":")
    let legacy = try JSONSerialization.data(withJSONObject: [[
        "deviceID": addressParts.joined(separator: "-").lowercased(),
        "deviceName": "Synthetic Headphones",
        "shortcut": "Control+Option+Command+C",
    ]])
    defaults.set(legacy, forKey: legacyKey)
    let connect = DeviceBinding(target: .bluetooth(address: address), hotkey: try AudioHotkey("Control+Option+Command+C"))
    try expectBinding(try DeviceBindings.load(from: defaults) == [connect], "Legacy shortcuts must migrate as Connect Only.")
    try expectBinding(defaults.object(forKey: legacyKey) == nil, "Migration must remove the legacy entry with device names.")
    guard let migrated = defaults.object(forKey: currentKey) as? Data else {
        throw BindingTestFailure(description: "Migration did not save current bindings.")
    }
    try expectBinding(!String(decoding: migrated, as: UTF8.self).contains("Synthetic Headphones"), "Device names must be absent from current bindings.")

    let output = DeviceBinding(target: .playbackOutput(uid: address), hotkey: try AudioHotkey("Control+Option+Command+F6"))
    try expectBinding(output.target.id != connect.target.id, "The two kinds of target need distinct identities.")
    try DeviceBindings.save([connect, output], to: defaults)
    try expectBinding(try DeviceBindings.load(from: defaults) == [connect, output], "Current bindings must round-trip.")

    let composed = AudioTarget.playbackOutput(uid: "synthetic.\u{00C5}")
    let decomposed = AudioTarget.playbackOutput(uid: "synthetic.A\u{030A}")
    try expectBinding(composed.id != decomposed.id && Set([composed, decomposed]).count == 2,
                      "Playback targets must compare by exact UID bytes.")
    let byteDistinctBindings = [
        DeviceBinding(target: composed, hotkey: output.hotkey),
        DeviceBinding(target: decomposed, hotkey: try AudioHotkey("Control+Option+Command+F7")),
    ]
    try DeviceBindings.save(byteDistinctBindings, to: defaults)
    try expectBinding(try DeviceBindings.load(from: defaults) == byteDistinctBindings,
                      "Byte-distinct playback targets must remain distinct after saving.")
    try DeviceBindings.save([connect, output], to: defaults)

    try expectBindingRejection("A saved hotkey must never target two devices.") {
        try DeviceBindings.save([connect, DeviceBinding(target: output.target, hotkey: connect.hotkey)], to: defaults)
    }
    try expectBindingRejection("A target must never have two saved hotkeys.") {
        try DeviceBindings.save([connect, DeviceBinding(target: connect.target, hotkey: output.hotkey)], to: defaults)
    }
    try expectBinding(try DeviceBindings.load(from: defaults) == [connect, output], "Rejected changes must preserve saved bindings.")

    let duplicated = try JSONEncoder().encode([connect, connect])
    defaults.set(legacy, forKey: legacyKey)
    defaults.set(duplicated, forKey: currentKey)
    try expectBindingRejection("Duplicate records must fail validation on load.") { _ = try DeviceBindings.load(from: defaults) }
    try expectBinding(defaults.object(forKey: currentKey) as? Data == duplicated, "Rejected data must remain available for recovery.")
    try expectBinding(defaults.object(forKey: legacyKey) as? Data == legacy, "An invalid current value must leave the legacy entry in place.")

    try DeviceBindings.save([], to: defaults)
    try expectBinding(try DeviceBindings.load(from: defaults).isEmpty, "Removing all bindings must not resurrect legacy shortcuts.")
    try expectBinding(defaults.object(forKey: legacyKey) == nil, "A valid current value must remove any leftover legacy entry.")

    let invalid = Data("broken preferences".utf8)
    defaults.set(legacy, forKey: legacyKey)
    defaults.set(invalid, forKey: currentKey)
    try expectBindingRejection("A corrupt current value must not fall back to stale legacy settings.") {
        _ = try DeviceBindings.load(from: defaults)
    }
    try expectBinding(defaults.object(forKey: currentKey) as? Data == invalid, "A failed load must preserve the current bytes.")
    try expectBinding(defaults.object(forKey: legacyKey) as? Data == legacy, "A failed load must preserve the legacy bytes.")

    defaults.set(nil, forKey: currentKey)
    let malformed = try JSONSerialization.data(withJSONObject: [[
        "deviceID": addressParts.joined(separator: "::"),
        "shortcut": "Control+Option+Command+C",
    ]])
    defaults.set(malformed, forKey: legacyKey)
    try expectBindingRejection("Invalid Bluetooth addresses must fail migration.") { _ = try DeviceBindings.load(from: defaults) }
    try expectBinding(defaults.object(forKey: legacyKey) as? Data == malformed, "A failed migration must preserve the legacy bytes.")
    try expectBinding(defaults.object(forKey: currentKey) == nil, "A failed migration must not save any current binding.")
}
