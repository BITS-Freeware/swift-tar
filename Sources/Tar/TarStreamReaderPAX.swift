import Foundation

/// PAX header parsing for `TarStreamReader`.
///
/// `parsePAX` reads a PAX extended or global header block and returns its
/// record map. It is a line-for-line mirror of the one-shot `parsePAX(block:)`,
/// including the GNU sparse 0.0 offset/numbytes to `GNU.sparse.map`
/// transformation and every error message; the only difference is that the
/// body is pulled from the `BufferedSource` instead of read out of a
/// `[UInt8]` slice.
extension TarStreamReader {
    /// Parse a PAX extended or global header block into its record map.
    ///
    /// Mirrors the one-shot `parsePAX(block:)` exactly, including the GNU
    /// sparse 0.0 offset/numbytes to `GNU.sparse.map` transformation and every
    /// error message. The body is read from the source.
    mutating func parsePAX(block: [UInt8]) throws -> [String: String] {
        let headerOffset = source.currentOffset
        guard let size = TarHeader.parseNumeric(block[124..<136]) else {
            throw TarError.invalidPAXHeaderSize(offset: headerOffset)
        }
        let bodyStart = source.currentOffset
        let body = try readSpecialFile(size: size)
        var records: [String: String] = [:]
        var sparseMap: [String] = []
        var pos = 0
        while pos < body.count {
            // Record length: decimal digits up to a space.
            var lenStrEnd = pos
            while lenStrEnd < body.count, body[lenStrEnd] >= 0x30, body[lenStrEnd] <= 0x39 {
                lenStrEnd += 1
            }
            guard lenStrEnd < body.count, body[lenStrEnd] == 0x20 else {
                throw TarError.invalidPAXRecordLength(offset: bodyStart + Int64(pos))
            }
            let lenStr = String(decoding: body[pos..<lenStrEnd], as: UTF8.self)
            guard let totalLen = Int64(lenStr), totalLen >= 5 else {
                throw TarError.invalidPAXRecordLength(offset: bodyStart + Int64(pos))
            }
            if totalLen > limits.maxPAXRecordSize {
                throw TarError.paxRecordSizeLimitExceeded(offset: bodyStart + Int64(pos))
            }
            let recordEnd = pos + Int(totalLen)
            guard recordEnd <= body.count else {
                throw TarError.paxRecordExtendsPastBody(offset: bodyStart + Int64(pos))
            }
            let restStart = lenStrEnd + 1
            let recLen = Int(totalLen) - lenStr.count - 1
            guard recLen >= 2 else {
                throw TarError.paxRecordTooShort(offset: bodyStart + Int64(pos))
            }
            guard body[recordEnd - 1] == 0x0A else {
                throw TarError.paxRecordMissingNewline(offset: bodyStart + Int64(pos))
            }
            guard let eq = body[restStart..<recordEnd - 1].firstIndex(of: 0x3D) else {
                throw TarError.paxRecordNoEquals(offset: bodyStart + Int64(pos))
            }
            let key = String(decoding: body[restStart..<eq], as: UTF8.self)
            let value = String(decoding: body[(eq + 1)..<recordEnd - 1], as: UTF8.self)
            guard validPAXRecord(key: key, value: value) else {
                throw TarError.invalidPAXRecord(offset: bodyStart + Int64(pos))
            }
            // GNU sparse 0.0: collect offset/numbytes into a map.
            if key == "GNU.sparse.offset" || key == "GNU.sparse.numbytes" {
                let expectOffset = sparseMap.count % 2 == 0
                if key == "GNU.sparse.offset" && !expectOffset {
                    throw TarError.invalidPAXSparseRecordOrder(offset: bodyStart + Int64(pos))
                }
                if key == "GNU.sparse.numbytes" && expectOffset {
                    throw TarError.invalidPAXSparseRecordOrder(offset: bodyStart + Int64(pos))
                }
                if value.contains(",") {
                    throw TarError.invalidPAXSparseRecordValue(offset: bodyStart + Int64(pos))
                }
                sparseMap.append(value)
            } else {
                records[key] = value
            }
            pos = recordEnd
        }
        if !sparseMap.isEmpty {
            records["GNU.sparse.map"] = sparseMap.joined(separator: ",")
        }
        return records
    }
}
