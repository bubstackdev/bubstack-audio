import CoreMIDI
import Foundation

/// Owns a CoreMIDI client and output port for sending raw MIDI bytes
/// (transport panic, setup messages, or app-scheduled events) to a destination.
public final class MIDIExternalOutput {
    private var client: MIDIClientRef = 0
    private var port: MIDIPortRef = 0

    /// - Parameters:
    ///   - clientName: shown by CoreMIDI-aware tools, e.g. "MIDI Me playback".
    ///   - portName: e.g. "MIDI Me transport".
    public init(clientName: String, portName: String) throws {
        let created = MIDIClientCreateWithBlock(clientName as CFString, &client, nil)
        guard created == noErr else { throw MIDIOutputError.status(created) }
        let opened = MIDIOutputPortCreate(client, portName as CFString, &port)
        guard opened == noErr else {
            MIDIClientDispose(client); client = 0
            throw MIDIOutputError.status(opened)
        }
    }

    deinit {
        if port != 0 { MIDIPortDispose(port) }
        if client != 0 { MIDIClientDispose(client) }
    }

    /// Sends `bytes` as one packet, timestamped "now". Empty or oversized input is ignored.
    public func send(_ bytes: [UInt8], to destination: MIDIEndpointRef) throws {
        guard !bytes.isEmpty, bytes.count <= Int(UInt16.max) else { return }
        let capacity = MemoryLayout<MIDIPacketList>.size + bytes.count + 16
        let raw = UnsafeMutableRawPointer.allocate(byteCount: capacity, alignment: MemoryLayout<MIDIPacketList>.alignment)
        defer { raw.deallocate() }
        let list = raw.bindMemory(to: MIDIPacketList.self, capacity: 1)
        let packet = MIDIPacketListInit(list)
        _ = bytes.withUnsafeBufferPointer {
            MIDIPacketListAdd(list, capacity, packet, 0, $0.count, $0.baseAddress!)
        }
        let status = MIDISend(port, destination, list)
        guard status == noErr else { throw MIDIOutputError.status(status) }
    }
}

public enum MIDIOutputError: LocalizedError {
    case status(OSStatus)
    public var errorDescription: String? {
        switch self { case .status(let code): "The MIDI output is unavailable (\(code)). Select another output or Internal sounds." }
    }
}
