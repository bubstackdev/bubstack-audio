import CoreMIDI
import Foundation
import Testing
@testable import BubstackAudio

@Suite struct MIDIExternalOutputTests {
    @Test func sendsBytesToVirtualDestination() async throws {
        var client: MIDIClientRef = 0
        try #require(MIDIClientCreateWithBlock("BubstackAudio test receiver" as CFString, &client, nil) == noErr)
        defer { MIDIClientDispose(client) }
        let received = Received()
        var destination: MIDIEndpointRef = 0
        let status = MIDIDestinationCreateWithProtocol(client, "BubstackAudio test in" as CFString, ._1_0, &destination) { list, _ in
            for packet in list.unsafeSequence() {
                for word in packet.words() { received.append(word) }
            }
        }
        try #require(status == noErr)
        defer { MIDIEndpointDispose(destination) }

        let output = try MIDIExternalOutput(clientName: "BubstackAudio test", portName: "BubstackAudio test out")
        try output.send([0x99, 36, 100], to: destination) // Note on, channel 10, kick drum.
        try output.send([], to: destination) // Ignored.

        for _ in 0..<100 where received.words.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        // UMP MIDI 1.0 channel voice message: type 2, group 0, then the three status/data bytes.
        #expect(received.words == [0x2099_2464])
    }
}

private final class Received: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [UInt32] = []
    var words: [UInt32] { lock.withLock { storage } }
    func append(_ word: UInt32) { lock.withLock { storage.append(word) } }
}
