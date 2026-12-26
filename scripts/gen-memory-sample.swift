import Foundation

// M9 memory gate: stream a generated 1 GB archive with the streaming reader
// and assert the process's peak resident memory stays under 16 MiB over its
// baseline. Run in release mode by scripts/check.sh on both platforms.
//
// The archive is generated lazily (never materialized): one 1 GB entry and
// one archive of 100,000 small entries. Peak resident memory is read from
// getrusage(ru_maxrss), which is bytes on macOS and KiB on Linux.
//
// Usage: memory-check
//   Exits 0 when peak RSS is under 16 MiB over the post-read baseline, else 1.

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

let sixteenMiB = 16 * 1024 * 1024
let chunkSize = 64 * 1024 // 64 KiB chunks.

/// Peak resident memory in bytes, from getrusage(ru_maxrss).
func peakRSS() -> Int {
    var usage = rusage()
    #if canImport(Darwin)
    _ = getrusage(RUSAGE_SELF, &usage)
    return Int(usage.ru_maxrss) // bytes on macOS
    #else
    // On Linux RUSAGE_SELF is an Int32 enum; pass its raw value.
    _ = getrusage(RUSAGE_SELF.rawValue, &usage)
    return Int(usage.ru_maxrss) * 1024 // KiB on Linux
    #endif
}

/// Build the header block for one entry (ustar, regular file).
func makeHeader(name: String, size: Int64) -> [UInt8] {
    var block = [UInt8](repeating: 0, count: 512)
    func put(_ s: String, at off: Int, len: Int) {
        let b = Array(s.utf8)
        for i in 0..<min(b.count, len) { block[off + i] = b[i] }
    }
    func putOctal(_ v: Int64, at off: Int, len: Int) {
        var s = String(v, radix: 8)
        while s.count < len - 1 { s = "0" + s }
        put(s, at: off, len: len - 1)
    }
    put(name, at: 0, len: 100)
    putOctal(0o644, at: 100, len: 8)
    putOctal(0, at: 108, len: 8)
    putOctal(0, at: 116, len: 8)
    putOctal(size, at: 124, len: 12)
    putOctal(0, at: 136, len: 12)
    block[156] = 0x30 // '0' regular file
    put("ustar\0", at: 257, len: 6)
    put("00", at: 263, len: 2)
    var sum: Int64 = 0
    for i in 0..<512 {
        sum += Int64((148...155).contains(i) ? 0x20 : block[i])
    }
    putOctal(sum, at: 148, len: 6)
    block[155] = 0x20
    return block
}

func padToBlock(_ n: Int) -> Int { (n + 511) / 512 * 512 }

/// A source that emits one 1 GB entry: a header, then `contentSize` bytes of
/// content, then the two zero blocks. Never materialized.
struct OneGigSource: TarSource {
    let contentSize: Int
    var phase = 0 // 0=header, 1=content, 2=terminator, 3=done
    var offset = 0
    let header: [UInt8]

    init(contentSize: Int) {
        self.contentSize = contentSize
        self.header = makeHeader(name: "big", size: Int64(contentSize))
    }

    mutating func read() throws -> [UInt8]? {
        switch phase {
        case 0:
            phase = 1
            return header
        case 1:
            let remaining = contentSize - offset
            let n = min(chunkSize, remaining)
            offset += n
            if offset >= contentSize { phase = 2 }
            return [UInt8](repeating: 0x61, count: n)
        case 2:
            phase = 3
            return [UInt8](repeating: 0, count: 1024)
        default:
            return nil
        }
    }
}

/// A source that emits `count` small entries (each a real header + 3 bytes of
/// content + padding), then the two zero blocks. The bytes are produced on
/// demand and never materialized as a whole.
struct ManySmallSource: TarSource {
    let count: Int
    var emitted = 0
    /// 0 = emit a header, 1 = emit content+padding, 2 = emit terminator,
    /// 3 = done.
    var phase = 0
    var contentOffset = 0

    mutating func read() throws -> [UInt8]? {
        switch phase {
        case 0:
            guard emitted < count else { phase = 2; return try read() }
            let header = makeHeader(name: "f\(emitted)", size: 3)
            emitted += 1
            contentOffset = 0
            phase = 1
            return header
        case 1:
            // 3 bytes of content + 509 bytes of padding = one block.
            var chunk = [UInt8](repeating: 0x62, count: 3)
            chunk.append(contentsOf: [UInt8](repeating: 0, count: 509))
            phase = 0
            return chunk
        case 2:
            phase = 3
            return [UInt8](repeating: 0, count: 1024)
        default:
            return nil
        }
    }
}

// Baseline RSS before reading.
let baseline = peakRSS()
print("baseline peak RSS: \(baseline) bytes")

// Case 1: one 1 GB entry.
let oneGB = 1024 * 1024 * 1024
let contentSize = oneGB - 512
var r1 = TarStreamReader(source: OneGigSource(contentSize: contentSize))
guard let e1 = try r1.next() else {
    FileHandle.standardError.write(Data("expected one entry\n".utf8))
    exit(1)
}
var total1: Int64 = 0
while let piece = try r1.readContentPiece(maxSize: chunkSize) {
    total1 += Int64(piece.count)
}
guard total1 == Int64(contentSize) else {
    FileHandle.standardError.write(Data("case 1 read \(total1), want \(contentSize)\n".utf8))
    exit(1)
}
let peak1 = peakRSS()
print("case 1 (1 GB entry): read \(total1) bytes, peak RSS \(peak1) bytes")

// Case 2: 100,000 small entries.
var r2 = TarStreamReader(source: ManySmallSource(count: 100_000))
var count2 = 0
while let e2 = try r2.next() {
    _ = e2
    while try r2.readContentPiece(maxSize: 4096) != nil {}
    count2 += 1
}
guard count2 == 100_000 else {
    FileHandle.standardError.write(Data("case 2 read \(count2) entries, want 100000\n".utf8))
    exit(1)
}
let peak2 = peakRSS()
print("case 2 (100,000 small entries): read \(count2) entries, peak RSS \(peak2) bytes")

// The gate: peak RSS over the baseline must stay under 16 MiB.
let peak = max(peak1, peak2)
let over = peak - baseline
print("peak RSS over baseline: \(over) bytes (limit \(sixteenMiB))")
if over >= sixteenMiB {
    FileHandle.standardError.write(
        Data("peak memory \(over) >= 16 MiB over baseline\n".utf8))
    exit(1)
}
print("memory gate: OK")
