import Foundation

/// Errors thrown by the tar writer.
///
/// The writer's faults are not archive positions, so they carry no byte
/// offset. They are typed so a caller can tell them apart without matching
/// message text (M10). `description` stays readable.
public enum TarWriteError: Error, Equatable, Sendable {
    /// An entry's name does not fit the ustar name field.
    case nameTooLong(name: String)
    /// An entry's link name does not fit the ustar link-name field.
    case linkNameTooLong(linkName: String)
    /// An entry's uid or gid does not fit the ustar octal fields.
    case uidGidTooLarge
    /// An entry's size or mtime does not fit the ustar octal fields.
    case sizeMTimeTooLarge
    /// A PAX record's length prefix did not converge.
    case paxRecordLengthDidNotConverge
    /// A header cannot be encoded in the requested format.
    case cannotEncodeHeader(format: String)
    /// A string field is longer than the field it is written into.
    case stringFieldTooLong(got: Int, limit: Int)
    /// A string field contains a NUL byte.
    case stringFieldContainsNUL
    /// A numeric field is negative where only non-negative values fit.
    case negativeNumericField(value: Int64)
    /// A numeric field is too large for the octal field it is written into.
    case numericFieldTooLarge(value: Int64)
    /// The streaming writer began an entry while one is already active.
    case entryAlreadyActive
    /// The streaming writer finished the archive while an entry is active.
    case archiveAlreadyFinished
    /// The streaming writer was given a negative content size.
    case negativeContentSize
    /// The streaming writer was asked to write or end content with no entry.
    case noActiveEntry
    /// The streaming writer was given more content than the entry declares.
    case tooMuchContentForEntry
    /// The streaming writer ended an entry whose content size does not match.
    case contentSizeMismatch(wrote: Int64, expected: Int64)
    /// The streaming writer was asked to finish while an entry is still open.
    case entryNotEnded

    /// A stable identifier for this case.
    public var caseName: String {
        switch self {
        case .nameTooLong: return "nameTooLong"
        case .linkNameTooLong: return "linkNameTooLong"
        case .uidGidTooLarge: return "uidGidTooLarge"
        case .sizeMTimeTooLarge: return "sizeMTimeTooLarge"
        case .paxRecordLengthDidNotConverge: return "paxRecordLengthDidNotConverge"
        case .cannotEncodeHeader: return "cannotEncodeHeader"
        case .stringFieldTooLong: return "stringFieldTooLong"
        case .stringFieldContainsNUL: return "stringFieldContainsNUL"
        case .negativeNumericField: return "negativeNumericField"
        case .numericFieldTooLarge: return "numericFieldTooLarge"
        case .entryAlreadyActive: return "entryAlreadyActive"
        case .archiveAlreadyFinished: return "archiveAlreadyFinished"
        case .negativeContentSize: return "negativeContentSize"
        case .noActiveEntry: return "noActiveEntry"
        case .tooMuchContentForEntry: return "tooMuchContentForEntry"
        case .contentSizeMismatch: return "contentSizeMismatch"
        case .entryNotEnded: return "entryNotEnded"
        }
    }
}

extension TarWriteError: CustomStringConvertible {
    /// A readable description, mirroring the message text the writer used
    /// before the typed cases.
    public var description: String {
        switch self {
        case .nameTooLong(let name):
            return "name does not fit ustar: \(name)"
        case .linkNameTooLong(let linkName):
            return "link name does not fit ustar: \(linkName)"
        case .uidGidTooLarge:
            return "uid/gid does not fit ustar"
        case .sizeMTimeTooLarge:
            return "size/mtime does not fit ustar"
        case .paxRecordLengthDidNotConverge:
            return "pax record length did not converge"
        case .cannotEncodeHeader(let format):
            return "cannot encode header in format \(format)"
        case .stringFieldTooLong(let got, let limit):
            return "string field too long: \(got) > \(limit)"
        case .stringFieldContainsNUL:
            return "string field contains NUL"
        case .negativeNumericField(let value):
            return "negative numeric field: \(value)"
        case .numericFieldTooLarge(let value):
            return "numeric field too large for octal: \(value)"
        case .entryAlreadyActive:
            return "entry already active"
        case .archiveAlreadyFinished:
            return "archive already finished"
        case .negativeContentSize:
            return "negative content size"
        case .noActiveEntry:
            return "no active entry"
        case .tooMuchContentForEntry:
            return "too much content for entry"
        case .contentSizeMismatch(let wrote, let expected):
            return "entry content size mismatch: wrote \(wrote), expected \(expected)"
        case .entryNotEnded:
            return "entry not ended"
        }
    }
}
