import Foundation

@main
enum TestRunner {
    static func main() {
        do {
            try runAudioOutputTests()
            try runHotkeyTests()
            try testDeviceBindings()
            print("Audio Snap tests passed")
        } catch {
            fputs("Audio Snap tests failed: \(error)\n", stderr)
            exit(EXIT_FAILURE)
        }
    }
}
