import CoreAudio

func runAudioOutputTests() throws {
    let uid = "synthetic.playback"
    let other = "synthetic.other"
    let target = AudioOutputs.SelectionTarget(id: 17, uid: uid, isSelectable: true)

    let unplugged = AudioOutputFixture(readbacks: [uid])
    try unplugged.expect(.unavailable, uid: uid)
    try expectAudioOutput(unplugged.writes.isEmpty, "An unplugged output received a write")

    let stale = AudioOutputFixture(target: .init(id: 17, uid: other, isSelectable: true))
    try stale.expect(.unavailable, uid: uid)
    try expectAudioOutput(stale.writes.isEmpty, "A stale hardware object received a write")

    let alreadySelected = AudioOutputFixture(target: target, readbacks: [uid])
    let existingOutcome = try alreadySelected.select(uid)
    try expectAudioOutput(existingOutcome == .alreadySelected, "The selected output was not recognized")
    try expectAudioOutput(alreadySelected.writes.isEmpty, "The selected output received an unnecessary write")

    let cannotSelect = AudioOutputFixture(target: .init(id: 17, uid: uid, isSelectable: false))
    try cannotSelect.expect(.notSelectable, uid: uid)
    try expectAudioOutput(cannotSelect.writes.isEmpty, "An unsupported output received a write")

    let delayed = AudioOutputFixture(target: target, readbacks: [other, other, uid])
    let delayedOutcome = try delayed.select(uid)
    try expectAudioOutput(delayedOutcome == .switched, "A confirmed switch did not report success")
    try expectAudioOutput(delayed.writes == [target.id] && delayed.pauses == 1,
                          "Readback should wait without writing playback again")

    let unconfirmed = AudioOutputFixture(target: target, readbacks: [other])
    try unconfirmed.expect(.unconfirmed, uid: uid)
    try expectAudioOutput(unconfirmed.writes == [target.id] && unconfirmed.pauses == 14,
                          "Confirmation exceeded the expected retry policy")

    let rejected = AudioOutputFixture(target: target, setStatus: kAudioHardwareIllegalOperationError)
    try rejected.expect(.switchFailed(kAudioHardwareIllegalOperationError), uid: uid)
    try expectAudioOutput(rejected.writes == [target.id] && rejected.pauses == 0,
                          "A refused write should stop immediately")

    let unpluggedWhileSelecting = AudioOutputFixture(target: target, setStatus: kAudioHardwareBadDeviceError)
    unpluggedWhileSelecting.disappearsOnWrite = true
    try unpluggedWhileSelecting.expect(.unavailable, uid: uid)
    try expectAudioOutput(unpluggedWhileSelecting.writes == [target.id],
                          "An output disappearing during selection triggered a fallback write")

    let reconnected = AudioOutputFixture(target: .init(id: 43, uid: uid, isSelectable: true), readbacks: [other, uid])
    let reconnectedOutcome = try reconnected.select(uid)
    try expectAudioOutput(reconnectedOutcome == .switched && reconnected.writes == [43],
                          "A reconnected output should use its current hardware object")
}

private struct AudioOutputTestFailure: Error, CustomStringConvertible {
    let description: String
}

private func expectAudioOutput(_ condition: Bool, _ message: String) throws {
    guard condition else { throw AudioOutputTestFailure(description: message) }
}

private final class AudioOutputFixture {
    private var target: AudioOutputs.SelectionTarget?
    private var readbacks: [String]
    private let setStatus: OSStatus
    private(set) var writes: [AudioDeviceID] = []
    private(set) var pauses = 0
    var disappearsOnWrite = false

    init(target: AudioOutputs.SelectionTarget? = nil, readbacks: [String] = [], setStatus: OSStatus = noErr) {
        self.target = target
        self.readbacks = readbacks
        self.setStatus = setStatus
    }

    func select(_ uid: String) throws -> AudioOutputs.SelectionOutcome {
        let io = AudioOutputs.SelectionIO(
            resolve: { _ in self.target },
            currentUID: {
                self.readbacks.count > 1 ? self.readbacks.removeFirst() : self.readbacks.first
            },
            setDefault: { id in
                self.writes.append(id)
                if self.disappearsOnWrite { self.target = nil }
                return self.setStatus
            }
        )
        return try AudioOutputs.select(uid: uid, using: io) { pauses += 1 }
    }

    func expect(_ expectedError: AudioOutputs.SelectionError, uid: String) throws {
        do {
            _ = try select(uid)
        } catch let error as AudioOutputs.SelectionError where error == expectedError {
            return
        }
        throw AudioOutputTestFailure(description: "Expected \(expectedError)")
    }
}
