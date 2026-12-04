import Carbon
import Foundation

struct AudioHotkey: Hashable, Codable {
    private struct Modifier {
        let name: String
        let symbol: String
        let flag: UInt32
        let aliases: [String]
    }

    private static let knownModifiers = [
        Modifier(name: "Control", symbol: "⌃", flag: UInt32(controlKey), aliases: ["ctrl"]),
        Modifier(name: "Option", symbol: "⌥", flag: UInt32(optionKey), aliases: ["alt"]),
        Modifier(name: "Shift", symbol: "⇧", flag: UInt32(shiftKey), aliases: []),
        Modifier(name: "Command", symbol: "⌘", flag: UInt32(cmdKey), aliases: ["cmd"]),
    ]

    private static let supportedModifiers = UInt32(controlKey | optionKey | shiftKey | cmdKey)
    private static let modifierKeys = Set([
        kVK_Command, kVK_RightCommand, kVK_Control, kVK_RightControl, kVK_Option, kVK_RightOption,
        kVK_Shift, kVK_RightShift, kVK_CapsLock, kVK_Function
    ].map(UInt32.init))

    // Printable labels refer to the physical ANSI positions, independent of input source.
    private static let keyCodes: [String: Int] = [
        "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D,
        "E": kVK_ANSI_E, "F": kVK_ANSI_F, "G": kVK_ANSI_G, "H": kVK_ANSI_H,
        "I": kVK_ANSI_I, "J": kVK_ANSI_J, "K": kVK_ANSI_K, "L": kVK_ANSI_L,
        "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O, "P": kVK_ANSI_P,
        "Q": kVK_ANSI_Q, "R": kVK_ANSI_R, "S": kVK_ANSI_S, "T": kVK_ANSI_T,
        "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X,
        "Y": kVK_ANSI_Y, "Z": kVK_ANSI_Z,
        "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3,
        "4": kVK_ANSI_4, "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7,
        "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "F1": kVK_F1, "F2": kVK_F2, "F3": kVK_F3, "F4": kVK_F4, "F5": kVK_F5,
        "F6": kVK_F6, "F7": kVK_F7, "F8": kVK_F8, "F9": kVK_F9, "F10": kVK_F10,
        "F11": kVK_F11, "F12": kVK_F12, "F13": kVK_F13, "F14": kVK_F14, "F15": kVK_F15,
        "F16": kVK_F16, "F17": kVK_F17, "F18": kVK_F18, "F19": kVK_F19, "F20": kVK_F20,
        "-": kVK_ANSI_Minus, "=": kVK_ANSI_Equal, "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket,
        "\\": kVK_ANSI_Backslash, ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote, "`": kVK_ANSI_Grave,
        ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period, "/": kVK_ANSI_Slash, "§": kVK_ISO_Section,
        "¥": kVK_JIS_Yen, "_": kVK_JIS_Underscore, "Eisu": kVK_JIS_Eisu, "Kana": kVK_JIS_Kana,
        "Return": kVK_Return, "Tab": kVK_Tab, "Space": kVK_Space, "Escape": kVK_Escape,
        "Delete": kVK_Delete, "Forward Delete": kVK_ForwardDelete, "Help": kVK_Help,
        "Left": kVK_LeftArrow, "Right": kVK_RightArrow, "Up": kVK_UpArrow, "Down": kVK_DownArrow,
        "Home": kVK_Home, "End": kVK_End, "Page Up": kVK_PageUp, "Page Down": kVK_PageDown,
        "Keypad 0": kVK_ANSI_Keypad0, "Keypad 1": kVK_ANSI_Keypad1, "Keypad 2": kVK_ANSI_Keypad2,
        "Keypad 3": kVK_ANSI_Keypad3, "Keypad 4": kVK_ANSI_Keypad4, "Keypad 5": kVK_ANSI_Keypad5,
        "Keypad 6": kVK_ANSI_Keypad6, "Keypad 7": kVK_ANSI_Keypad7, "Keypad 8": kVK_ANSI_Keypad8,
        "Keypad 9": kVK_ANSI_Keypad9, "Keypad Decimal": kVK_ANSI_KeypadDecimal, "Keypad Comma": kVK_JIS_KeypadComma,
        "Keypad Plus": kVK_ANSI_KeypadPlus, "Keypad Minus": kVK_ANSI_KeypadMinus,
        "Keypad Divide": kVK_ANSI_KeypadDivide, "Keypad Multiply": kVK_ANSI_KeypadMultiply,
        "Keypad Equals": kVK_ANSI_KeypadEquals, "Keypad Clear": kVK_ANSI_KeypadClear, "Keypad Enter": kVK_ANSI_KeypadEnter,
    ]
    private static let keyNames = Dictionary(uniqueKeysWithValues: keyCodes.map { (UInt32($0.value), $0.key) })

    let keyCode: UInt32
    let modifiers: UInt32

    init(_ text: String) throws {
        let parts = text.split(separator: "+", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard
            parts.count > 1,
            let keyName = parts.last,
            let keyCode = Self.keyCode(named: keyName)
        else {
            throw AudioHotkeyError.invalidFormat
        }

        var flags: UInt32 = 0
        for part in parts.dropLast() {
            let name = part.lowercased()
            guard let modifier = Self.knownModifiers.first(where: {
                $0.name.lowercased() == name || $0.aliases.contains(name)
            }), flags & modifier.flag == 0 else {
                throw AudioHotkeyError.invalidFormat
            }
            flags |= modifier.flag
        }
        try self.init(keyCode: keyCode, modifiers: flags)
    }

    init(keyCode: UInt32, modifiers: UInt32) throws {
        guard
            keyCode < UInt32(UInt16.max),
            !Self.modifierKeys.contains(keyCode),
            modifiers != 0,
            modifiers & ~Self.supportedModifiers == 0
        else {
            throw AudioHotkeyError.invalidFormat
        }
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    private enum CodingKeys: String, CodingKey {
        case keyCode, modifiers
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(keyCode: values.decode(UInt32.self, forKey: .keyCode),
                      modifiers: values.decode(UInt32.self, forKey: .modifiers))
    }

    var keycaps: [String] {
        activeModifiers.map(\.symbol) + [keyName]
    }

    var displayText: String {
        keycaps.joined()
    }

    var configText: String {
        (activeModifiers.map(\.name) + [keyName]).joined(separator: "+")
    }

    private var activeModifiers: [Modifier] {
        Self.knownModifiers.filter { modifiers & $0.flag != 0 }
    }

    private var keyName: String {
        Self.keyNames[keyCode] ?? "Key \(keyCode)"
    }

    private static func keyCode(named name: String) -> UInt32? {
        if let key = keyCodes.first(where: { $0.key.caseInsensitiveCompare(name) == .orderedSame }) {
            return UInt32(key.value)
        }
        guard name.lowercased().hasPrefix("key ") else { return nil }
        return UInt32(name.dropFirst(4))
    }
}

enum AudioHotkeyError: LocalizedError {
    case invalidFormat
    case occupied(String)
    case registrationFailed(String, OSStatus)
    case setupFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .invalidFormat:
            return "Use a key with Control, Option, Shift, or Command, such as Command+Left."
        case let .occupied(shortcut):
            return "\(shortcut) is already in use. Release it in the other app or choose a different shortcut."
        case let .registrationFailed(shortcut, status):
            return "macOS could not register \(shortcut) (error \(status))."
        case let .setupFailed(status):
            return "macOS could not start listening for shortcuts (error \(status))."
        }
    }
}

// Use the registry on the main thread. The app event target delivers the callbacks there.
final class AudioHotkeyRegistry {
    private struct Registration {
        let id: UInt32
        let reference: EventHotKeyRef
        let action: () -> Void
    }

    private static let signature: UInt32 = 0x4153484B // ASHK
    private var handler: EventHandlerRef?
    private var registrations: [AudioHotkey: Registration] = [:]
    private var pressedIDs: Set<UInt32> = []
    private var nextID: UInt32 = 1

    init() throws {
        let eventTypes = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                let registry = Unmanaged<AudioHotkeyRegistry>.fromOpaque(context).takeUnretainedValue()
                return registry.handle(event)
            },
            eventTypes.count,
            eventTypes,
            Unmanaged.passUnretained(self).toOpaque(),
            &handler
        )
        guard status == noErr else { throw AudioHotkeyError.setupFailed(status) }
    }

    deinit {
        for registration in registrations.values {
            UnregisterEventHotKey(registration.reference)
        }
        if let handler {
            RemoveEventHandler(handler)
        }
    }

    func register(_ hotkey: AudioHotkey, action: @escaping () -> Void) throws {
        guard registrations[hotkey] == nil else {
            throw AudioHotkeyError.occupied(hotkey.displayText)
        }
        let id = nextID
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            hotkey.keyCode,
            hotkey.modifiers,
            EventHotKeyID(signature: Self.signature, id: id),
            GetApplicationEventTarget(),
            OptionBits(kEventHotKeyExclusive),
            &reference
        )
        if status == eventHotKeyExistsErr {
            throw AudioHotkeyError.occupied(hotkey.displayText)
        }
        guard status == noErr, let reference else {
            throw AudioHotkeyError.registrationFailed(hotkey.displayText, status)
        }
        nextID &+= 1
        registrations[hotkey] = Registration(id: id, reference: reference, action: action)
    }

    func unregister(_ hotkey: AudioHotkey) {
        if let registration = registrations.removeValue(forKey: hotkey) {
            UnregisterEventHotKey(registration.reference)
            pressedIDs.remove(registration.id)
        }
    }

    private func handle(_ event: EventRef) -> OSStatus {
        var identifier = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &identifier
        )
        guard
            status == noErr,
            identifier.signature == Self.signature,
            let registration = registrations.values.first(where: { $0.id == identifier.id })
        else { return OSStatus(eventNotHandledErr) }
        if GetEventKind(event) == UInt32(kEventHotKeyReleased) {
            pressedIDs.remove(identifier.id)
        } else if pressedIDs.insert(identifier.id).inserted {
            registration.action()
        }
        return noErr
    }
}
