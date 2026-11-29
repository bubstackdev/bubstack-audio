import Combine
import CoreMIDI
import Foundation

public struct MIDIOutputDestination: Identifiable, Equatable, Sendable {
    public let id: MIDIEndpointRef
    public let name: String
    public init(id: MIDIEndpointRef, name: String) {
        self.id = id
        self.name = name
    }
}

/// The playback object whose external destination `MIDIOutputDiscovery` watches.
@MainActor
public protocol MIDIExternalDestinationOwner: AnyObject {
    var externalDestination: MIDIEndpointRef? { get }
    /// Called with `nil` when the current destination disappears.
    func setExternalDestination(_ endpoint: MIDIEndpointRef?) throws
}

/// Enumerates only system MIDI destinations. No discovery service or network
/// permission is created by the app; CoreMIDI owns available device endpoints.
/// When the owner's destination disappears, switches the owner back to its
/// built-in synthesizer and reports it in `error`.
@MainActor
public final class MIDIOutputDiscovery: ObservableObject {
    @Published public private(set) var destinations: [MIDIOutputDestination] = []
    @Published public private(set) var error: String?
    private var client: MIDIClientRef = 0
    private weak var owner: (any MIDIExternalDestinationOwner)?

    public init(clientName: String, owner: any MIDIExternalDestinationOwner) {
        self.owner = owner
        let status = MIDIClientCreateWithBlock(clientName as CFString, &client) { @Sendable [weak self] _ in
            Task { @MainActor [weak self] in self?.refresh() }
        }
        if status != noErr { error = "MIDI devices could not be enumerated (\(status))." }
        refresh()
    }

    public func refresh() {
        destinations = (0..<MIDIGetNumberOfDestinations()).compactMap { index in
            let endpoint = MIDIGetDestination(index)
            guard endpoint != 0 else { return nil }
            var name: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(endpoint, kMIDIPropertyDisplayName, &name)
            return MIDIOutputDestination(id: endpoint, name: name?.takeRetainedValue() as String? ?? "MIDI output \(index + 1)")
        }
        if let owner, let endpoint = owner.externalDestination,
           !destinations.contains(where: { $0.id == endpoint }) {
            do {
                try owner.setExternalDestination(nil)
                error = "MIDI output disconnected. Switched to the built-in synthesizer."
            } catch { self.error = error.localizedDescription }
        }
    }

    deinit { if client != 0 { MIDIClientDispose(client) } }
}
