import Carbon
import Foundation

func runHotkeyTests() throws {
    func expect(_ condition: Bool, _ description: String) throws {
        guard condition else {
            throw NSError(domain: "AudioSnap.HotkeyTests", code: 1, userInfo: [NSLocalizedDescriptionKey: description])
        }
    }

    let legacy = try AudioHotkey(" ctrl + option + cmd + j ")
    try expect(legacy.keyCode == UInt32(kVK_ANSI_J), "Legacy shortcut must keep its physical key.")
    try expect(legacy.configText == "Control+Option+Command+J", "Legacy alias spelling must normalize.")
    try expect(legacy.keycaps == ["⌃", "⌥", "⌘", "J"], "Keycaps must show the normalized chord.")

    let encoder = JSONEncoder()
    let decoder = JSONDecoder()
    let syntheticKeys = [
        (UInt32(kVK_ANSI_Semicolon), ";"),
        (UInt32(kVK_ANSI_Backslash), "\\"),
        (UInt32(kVK_LeftArrow), "Left"),
        (UInt32(kVK_PageDown), "Page Down"),
        (UInt32(kVK_Escape), "Escape"),
        (UInt32(kVK_Tab), "Tab"),
        (UInt32(kVK_F20), "F20"),
        (UInt32(kVK_ANSI_KeypadPlus), "Keypad Plus"),
        (200, "Key 200"),
    ]
    for (keyCode, keyName) in syntheticKeys {
        let hotkey = try AudioHotkey(keyCode: keyCode, modifiers: UInt32(optionKey))
        try expect(hotkey.keycaps == ["⌥", keyName], "Recorded keys need readable labels.")
        let typed = try AudioHotkey(hotkey.configText)
        try expect(typed == hotkey, "Formatted shortcut must parse as the same chord.")
        let encoded = try encoder.encode(hotkey)
        let values = try JSONSerialization.jsonObject(with: encoded) as? [String: UInt32]
        try expect(values == ["keyCode": keyCode, "modifiers": UInt32(optionKey)],
                   "Persist only the virtual key code and modifier flags.")
        let decoded = try decoder.decode(AudioHotkey.self, from: encoded)
        try expect(decoded == hotkey, "Persisted shortcut must decode as the same chord.")
    }

    for text in ["Escape", "Ctrl+Ctrl+A", "Command+", "Option+Unknown"] {
        try expect((try? AudioHotkey(text)) == nil, "Invalid shortcut text must be rejected.")
    }
    let invalidChords = [
        (UInt32(kVK_ANSI_A), 0),
        (UInt32(kVK_ANSI_A), UInt32(cmdKey) | 1),
        (UInt32(kVK_Shift), UInt32(controlKey)),
        (UInt32(UInt16.max), UInt32(cmdKey)),
        (UInt32(UInt16.max) + 1, UInt32(cmdKey)),
    ]
    for (keyCode, modifiers) in invalidChords {
        try expect((try? AudioHotkey(keyCode: keyCode, modifiers: modifiers)) == nil,
                   "Invalid raw chord must be rejected.")
        let encoded = try encoder.encode(["keyCode": keyCode, "modifiers": modifiers])
        try expect((try? decoder.decode(AudioHotkey.self, from: encoded)) == nil,
                   "Decoding must enforce the same key and modifier rules.")
    }
}
