import Foundation
import IOBluetooth

enum BluetoothAudio {
    /// A successful result confirms the Bluetooth connection. macOS manages audio routing separately.
    enum ConnectionOutcome {
        case alreadyConnected
        case connected
    }

    struct Device {
        let id: String
        let name: String
        let isConnected: Bool
        let isAudioOutput: Bool
    }

    private enum ConnectionError: LocalizedError {
        case noLongerPaired
        case connectionFailed(IOReturn)

        var errorDescription: String? {
            switch self {
            case .noLongerPaired:
                return "The paired Bluetooth device is unavailable."
            case let .connectionFailed(status):
                return "Could not connect. Make sure Bluetooth is on and the device is nearby (\(status))."
            }
        }
    }

    private static let queue = DispatchQueue(label: "app.local.bluetoothshortcuts.bluetooth", qos: .userInitiated)

    static func connect(id: String, completion: @escaping (Result<ConnectionOutcome, Error>) -> Void) {
        queue.async {
            let result = Result { try connectDevice(id: id) }
            DispatchQueue.main.async { completion(result) }
        }
    }

    /// Waits for the playback endpoint macOS publishes for a paired device. A device that just
    /// connected usually needs a moment before its audio output appears.
    static func waitForPlaybackOutput(id: String, timeout: TimeInterval, completion: @escaping (String?) -> Void) {
        queue.async {
            let deadline = Date().addingTimeInterval(timeout)
            var uid = playbackOutputUID(id: id)
            while uid == nil, Date() < deadline {
                Thread.sleep(forTimeInterval: 0.25)
                uid = playbackOutputUID(id: id)
            }
            DispatchQueue.main.async { completion(uid) }
        }
    }

    private static func playbackOutputUID(id: String) -> String? {
        guard let normalizedID = normalizedAddress(id) else { return nil }
        return AudioOutputs.bluetoothOutputSnapshot().first { outputMatchesAddress($0, id: normalizedID) }?.uid
    }

    /// Whether a Core Audio playback device belongs to the paired device with this address.
    static func output(_ output: AudioOutputs.Device, belongsTo id: String) -> Bool {
        guard let normalizedID = normalizedAddress(id) else { return false }
        return outputMatchesAddress(output, id: normalizedID)
    }

    static func loadDevices(completion: @escaping ([Device]) -> Void) {
        queue.async {
            let devices = pairedDevices()
            DispatchQueue.main.async { completion(devices) }
        }
    }

    private static func pairedDevices() -> [Device] {
        let outputs = AudioOutputs.bluetoothOutputSnapshot()
        return pairedBluetoothDevices().compactMap { device -> Device? in
            guard let id = device.addressString.flatMap(normalizedAddress) else { return nil }
            let matchingOutputs = outputs.filter { outputMatchesAddress($0, id: id) }
            guard !matchingOutputs.isEmpty ||
                    device.deviceClassMajor == UInt32(kBluetoothDeviceClassMajorAudio) ||
                    device.serviceClassMajor & UInt32(kBluetoothServiceClassMajorAudio) != 0 else {
                return nil
            }
            return Device(
                id: id,
                name: device.name ?? matchingOutputs.first?.name ?? "Bluetooth Device",
                isConnected: !matchingOutputs.isEmpty || device.isConnected(),
                isAudioOutput: matchingOutputs.contains { $0.isDefault }
            )
        }.sorted { left, right in
            let order = left.name.localizedStandardCompare(right.name)
            return order == .orderedSame ? left.id < right.id : order == .orderedAscending
        }
    }

    private static func connectDevice(id: String) throws -> ConnectionOutcome {
        guard let normalizedID = normalizedAddress(id),
              let device = pairedBluetoothDevices().first(where: {
                  $0.addressString.flatMap(normalizedAddress) == normalizedID
              }) else { throw ConnectionError.noLongerPaired }
        if device.isConnected() { return .alreadyConnected }

        // Multipoint devices can publish a playback endpoint before the classic connection flag updates.
        if AudioOutputs.bluetoothOutputSnapshot().contains(where: { outputMatchesAddress($0, id: normalizedID) }) {
            return .alreadyConnected
        }

        let status = device.openConnection()
        guard status == kIOReturnSuccess || device.isConnected() else { throw ConnectionError.connectionFailed(status) }
        return .connected
    }

    private static func pairedBluetoothDevices() -> [IOBluetoothDevice] {
        IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
    }

    private static func normalizedAddress(_ address: String) -> String? {
        let digits = address.uppercased().filter { $0 != ":" && $0 != "-" }
        guard digits.count == 12, digits.utf8.allSatisfy({ isHexDigit($0) }) else { return nil }
        return stride(from: 0, to: 12, by: 2).map { offset in
            let first = digits.index(digits.startIndex, offsetBy: offset)
            return String(digits[first..<digits.index(first, offsetBy: 2)])
        }.joined(separator: ":")
    }

    private static func outputMatchesAddress(_ output: AudioOutputs.Device, id: String) -> Bool {
        let uid = output.uid.uppercased()
        return [id, id.replacingOccurrences(of: ":", with: "-")].contains { address in
            guard let range = uid.range(of: address) else { return false }
            let leading = range.lowerBound == uid.startIndex || !isHexDigit(uid.utf8[uid.utf8.index(before: range.lowerBound)])
            let trailing = range.upperBound == uid.endIndex || !isHexDigit(uid.utf8[range.upperBound])
            return leading && trailing
        }
    }

    private static func isHexDigit(_ byte: UInt8) -> Bool {
        (48...57).contains(byte) || (65...70).contains(byte)
    }
}
