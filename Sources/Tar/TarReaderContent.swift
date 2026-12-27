// TarReaderContent.swift
//
// Low-level content and PAX-record reading for `TarReader`. These helpers
// back `next()` (in TarReader.swift) and `buildContent` (in
// TarReaderSparse.swift). They live in their own file so that `TarReader.swift`
// stays under the per-file line limit.

import Foundation

extension TarReader {
    /// Read the content of a regular file and pad it to a block boundary.
    ///
    /// Mirrors Go's `handleRegularFile` plus the content read: the content is
    /// `size` bytes, followed by `blockPadding(size)` zero bytes.
    mutating func readContent(size: Int64) throws -> [UInt8] {
        if size < 0 {
            throw TarError.negativeFileSize(offset: Int64(offset))
        }
        let nb = Int(size)
        let pad = blockPadding(Int64(nb))
        let total = nb + Int(pad)
        if offset + total > data.count {
            // The declared size is past the whole input: the source can
            // never hold it. Distinct from a short read of a size the input
            // could in principle hold (truncatedFileContent) and from a cut
            // padding block (truncatedPadding).
            if size > Int64(data.count) {
                throw TarError.sizePastSource(
                    offset: Int64(data.count), declared: size)
            }
            // The content fits in the input but the read runs short, or the
            // padding after it is cut off. Distinguish the two: if the
            // content bytes themselves are all present, the padding is what
            // is missing.
            if offset + nb <= data.count {
                // Content present, padding cut off. The offset is where the
                // padding starts (the end of the content).
                throw TarError.truncatedPadding(offset: Int64(offset + nb))
            }
            throw TarError.truncatedFileContent(offset: Int64(data.count))
        }
        let content = Array(data[offset..<offset + nb])
        offset += total
        return content
    }

    /// Read the body of a special file (a PAX `x`/`g` header or a GNU `L`/`K`
    /// record) and pad it to a block boundary.
    ///
    /// Mirrors Go's `readSpecialFile`: the body is at most `maxSpecialFileSize`
    /// bytes, followed by padding.
    mutating func readSpecialFile(size: Int64) throws -> [UInt8] {
        if size < 0 || size > Int64(maxSpecialFileSize) {
            throw TarError.specialFileTooLarge(offset: Int64(offset))
        }
        let nb = Int(size)
        let pad = blockPadding(size)
        let total = nb + Int(pad)
        guard offset + total <= data.count else {
            // The body runs past the end of the archive: the fault is found
            // at the end of the available input, which is what the streaming
            // reader reports too.
            throw TarError.truncatedSpecialFile(offset: Int64(data.count))
        }
        let body = Array(data[offset..<offset + nb])
        offset += total
        return body
    }

    /// Parse the PAX records from a PAX header block.
    ///
    /// Mirrors Go's `parsePAX`: it reads the special file body and parses each
    /// PAX record of the form `<len> <key>=<value>\n`, where `<len>` is the
    /// total byte length of the record including the length prefix, the space,
    /// and the trailing newline.
    mutating func parsePAX(block: [UInt8]) throws -> [String: String] {
        guard let size = TarHeader.parseNumeric(block[124..<136]) else {
            throw TarError.invalidPAXHeaderSize(offset: Int64(offset))
        }
        // The body starts at the current offset (the header block is already
        // consumed); record positions are reported relative to the archive.
        let bodyStart = Int64(offset)
        let body = try readSpecialFile(size: size)
        var records: [String: String] = [:]
        // For GNU PAX sparse format 0.0 support: transform repeated
        // GNU.sparse.offset / GNU.sparse.numbytes records into a single
        // GNU.sparse.map record, mirroring Go's parsePAX.
        var sparseMap: [String] = []
        var pos = 0
        while pos < body.count {
            // Parse the length prefix (decimal digits up to the first space).
            var lenStrEnd = pos
            while lenStrEnd < body.count && body[lenStrEnd] != 0x20 {
                guard body[lenStrEnd] >= 0x30 && body[lenStrEnd] <= 0x39 else {
                    throw TarError.invalidPAXRecordLength(offset: bodyStart + Int64(pos))
                }
                lenStrEnd += 1
            }
            guard lenStrEnd < body.count else {
                throw TarError.paxRecordNoSpace(offset: bodyStart + Int64(pos))
            }
            let lenStr = String(bytes: body[pos..<lenStrEnd], encoding: .isoLatin1) ?? ""
            guard let totalLen = Int64(lenStr), totalLen >= 5 else {
                throw TarError.invalidPAXRecordLength(offset: bodyStart + Int64(pos))
            }
            // The record is `totalLen` bytes starting at `pos`.
            let recordEnd = pos + Int(totalLen)
            guard recordEnd <= body.count else {
                throw TarError.paxRecordExtendsPastBody(offset: bodyStart + Int64(pos))
            }
            // The record is `<len> <key>=<value>\n`.
            // `rest` starts after the space.
            let restStart = lenStrEnd + 1
            // The record body (key=value) is `totalLen - lenStr.count - 1` bytes
            // minus the trailing newline.
            let recLen = Int(totalLen) - lenStr.count - 1
            guard recLen >= 2 else {
                throw TarError.paxRecordTooShort(offset: bodyStart + Int64(pos))
            }
            // The last byte of the record must be a newline.
            let nlIdx = recordEnd - 1
            guard body[nlIdx] == 0x0A else {
                throw TarError.paxRecordMissingNewline(offset: bodyStart + Int64(pos))
            }
            // The key=value part is from restStart to nlIdx (exclusive).
            let kvEnd = nlIdx
            guard let eq = body[restStart..<kvEnd].firstIndex(of: 0x3D) else {
                throw TarError.paxRecordNoEquals(offset: bodyStart + Int64(pos))
            }
            // The key and value are byte-preserving substrings; the oracle
            // decodes them as UTF-8 with U+FFFD replacement, so we do the same.
            let key = String(decoding: body[restStart..<eq], as: UTF8.self)
            let value = String(decoding: body[body.index(after: eq)..<kvEnd], as: UTF8.self)
            guard validPAXRecord(key: key, value: value) else {
                throw TarError.invalidPAXRecord(offset: bodyStart + Int64(pos))
            }
            // Handle GNU sparse 0.0 records: transform to a single map record.
            if key == "GNU.sparse.offset" || key == "GNU.sparse.numbytes" {
                // Validate sparse header order and value.
                let isOffset = key == "GNU.sparse.offset"
                let expectOffset = sparseMap.count % 2 == 0
                if (expectOffset && !isOffset) || (!expectOffset && isOffset) {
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
