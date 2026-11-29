import Foundation

public enum SoundBankValidationError: LocalizedError, Equatable {
    /// The file is not a structurally valid SoundFont 2 (`sfbk`) or DLS RIFF container.
    case malformed

    public var errorDescription: String? {
        switch self {
        case .malformed: "This file is not a valid General MIDI .sf2 or .dls soundbank."
        }
    }
}

/// Rejects malformed RIFF containers before they reach Audio Units, whose
/// invalid-bank behavior is not guaranteed to be a recoverable OSStatus.
/// Checks the container, chunk bounds, the SoundFont preset/instrument tables
/// and their indices, and sample ranges. It does not judge sound quality.
public enum SoundBankValidator {
    /// Throws `SoundBankValidationError.malformed` for a bad bank, or the
    /// underlying error if the file cannot be read.
    public static func validate(_ url: URL) throws {
        try validate(Data(contentsOf: url, options: .mappedIfSafe))
    }

    public static func validate(_ data: Data) throws {
        // Offsets below assume a zero-based buffer; only slices need a copy.
        let data = data.startIndex == 0 ? data : Data(data)
        guard data.count >= 12, tag(data, 0) == "RIFF", Int(u32(data, 4)) + 8 == data.count else { throw invalid }
        let kind = tag(data, 8)
        guard kind == "sfbk" || kind == "DLS " else { throw invalid }
        var chunks: [String: Range<Int>] = [:]
        func inspect(_ range: Range<Int>, parent: String) throws {
            var offset = range.lowerBound
            while offset < range.upperBound {
                guard offset + 8 <= range.upperBound else { throw invalid }
                let type = tag(data, offset)
                let size = Int(u32(data, offset + 4))
                let end = offset + 8 + size
                guard end >= offset, end + size % 2 <= range.upperBound else { throw invalid }
                let contents = (offset + 8)..<end
                if type == "LIST" {
                    guard size >= 4 else { throw invalid }
                    try inspect((offset + 12)..<end, parent: tag(data, offset + 8))
                } else {
                    chunks[parent + "/" + type] = contents
                }
                offset = end + size % 2
            }
        }
        try inspect(12..<data.count, parent: kind)
        guard kind == "sfbk" else {
            guard chunks["DLS /colh"] != nil, chunks["wvpl/data"] != nil || chunks["wave/data"] != nil else { throw invalid }
            return
        }
        guard let samples = chunks["sdta/smpl"], samples.count > 0, samples.count % 2 == 0 else { throw invalid }
        let sizes = ["phdr": 38, "pbag": 4, "pmod": 10, "pgen": 4, "inst": 22,
                     "ibag": 4, "imod": 10, "igen": 4, "shdr": 46]
        for (name, size) in sizes {
            guard let table = chunks["pdta/" + name], table.count >= size, table.count % size == 0 else { throw invalid }
        }
        func indexCheck(_ source: String, stride: Int, field: Int, target: String, targetStride: Int) throws {
            let table = chunks["pdta/" + source]!
            let targetCount = chunks["pdta/" + target]!.count / targetStride
            var previous = 0
            for row in Swift.stride(from: table.lowerBound, to: table.upperBound, by: stride) {
                let value = Int(u16(data, row + field))
                guard value >= previous, value < targetCount else { throw invalid }
                previous = value
            }
        }
        try indexCheck("phdr", stride: 38, field: 24, target: "pbag", targetStride: 4)
        try indexCheck("pbag", stride: 4, field: 0, target: "pgen", targetStride: 4)
        try indexCheck("pbag", stride: 4, field: 2, target: "pmod", targetStride: 10)
        try indexCheck("inst", stride: 22, field: 20, target: "ibag", targetStride: 4)
        try indexCheck("ibag", stride: 4, field: 0, target: "igen", targetStride: 4)
        try indexCheck("ibag", stride: 4, field: 2, target: "imod", targetStride: 10)
        let headers = chunks["pdta/shdr"]!
        for row in stride(from: headers.lowerBound, to: headers.upperBound - 46, by: 46) {
            let start = Int(u32(data, row + 20)), end = Int(u32(data, row + 24))
            let loopStart = Int(u32(data, row + 28)), loopEnd = Int(u32(data, row + 32))
            guard start <= end, end <= samples.count / 2,
                  loopStart >= start, loopStart <= end, loopEnd >= loopStart, loopEnd <= end else { throw invalid }
        }
    }

    private static var invalid: SoundBankValidationError { .malformed }
    private static func tag(_ data: Data, _ offset: Int) -> String { String(decoding: data[offset..<(offset + 4)], as: UTF8.self) }
    private static func u16(_ data: Data, _ offset: Int) -> UInt16 { UInt16(data[offset]) | UInt16(data[offset + 1]) << 8 }
    private static func u32(_ data: Data, _ offset: Int) -> UInt32 {
        UInt32(data[offset]) | UInt32(data[offset + 1]) << 8 | UInt32(data[offset + 2]) << 16 | UInt32(data[offset + 3]) << 24
    }
}
