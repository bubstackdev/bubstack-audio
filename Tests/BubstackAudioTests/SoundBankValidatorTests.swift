import Foundation
import Testing
@testable import BubstackAudio

/// Builds small RIFF soundbanks in memory so the validator can be tested
/// without the 148 MB FluidR3 bank.
private enum RIFF {
    static func le32(_ value: Int) -> [UInt8] { (0..<4).map { UInt8((value >> ($0 * 8)) & 0xFF) } }
    static func le16(_ value: Int) -> [UInt8] { (0..<2).map { UInt8((value >> ($0 * 8)) & 0xFF) } }
    static func chunk(_ type: String, _ body: [UInt8]) -> [UInt8] {
        Array(type.utf8) + le32(body.count) + body + (body.count % 2 == 1 ? [0] : [])
    }
    static func list(_ type: String, _ children: [[UInt8]]) -> [UInt8] {
        chunk("LIST", Array(type.utf8) + children.flatMap { $0 })
    }
    static func riff(_ form: String, _ children: [[UInt8]]) -> Data {
        let body = Array(form.utf8) + children.flatMap { $0 }
        return Data(Array("RIFF".utf8) + le32(body.count) + body)
    }

    /// One preset, one instrument, one 10-frame sample, plus the required terminal records.
    static func soundFont(sampleEnd: Int = 10, presetBagIndex: Int = 0) -> Data {
        func row(_ size: Int, _ fields: [(offset: Int, bytes: [UInt8])]) -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: size)
            for field in fields { bytes.replaceSubrange(field.offset..<(field.offset + field.bytes.count), with: field.bytes) }
            return bytes
        }
        let phdr = row(38, [(24, le16(presetBagIndex))]) + row(38, [(24, le16(1))])
        let pbag = row(4, [(0, le16(0)), (2, le16(0))]) + row(4, [(0, le16(1)), (2, le16(1))])
        let inst = row(22, [(20, le16(0))]) + row(22, [(20, le16(1))])
        let ibag = row(4, [(0, le16(0)), (2, le16(0))]) + row(4, [(0, le16(1)), (2, le16(1))])
        let shdr = row(46, [(20, le32(0)), (24, le32(sampleEnd)), (28, le32(0)), (32, le32(sampleEnd))]) + row(46, [])
        return riff("sfbk", [
            list("INFO", [chunk("ifil", le16(2) + le16(1))]),
            list("sdta", [chunk("smpl", [UInt8](repeating: 0, count: 20))]),
            list("pdta", [
                chunk("phdr", phdr), chunk("pbag", pbag), chunk("pmod", [UInt8](repeating: 0, count: 20)),
                chunk("pgen", [UInt8](repeating: 0, count: 8)), chunk("inst", inst), chunk("ibag", ibag),
                chunk("imod", [UInt8](repeating: 0, count: 20)), chunk("igen", [UInt8](repeating: 0, count: 8)),
                chunk("shdr", shdr)
            ])
        ])
    }
}

@Suite struct SoundBankValidatorTests {
    @Test func acceptsMinimalSoundFont() throws {
        try SoundBankValidator.validate(RIFF.soundFont())
    }

    @Test func acceptsMinimalDLS() throws {
        try SoundBankValidator.validate(RIFF.riff("DLS ", [
            RIFF.chunk("colh", RIFF.le32(0)),
            RIFF.list("wvpl", [RIFF.chunk("data", [0, 0])])
        ]))
    }

    static let malformed: [(String, Data)] = {
        let header: [UInt8] = Array("RIFF".utf8)
        let form: [UInt8] = Array("sfbk".utf8)
        var cases: [(String, Data)] = []
        cases.append(("random", Data("invalid".utf8)))
        cases.append(("truncated", Data(header + [100, 0, 0, 0] + form)))
        cases.append(("empty", Data(header + [4, 0, 0, 0] + form)))
        cases.append(("wrong form", RIFF.riff("WAVE", [RIFF.chunk("fmt ", [0, 0])])))
        cases.append(("DLS without waves", RIFF.riff("DLS ", [RIFF.chunk("colh", RIFF.le32(0))])))
        cases.append(("sample past end", RIFF.soundFont(sampleEnd: 11)))
        cases.append(("preset bag out of range", RIFF.soundFont(presetBagIndex: 5)))
        return cases
    }()

    @Test(arguments: malformed)
    func rejectsMalformed(_ name: String, _ data: Data) {
        #expect(throws: SoundBankValidationError.malformed, "\(name)") { try SoundBankValidator.validate(data) }
    }

    @Test func rejectsChunkOverrunningContainer() {
        var bytes = [UInt8](RIFF.soundFont())
        // Make the first LIST claim more bytes than the file holds.
        bytes.replaceSubrange(16..<20, with: RIFF.le32(10_000))
        #expect(throws: SoundBankValidationError.malformed) { try SoundBankValidator.validate(Data(bytes)) }
    }

    @Test func acceptsSlicedData() throws {
        let padded = Data([1, 2, 3]) + RIFF.soundFont()
        try SoundBankValidator.validate(padded[3...])
    }

    @Test func readsFromURLAndPassesThroughReadErrors() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("bubstack-audio-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("bank.sf2")
        try RIFF.soundFont().write(to: url)
        try SoundBankValidator.validate(url)
        #expect(throws: CocoaError.self) { try SoundBankValidator.validate(directory.appendingPathComponent("missing.sf2")) }
    }
}
