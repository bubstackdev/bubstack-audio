# BubstackAudio

Shared Swift package for Bubstack's MIDI apps (MIDI Me, drumux). Swift 6, macOS 14 / iOS 17.

| Piece | What it does |
| --- | --- |
| `SoundBankValidator` | Rejects malformed SoundFont 2 / DLS files before they reach an Audio Unit (whose behavior on a bad bank isn't guaranteed to be a recoverable error). |
| `MIDIExternalOutput` | CoreMIDI client + output port; sends raw MIDI bytes to a destination. |
| `MIDIOutputDiscovery` | `ObservableObject` list of system MIDI destinations. Falls the owner back to its built-in synth when its destination disappears. |
| `Soundbanks/FluidR3/` | License, README and provenance for the bundled FluidR3 GM bank (MIT). Ship them with the bank. |
| `Scripts/fetch-fluidr3.sh <dir>` | Downloads the pinned FluidR3 GM release into an app's resources and verifies its SHA256. |

## Commands

The Command Line Tools toolchain lacks the Swift Testing macro plugin, so use Xcode's:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

The MIDI output test creates a virtual CoreMIDI destination; it needs a session that can reach the MIDI server.

## Rules

- No app-specific UI copy or app names in here: callers pass CoreMIDI client/port names.
- Changes must keep MIDI Me's checks passing (`sh Scripts/check.sh` and its UI tests in midi-me).

## License

MIT, see `LICENSE`. The FluidR3 GM soundbank has its own MIT license in `Soundbanks/FluidR3/`.
