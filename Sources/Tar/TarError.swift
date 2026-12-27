import Foundation

/// Errors thrown by the tar reader.
///
/// Every fault the readers detect is a typed case, written once here and
/// thrown by both the one-shot `TarReader` and the streaming
/// `TarStreamReader`. Each archive-position case carries the byte offset
/// where the reader found the fault, so a caller can tell causes apart
/// without matching message text (M10). `description` stays readable.
///
/// A malformed archive is always an error, never a crash or a hang.
public enum TarError: Error, Equatable, Sendable {
    // MARK: - Header block

    /// The header block is not 512 bytes.
    case headerBlockWrongSize(offset: Int64, got: Int)
    /// The stored checksum does not match the computed one.
    case checksumMismatch(offset: Int64)
    /// The checksum field is not a valid octal number.
    case invalidChecksumField(offset: Int64)
    /// A numeric header field is not a valid number. Names its field.
    case invalidModeField(offset: Int64)
    case invalidUidField(offset: Int64)
    case invalidGidField(offset: Int64)
    case invalidSizeField(offset: Int64)
    case invalidModtimeField(offset: Int64)
    case invalidDevMajorField(offset: Int64)
    case invalidDevMinorField(offset: Int64)

    // MARK: - Archive structure

    /// The input ended in the middle of a header block.
    case truncatedHeaderBlock(offset: Int64)
    /// A zero block (the end marker) is followed by non-zero data.
    case zeroBlockFollowedByData(offset: Int64)

    // MARK: - Content and special files

    /// A file declares a negative size.
    case negativeFileSize(offset: Int64)
    /// A special file (PAX or GNU record body) is larger than the limit.
    case specialFileTooLarge(offset: Int64)
    /// The input ended in the middle of a special file body.
    case truncatedSpecialFile(offset: Int64)
    /// The input ended in the middle of a file's content.
    case truncatedFileContent(offset: Int64)
    /// The input ended in the middle of a file's content padding. The offset
    /// is where the padding starts (the end of the content).
    case truncatedPadding(offset: Int64)
    /// A file declares a size the source cannot hold: the declared size is
    /// past the end of the input. Distinct from `truncatedFileContent`, which
    /// is a short read of a size the source could in principle hold.
    case sizePastSource(offset: Int64, declared: Int64)

    // MARK: - PAX records

    /// The PAX header's size field is not a valid number.
    case invalidPAXHeaderSize(offset: Int64)
    /// A PAX record's length prefix is missing or not a number.
    case invalidPAXRecordLength(offset: Int64)
    /// A PAX record claims more bytes than the body holds.
    case paxRecordExtendsPastBody(offset: Int64)
    /// A PAX record has no space after its length prefix.
    case paxRecordNoSpace(offset: Int64)
    /// A PAX record is too short to hold a key=value pair.
    case paxRecordTooShort(offset: Int64)
    /// A PAX record does not end with a newline.
    case paxRecordMissingNewline(offset: Int64)
    /// A PAX record has no `=` between key and value.
    case paxRecordNoEquals(offset: Int64)
    /// A PAX record fails validation (empty key, `=` in key, NUL bytes).
    case invalidPAXRecord(offset: Int64)
    /// A PAX record exceeds the configured size limit.
    case paxRecordSizeLimitExceeded(offset: Int64)
    /// GNU.sparse.offset / GNU.sparse.numbytes arrive out of order.
    case invalidPAXSparseRecordOrder(offset: Int64)
    /// A GNU.sparse.offset / GNU.sparse.numbytes value contains a comma.
    case invalidPAXSparseRecordValue(offset: Int64)

    // MARK: - PAX merged values

    /// A PAX `uid` record is not a valid integer.
    case invalidPAXUid(offset: Int64)
    /// A PAX `gid` record is not a valid integer.
    case invalidPAXGid(offset: Int64)
    /// A PAX `size` record is not a valid integer.
    case invalidPAXSize(offset: Int64)
    /// A PAX time record (`mtime`, `atime`, or `ctime`) is not valid.
    case invalidPAXTime(key: String, offset: Int64)

    // MARK: - Sparse maps

    /// A sparse map's entries are invalid (negative, overlapping, out of
    /// order, or past the logical size).
    case invalidSparseEntries(offset: Int64)
    /// An old-GNU sparse header's real-size field is not a valid number.
    case invalidSparseRealSize(offset: Int64)
    /// An old-GNU sparse header is too short to hold the map array.
    case sparseHeaderTooShort(offset: Int64)
    /// An old-GNU sparse map exceeds the size limit.
    case sparseMapTooLong(offset: Int64)
    /// The input ended in the middle of a sparse continuation block.
    case truncatedSparseContinuationBlock(offset: Int64)
    /// A PAX sparse `size`/`realsize` record is not a valid integer.
    case invalidPAXSparseSize(offset: Int64)

    // PAX sparse 0.1 (numblocks + map records).
    case paxSparse01MissingNumblocks(offset: Int64)
    case paxSparse01InvalidNumblocks(offset: Int64)
    case paxSparse01MissingMap(offset: Int64)
    case paxSparse01MapCountMismatch(offset: Int64, got: Int, want: Int)
    case paxSparse01InvalidOffset(offset: Int64)
    case paxSparse01InvalidLength(offset: Int64)

    // PAX sparse 1.0 (map stored at the start of the content).
    case paxSparse10MissingNewlineAfterCount(offset: Int64)
    case paxSparse10InvalidCount(offset: Int64)
    case paxSparse10MissingNewlineAfterOffset(offset: Int64)
    case paxSparse10InvalidOffset(offset: Int64)
    case paxSparse10MissingNewlineAfterLength(offset: Int64)
    case paxSparse10InvalidLength(offset: Int64)
    case paxSparse10MapTooLong(offset: Int64)
    /// The input ended in the middle of a PAX sparse 1.0 map.
    case truncatedPAXSparse10Map(offset: Int64)

    // MARK: - Limits

    /// The archive has more entries than the configured limit.
    case entryCountLimitExceeded(offset: Int64)
    /// An entry name is longer than the configured limit.
    case nameLengthLimitExceeded(offset: Int64)
    /// The total content size exceeds the configured limit.
    case totalSizeLimitExceeded(offset: Int64)

    // MARK: - Names and text

    /// A stable identifier for this case, used by `bad-archives.json` and the
    /// tests. It never changes with the readable text.
    public var caseName: String {
        switch self {
        case .headerBlockWrongSize: return "headerBlockWrongSize"
        case .checksumMismatch: return "checksumMismatch"
        case .invalidChecksumField: return "invalidChecksumField"
        case .invalidModeField: return "invalidModeField"
        case .invalidUidField: return "invalidUidField"
        case .invalidGidField: return "invalidGidField"
        case .invalidSizeField: return "invalidSizeField"
        case .invalidModtimeField: return "invalidModtimeField"
        case .invalidDevMajorField: return "invalidDevMajorField"
        case .invalidDevMinorField: return "invalidDevMinorField"
        case .truncatedHeaderBlock: return "truncatedHeaderBlock"
        case .zeroBlockFollowedByData: return "zeroBlockFollowedByData"
        case .negativeFileSize: return "negativeFileSize"
        case .specialFileTooLarge: return "specialFileTooLarge"
        case .truncatedSpecialFile: return "truncatedSpecialFile"
        case .truncatedFileContent: return "truncatedFileContent"
        case .truncatedPadding: return "truncatedPadding"
        case .sizePastSource: return "sizePastSource"
        case .invalidPAXHeaderSize: return "invalidPAXHeaderSize"
        case .invalidPAXRecordLength: return "invalidPAXRecordLength"
        case .paxRecordExtendsPastBody: return "paxRecordExtendsPastBody"
        case .paxRecordNoSpace: return "paxRecordNoSpace"
        case .paxRecordTooShort: return "paxRecordTooShort"
        case .paxRecordMissingNewline: return "paxRecordMissingNewline"
        case .paxRecordNoEquals: return "paxRecordNoEquals"
        case .invalidPAXRecord: return "invalidPAXRecord"
        case .paxRecordSizeLimitExceeded: return "paxRecordSizeLimitExceeded"
        case .invalidPAXSparseRecordOrder: return "invalidPAXSparseRecordOrder"
        case .invalidPAXSparseRecordValue: return "invalidPAXSparseRecordValue"
        case .invalidPAXUid: return "invalidPAXUid"
        case .invalidPAXGid: return "invalidPAXGid"
        case .invalidPAXSize: return "invalidPAXSize"
        case .invalidPAXTime: return "invalidPAXTime"
        case .invalidSparseEntries: return "invalidSparseEntries"
        case .invalidSparseRealSize: return "invalidSparseRealSize"
        case .sparseHeaderTooShort: return "sparseHeaderTooShort"
        case .sparseMapTooLong: return "sparseMapTooLong"
        case .truncatedSparseContinuationBlock: return "truncatedSparseContinuationBlock"
        case .invalidPAXSparseSize: return "invalidPAXSparseSize"
        case .paxSparse01MissingNumblocks: return "paxSparse01MissingNumblocks"
        case .paxSparse01InvalidNumblocks: return "paxSparse01InvalidNumblocks"
        case .paxSparse01MissingMap: return "paxSparse01MissingMap"
        case .paxSparse01MapCountMismatch: return "paxSparse01MapCountMismatch"
        case .paxSparse01InvalidOffset: return "paxSparse01InvalidOffset"
        case .paxSparse01InvalidLength: return "paxSparse01InvalidLength"
        case .paxSparse10MissingNewlineAfterCount: return "paxSparse10MissingNewlineAfterCount"
        case .paxSparse10InvalidCount: return "paxSparse10InvalidCount"
        case .paxSparse10MissingNewlineAfterOffset: return "paxSparse10MissingNewlineAfterOffset"
        case .paxSparse10InvalidOffset: return "paxSparse10InvalidOffset"
        case .paxSparse10MissingNewlineAfterLength: return "paxSparse10MissingNewlineAfterLength"
        case .paxSparse10InvalidLength: return "paxSparse10InvalidLength"
        case .paxSparse10MapTooLong: return "paxSparse10MapTooLong"
        case .truncatedPAXSparse10Map: return "truncatedPAXSparse10Map"
        case .entryCountLimitExceeded: return "entryCountLimitExceeded"
        case .nameLengthLimitExceeded: return "nameLengthLimitExceeded"
        case .totalSizeLimitExceeded: return "totalSizeLimitExceeded"
        }
    }

    /// The byte offset where the reader found the fault, or `nil` for a case
    /// that is not tied to an archive position.
    public var offset: Int64? {
        switch self {
        case .headerBlockWrongSize(let o, _): return o
        case .checksumMismatch(let o): return o
        case .invalidChecksumField(let o): return o
        case .invalidModeField(let o): return o
        case .invalidUidField(let o): return o
        case .invalidGidField(let o): return o
        case .invalidSizeField(let o): return o
        case .invalidModtimeField(let o): return o
        case .invalidDevMajorField(let o): return o
        case .invalidDevMinorField(let o): return o
        case .truncatedHeaderBlock(let o): return o
        case .zeroBlockFollowedByData(let o): return o
        case .negativeFileSize(let o): return o
        case .specialFileTooLarge(let o): return o
        case .truncatedSpecialFile(let o): return o
        case .truncatedFileContent(let o): return o
        case .truncatedPadding(let o): return o
        case .sizePastSource(let o, _): return o
        case .invalidPAXHeaderSize(let o): return o
        case .invalidPAXRecordLength(let o): return o
        case .paxRecordExtendsPastBody(let o): return o
        case .paxRecordNoSpace(let o): return o
        case .paxRecordTooShort(let o): return o
        case .paxRecordMissingNewline(let o): return o
        case .paxRecordNoEquals(let o): return o
        case .invalidPAXRecord(let o): return o
        case .paxRecordSizeLimitExceeded(let o): return o
        case .invalidPAXSparseRecordOrder(let o): return o
        case .invalidPAXSparseRecordValue(let o): return o
        case .invalidPAXUid(let o): return o
        case .invalidPAXGid(let o): return o
        case .invalidPAXSize(let o): return o
        case .invalidPAXTime(_, let o): return o
        case .invalidSparseEntries(let o): return o
        case .invalidSparseRealSize(let o): return o
        case .sparseHeaderTooShort(let o): return o
        case .sparseMapTooLong(let o): return o
        case .truncatedSparseContinuationBlock(let o): return o
        case .invalidPAXSparseSize(let o): return o
        case .paxSparse01MissingNumblocks(let o): return o
        case .paxSparse01InvalidNumblocks(let o): return o
        case .paxSparse01MissingMap(let o): return o
        case .paxSparse01MapCountMismatch(let o, _, _): return o
        case .paxSparse01InvalidOffset(let o): return o
        case .paxSparse01InvalidLength(let o): return o
        case .paxSparse10MissingNewlineAfterCount(let o): return o
        case .paxSparse10InvalidCount(let o): return o
        case .paxSparse10MissingNewlineAfterOffset(let o): return o
        case .paxSparse10InvalidOffset(let o): return o
        case .paxSparse10MissingNewlineAfterLength(let o): return o
        case .paxSparse10InvalidLength(let o): return o
        case .paxSparse10MapTooLong(let o): return o
        case .truncatedPAXSparse10Map(let o): return o
        case .entryCountLimitExceeded(let o): return o
        case .nameLengthLimitExceeded(let o): return o
        case .totalSizeLimitExceeded(let o): return o
        }
    }
}

extension TarError: CustomStringConvertible {
    /// A readable description. It mirrors the message text the readers used
    /// before the typed cases, so existing message-based behaviour is kept.
    public var description: String {
        switch self {
        case .headerBlockWrongSize(_, let got):
            return "header block is \(got) bytes, want 512"
        case .checksumMismatch:
            return "checksum mismatch"
        case .invalidChecksumField:
            return "invalid checksum field"
        case .invalidModeField:
            return "invalid mode field"
        case .invalidUidField:
            return "invalid uid field"
        case .invalidGidField:
            return "invalid gid field"
        case .invalidSizeField:
            return "invalid size field"
        case .invalidModtimeField:
            return "invalid modtime field"
        case .invalidDevMajorField:
            return "invalid devmajor field"
        case .invalidDevMinorField:
            return "invalid devminor field"
        case .truncatedHeaderBlock:
            return "truncated header block"
        case .zeroBlockFollowedByData:
            return "zero block followed by non-zero data"
        case .negativeFileSize:
            return "negative file size"
        case .specialFileTooLarge:
            return "special file too large"
        case .truncatedSpecialFile:
            return "truncated special file"
        case .truncatedFileContent:
            return "truncated file content"
        case .truncatedPadding:
            return "truncated file padding"
        case .sizePastSource(_, let declared):
            return "size past source: \(declared)"
        case .invalidPAXHeaderSize:
            return "invalid PAX header size"
        case .invalidPAXRecordLength:
            return "invalid PAX record length"
        case .paxRecordExtendsPastBody:
            return "PAX record extends past body"
        case .paxRecordNoSpace:
            return "invalid PAX record: no space"
        case .paxRecordTooShort:
            return "invalid PAX record: too short"
        case .paxRecordMissingNewline:
            return "invalid PAX record: missing newline"
        case .paxRecordNoEquals:
            return "invalid PAX record: no equals"
        case .invalidPAXRecord:
            return "invalid PAX record"
        case .paxRecordSizeLimitExceeded:
            return "PAX record size limit exceeded"
        case .invalidPAXSparseRecordOrder:
            return "invalid PAX sparse record order"
        case .invalidPAXSparseRecordValue:
            return "invalid PAX sparse record value"
        case .invalidPAXUid:
            return "invalid PAX uid"
        case .invalidPAXGid:
            return "invalid PAX gid"
        case .invalidPAXSize:
            return "invalid PAX size"
        case .invalidPAXTime(let key, _):
            return "invalid PAX \(key)"
        case .invalidSparseEntries:
            return "invalid sparse entries"
        case .invalidSparseRealSize:
            return "invalid sparse real size"
        case .sparseHeaderTooShort:
            return "sparse header too short"
        case .sparseMapTooLong:
            return "sparse map too long"
        case .truncatedSparseContinuationBlock:
            return "truncated sparse continuation block"
        case .invalidPAXSparseSize:
            return "invalid PAX sparse size"
        case .paxSparse01MissingNumblocks:
            return "PAX sparse 0.1: missing GNU.sparse.numblocks"
        case .paxSparse01InvalidNumblocks:
            return "PAX sparse 0.1: invalid GNU.sparse.numblocks"
        case .paxSparse01MissingMap:
            return "PAX sparse 0.1: missing GNU.sparse.map"
        case .paxSparse01MapCountMismatch(_, let got, let want):
            return "PAX sparse 0.1: map has \(got) values, want \(want)"
        case .paxSparse01InvalidOffset:
            return "PAX sparse 0.1: invalid offset"
        case .paxSparse01InvalidLength:
            return "PAX sparse 0.1: invalid length"
        case .paxSparse10MissingNewlineAfterCount:
            return "PAX sparse 1.0: missing newline after count"
        case .paxSparse10InvalidCount:
            return "PAX sparse 1.0: invalid count"
        case .paxSparse10MissingNewlineAfterOffset:
            return "PAX sparse 1.0: missing newline after offset"
        case .paxSparse10InvalidOffset:
            return "PAX sparse 1.0: invalid offset"
        case .paxSparse10MissingNewlineAfterLength:
            return "PAX sparse 1.0: missing newline after length"
        case .paxSparse10InvalidLength:
            return "PAX sparse 1.0: invalid length"
        case .paxSparse10MapTooLong:
            return "PAX sparse 1.0: sparse map too long"
        case .truncatedPAXSparse10Map:
            return "truncated PAX sparse 1.0 map"
        case .entryCountLimitExceeded:
            return "entry count limit exceeded"
        case .nameLengthLimitExceeded:
            return "name length limit exceeded"
        case .totalSizeLimitExceeded:
            return "total size limit exceeded"
        }
    }
}
