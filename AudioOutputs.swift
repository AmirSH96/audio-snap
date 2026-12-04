import CoreAudio
import Foundation

enum AudioOutputs {
    struct Device {
        let uid: String
        let name: String
        let isDefault: Bool
        let isSelectable: Bool
        let transport: String
    }

    enum SelectionOutcome: Equatable {
        case switched
        case alreadySelected
    }

    enum SelectionError: LocalizedError, Equatable {
        case unavailable
        case notSelectable
        case switchFailed(OSStatus)
        case unconfirmed

        var errorDescription: String? {
            switch self {
            case .unavailable: return "The playback device is unavailable."
            case .notSelectable: return "macOS cannot select this device for playback."
            case .switchFailed(let status): return "macOS could not switch playback (\(status))."
            case .unconfirmed: return "macOS did not confirm the playback switch."
            }
        }
    }

    struct SelectionTarget {
        let id: AudioDeviceID
        let uid: String
        let isSelectable: Bool
    }

    struct SelectionIO {
        let resolve: (String) -> SelectionTarget?
        let currentUID: () -> String?
        let setDefault: (AudioDeviceID) -> OSStatus
    }

    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let queue = DispatchQueue(label: "app.local.bluetoothshortcuts.playback", qos: .userInitiated)

    static func load(completion: @escaping ([Device]) -> Void) {
        queue.async {
            let devices = snapshot()
            DispatchQueue.main.async { completion(devices) }
        }
    }

    static func select(uid: String, completion: @escaping (Result<SelectionOutcome, Error>) -> Void) {
        queue.async {
            let io = SelectionIO(resolve: resolve, currentUID: currentOutputUID, setDefault: setDefaultOutput)
            let result = Result { try select(uid: uid, using: io) { Thread.sleep(forTimeInterval: 0.05) } }
            DispatchQueue.main.async { completion(result) }
        }
    }

    static func observeChanges(_ handler: @escaping () -> Void) -> Observation {
        Observation(handler)
    }

    final class Observation {
        private let handler: () -> Void
        private var listener: AudioObjectPropertyListenerBlock?
        private var registered: [AudioObjectPropertySelector] = []

        fileprivate init(_ handler: @escaping () -> Void) {
            self.handler = handler
            queue.async { [weak self] in
                guard let self else { return }
                let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.handler() }
                self.listener = listener
                for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice] {
                    var address = property(selector)
                    if AudioObjectAddPropertyListenerBlock(system, &address, .main, listener) == noErr {
                        self.registered.append(selector)
                    }
                }
            }
        }

        deinit {
            guard let listener else { return }
            let selectors = registered
            queue.async {
                for selector in selectors {
                    var address = property(selector)
                    AudioObjectRemovePropertyListenerBlock(system, &address, .main, listener)
                }
            }
        }
    }

    static func select(uid: String, using io: SelectionIO, pause: () -> Void) throws -> SelectionOutcome {
        let previousUID = io.currentUID()
        guard let target = io.resolve(uid), target.id != kAudioObjectUnknown,
              target.uid.utf8.elementsEqual(uid.utf8) else { throw SelectionError.unavailable }
        if let previousUID, previousUID.utf8.elementsEqual(uid.utf8) { return .alreadySelected }
        guard target.isSelectable else { throw SelectionError.notSelectable }

        let status = io.setDefault(target.id)
        if status == noErr {
            for attempt in 0...14 {
                if let currentUID = io.currentUID(), currentUID.utf8.elementsEqual(uid.utf8) { return .switched }
                if attempt < 14 { pause() }
            }
        }

        guard let current = io.resolve(uid), current.id == target.id,
              current.uid.utf8.elementsEqual(uid.utf8) else { throw SelectionError.unavailable }
        throw status == noErr ? SelectionError.unconfirmed : SelectionError.switchFailed(status)
    }

    /// A read-only snapshot used by the Bluetooth worker to recognize existing playback endpoints.
    static func bluetoothOutputSnapshot() -> [Device] {
        snapshot { id, transport in
            (transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE) &&
                integerProperty(id, kAudioDevicePropertyDeviceIsAlive) == 1
        }
    }

    private static func snapshot(including: (AudioDeviceID, UInt32) -> Bool = { _, _ in true }) -> [Device] {
        let current = integerProperty(system, kAudioHardwarePropertyDefaultOutputDevice)
        let canSwitch = isDefaultOutputSettable()
        return deviceIDs().compactMap { id -> Device? in
            let transport = integerProperty(id, kAudioDevicePropertyTransportType) ?? kAudioDeviceTransportTypeUnknown
            guard including(id, transport), isVisiblePlayback(id),
                  let uid = stringProperty(id, kAudioDevicePropertyDeviceUID), !uid.isEmpty else { return nil }
            return Device(
                uid: uid,
                name: stringProperty(id, kAudioObjectPropertyName) ?? "Playback Device",
                isDefault: id == current,
                isSelectable: canSwitch && canSelect(id),
                transport: transportName(transport)
            )
        }.sorted { left, right in
            let order = left.name.localizedStandardCompare(right.name)
            return order == .orderedSame ? left.uid < right.uid : order == .orderedAscending
        }
    }

    private static func resolve(_ uid: String) -> SelectionTarget? {
        var qualifier = uid as CFString
        var address = property(kAudioHardwarePropertyTranslateUIDToDevice)
        var id = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout.size(ofValue: id))
        let qualifierSize = UInt32(MemoryLayout.size(ofValue: qualifier))
        let status = withUnsafePointer(to: &qualifier) { pointer in
            AudioObjectGetPropertyData(system, &address, qualifierSize, UnsafeRawPointer(pointer), &size, &id)
        }
        guard status == noErr, size == UInt32(MemoryLayout.size(ofValue: id)),
              isVisiblePlayback(id), integerProperty(id, kAudioDevicePropertyDeviceIsAlive) == 1 else { return nil }
        let isSelectable = isDefaultOutputSettable() && canSelect(id)
        guard let liveUID = stringProperty(id, kAudioDevicePropertyDeviceUID) else { return nil }
        return SelectionTarget(id: id, uid: liveUID, isSelectable: isSelectable)
    }

    private static func currentOutputUID() -> String? {
        guard let id = integerProperty(system, kAudioHardwarePropertyDefaultOutputDevice),
              id != kAudioObjectUnknown,
              let uid = stringProperty(id, kAudioDevicePropertyDeviceUID),
              integerProperty(system, kAudioHardwarePropertyDefaultOutputDevice) == id else { return nil }
        return uid
    }

    private static func setDefaultOutput(_ id: AudioDeviceID) -> OSStatus {
        var target = id
        var address = property(kAudioHardwarePropertyDefaultOutputDevice)
        return AudioObjectSetPropertyData(system, &address, 0, nil, UInt32(MemoryLayout.size(ofValue: target)), &target)
    }

    private static func isDefaultOutputSettable() -> Bool {
        var address = property(kAudioHardwarePropertyDefaultOutputDevice)
        var settable = DarwinBoolean(false)
        return AudioObjectIsPropertySettable(system, &address, &settable) == noErr && settable.boolValue
    }

    private static func canSelect(_ id: AudioDeviceID) -> Bool {
        integerProperty(id, kAudioDevicePropertyDeviceIsAlive) == 1 &&
            integerProperty(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, scope: kAudioObjectPropertyScopeOutput) == 1
    }

    private static func isVisiblePlayback(_ id: AudioDeviceID) -> Bool {
        guard id != kAudioObjectUnknown, integerProperty(id, kAudioDevicePropertyIsHidden) != 1 else { return false }
        var streams = property(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput)
        var bytes: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &bytes) == noErr &&
            bytes > 0 && Int(bytes) % MemoryLayout<AudioStreamID>.size == 0
    }

    private static func deviceIDs() -> [AudioDeviceID] {
        var address = property(kAudioHardwarePropertyDevices)
        let itemSize = MemoryLayout<AudioDeviceID>.size
        for attempt in 0...1 {
            var capacity: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &capacity) == noErr,
                  capacity > 0, capacity <= 1_048_576, Int(capacity) % itemSize == 0 else { return [] }
            var devices = Array(repeating: AudioDeviceID(kAudioObjectUnknown), count: Int(capacity) / itemSize)
            var returned = capacity
            let status = devices.withUnsafeMutableBytes { buffer -> OSStatus in
                guard let base = buffer.baseAddress else { return kAudioHardwareBadPropertySizeError }
                return AudioObjectGetPropertyData(system, &address, 0, nil, &returned, base)
            }
            if status == kAudioHardwareBadPropertySizeError && attempt == 0 { continue }
            guard status == noErr, returned <= capacity, Int(returned) % itemSize == 0 else { return [] }
            return Array(devices.prefix(Int(returned) / itemSize))
        }
        return []
    }

    private static func property(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func integerProperty(
        _ id: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> UInt32? {
        var address = property(selector, scope: scope)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout.size(ofValue: value))
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr,
              size == UInt32(MemoryLayout.size(ofValue: value)) else { return nil }
        return value
    }

    private static func stringProperty(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = property(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: value))
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr,
              size == UInt32(MemoryLayout.size(ofValue: value)) else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func transportName(_ type: UInt32) -> String {
        switch type {
        case kAudioDeviceTransportTypeBuiltIn: return "Built-in"
        case kAudioDeviceTransportTypeAggregate: return "Aggregate"
        case kAudioDeviceTransportTypeVirtual: return "Virtual"
        case kAudioDeviceTransportTypePCI: return "PCI"
        case kAudioDeviceTransportTypeUSB: return "USB"
        case kAudioDeviceTransportTypeFireWire: return "FireWire"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "Bluetooth"
        case kAudioDeviceTransportTypeHDMI: return "HDMI"
        case kAudioDeviceTransportTypeDisplayPort: return "DisplayPort"
        case kAudioDeviceTransportTypeAirPlay: return "AirPlay"
        case kAudioDeviceTransportTypeAVB: return "AVB"
        case kAudioDeviceTransportTypeThunderbolt: return "Thunderbolt"
        default: return "Audio Output"
        }
    }
}
