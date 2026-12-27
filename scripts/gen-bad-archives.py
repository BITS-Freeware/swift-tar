#!/usr/bin/env python3
"""Build the hand-written malformed archives for bad-archives.json (M9 step 1).

Each archive is a small, hand-built tar that trips one specific malformed
path in the reader. The script writes them to Tests/Fixtures/handwritten/ and
is committed with its output. The exact error each archive must give is
recorded in Tests/Fixtures/bad-archives.json (determined by running both the
one-shot and the streaming reader; see the M9 section of ROADMAP.md).

The archives are byte-deterministic: no randomness, fixed headers, so the
committed output never drifts.

Usage: python3 scripts/gen-bad-archives.py
"""

import os
import struct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Tests", "Fixtures", "handwritten")


def octal_field(value, width):
    """Octal field: leading-zero octal, NUL-terminated. Raises if it does
    not fit (the field is `width` bytes: width-1 octal digits + NUL)."""
    if value < 0:
        raise ValueError("octal_field requires a non-negative value")
    s = oct(value)[2:]
    if len(s) > width - 1:
        raise ValueError(f"octal value {value} does not fit in {width} bytes")
    return s.rjust(width - 1, "0").encode() + b"\0"


def make_header(name=b"", size=0, mode=0o644, typeflag=b"0", mtime=0,
                magic=b"ustar\0", version=b"00", checksum=None,
                mode_field=None, size_field=None):
    """Build one 512-byte ustar header block.

    `mode_field`/`size_field` override the raw bytes of those fields (for the
    malformed cases). `checksum` overrides the stored checksum (for the
    bad-checksum case). Otherwise the checksum is computed correctly.
    """
    block = bytearray(512)
    block[0:len(name)] = name
    if mode_field is not None:
        block[100:100 + len(mode_field)] = mode_field
    else:
        f = octal_field(mode, 8)
        block[100:108] = f
    block[108:116] = octal_field(0, 8)   # uid
    block[116:124] = octal_field(0, 8)   # gid
    if size_field is not None:
        block[124:124 + len(size_field)] = size_field
    else:
        block[124:136] = octal_field(size, 12)
    block[136:148] = octal_field(mtime, 12)
    block[156] = typeflag[0]
    block[257:263] = magic
    block[263:265] = version
    # Checksum: sum of all bytes with the checksum field treated as spaces.
    saved = bytes(block[148:156])
    block[148:156] = b" " * 8
    total = sum(block)
    block[148:156] = saved
    if checksum is not None:
        block[148:148 + len(checksum)] = checksum
    else:
        s = oct(total)[2:].rjust(6, "0").encode()
        block[148:148 + len(s)] = s
        block[155] = 0x20  # trailing space after the octal checksum
    return bytes(block)


def base256(value, width):
    """Base-256 (GNU) encoding of a signed integer.

    Positive: the high bit of the first byte set, remaining bytes big-endian.
    Negative: the high bit AND the second-high bit set (sign), the value
    stored as two's complement. This matches the reader's parseNumeric:
    `inv = (first & 0x40) ? 0xff : 0`, then `cc = c ^ inv` with the first
    byte masked to 0x7f.
    """
    if value < 0:
        # Two's complement of the absolute value, then set the top two bits.
        mag = -value
        b = mag.to_bytes(width, "big")
        # Invert: the reader XORs with 0xff when the sign bit is set.
        inv = bytes(0xFF - x for x in b)
        first = inv[0] | 0x40 | 0x80
        return bytes([first]) + inv[1:]
    b = value.to_bytes(width, "big")
    first = b[0] | 0x80
    return bytes([first]) + b[1:]


def pad_to_block(n):
    return (n + 511) // 512 * 512


def padded(body):
    """body + zero padding to a 512-byte boundary."""
    pad = pad_to_block(len(body)) - len(body)
    return body + b"\0" * pad


def terminator():
    return b"\0" * 1024


def pax_header(records, name=b"././@PaxHeader"):
    """A PAX 'x' extended header carrying `records` (list of (key, value)).

    Keys and values are bytes. Each record is `<len> <key>=<value>\\n` where
    `len` counts the whole record including the length prefix, the space, and
    the newline.
    """
    body = b""
    for k, v in records:
        kb = k if isinstance(k, bytes) else k.encode()
        vb = v if isinstance(v, bytes) else str(v).encode()
        rec = f"{len(kb) + len(vb) + 3} ".encode() + kb + b"=" + vb + b"\n"
        # The length prefix counts itself; iterate to a fixed point.
        n = len(rec)
        while True:
            cand = f"{n} ".encode() + kb + b"=" + vb + b"\n"
            if len(cand) == n:
                body += cand
                break
            n = len(cand)
    hdr = make_header(name=name, size=len(body), typeflag=b"x")
    return hdr + padded(body)


CASES = {}


def case(name, data):
    CASES[name] = data


# 1. Bad checksum: a well-formed octal checksum that is off by one, so the
#    field parses but does not match. Gives checksumMismatch.
def off_by_one_checksum() -> bytes:
    """A valid 8-byte octal checksum field whose value is one more than the
    real checksum, so the field is well-formed but wrong."""
    # Compute the real checksum first by building the header with a correct
    # checksum, then read it back and add one.
    hdr = make_header(name=b"f", size=1)
    # The checksum field is bytes 148..156, octal NUL-terminated.
    field = hdr[148:156]
    text = field.split(b"\0")[0].split(b" ")[0]
    real = int(text, 8)
    wrong = real + 1
    s = oct(wrong)[2:].rjust(6, "0").encode()
    out = bytearray(hdr)
    out[148:148 + len(s)] = s
    out[155] = 0x20
    return bytes(out)

case("bad-checksum.tar",
     off_by_one_checksum() + padded(b"a") + terminator())

# 1b. Non-octal checksum: the checksum field holds a non-octal digit, so the
#     field does not parse. Gives invalidChecksumField (kept from the old
#     bad-checksum.tar, which wrote "999999" — 9 is not an octal digit).
case("non-octal-checksum.tar",
     make_header(name=b"f", size=1, checksum=b"999999\0") + padded(b"a") + terminator())

# 2. Non-octal number: the mode field holds non-octal digits.
case("non-octal-number.tar",
     make_header(name=b"f", size=1, mode_field=b"8888888\0") + padded(b"a") + terminator())

# 3. Negative size: a regular file whose size field is a negative base-256.
case("neg-size.tar",
     make_header(name=b"f", size_field=base256(-1, 12)) + padded(b"a") + terminator())

# 4. Huge size: a regular file declaring a size far past the archive. The
#    largest value an 11-digit octal size field can hold.
case("huge-size.tar",
     make_header(name=b"f", size=0o77777777777) + padded(b"a") + terminator())

# 5. Truncation inside a header: the archive ends mid-header.
case("trunc-header.tar", make_header(name=b"f", size=1)[:200])

# 6. Truncation inside content: the header is valid but the content is short.
case("trunc-content.tar",
     make_header(name=b"f", size=100) + b"a" * 50)

# 7. Truncation inside padding: content is whole but the padding is cut off.
case("trunc-padding.tar",
     make_header(name=b"f", size=3) + b"abc")  # 3 bytes, no padding block

# 8. A PAX record whose length disagrees with its text.
bad_rec = b"99 path=" + b"x" * 10 + b"\n"  # claims 99 bytes, is 20
case("pax-len-mismatch.tar",
     make_header(name=b"././@PaxHeader", size=len(bad_rec), typeflag=b"x")
     + padded(bad_rec)
     + make_header(name=b"f", size=1) + padded(b"a") + terminator())

# 9. A PAX record past the size limit (checked through the streaming reader
#    with an explicit limit; the one-shot reader has no PAX record limit).
case("pax-past-limit.tar",
     pax_header([(b"path", b"y" * 90)])
     + make_header(name=b"f", size=1) + padded(b"a") + terminator())

# 10. A sparse map out of order: GNU.sparse.numbytes before GNU.sparse.offset.
case("sparse-out-of-order.tar",
     pax_header([(b"GNU.sparse.numbytes", b"4"), (b"GNU.sparse.offset", b"0")])
     + make_header(name=b"f", size=4, typeflag=b"0") + padded(b"a" * 4) + terminator())

# 11. A sparse map past the file size: the map's end exceeds the logical size.
case("sparse-past-size.tar",
     pax_header([
         (b"GNU.sparse.major", b"0"),
         (b"GNU.sparse.minor", b"1"),
         (b"GNU.sparse.numblocks", b"1"),
         (b"GNU.sparse.map", b"0,1000"),  # one entry, end 1000
         (b"GNU.sparse.size", b"100"),    # logical size only 100
     ])
     + make_header(name=b"f", size=4, typeflag=b"0") + padded(b"a" * 4) + terminator())

# 12. A long-name record with no entry after it: the 'L' body is truncated.
case("long-name-dangling.tar",
     make_header(name=b"././@LongLink", size=100, typeflag=b"L")
     + b"L" * 50)  # body truncated: declares 100, provides 50

# 13. Entry count past the limit: three empty files; the limit is 2. The
#     archive is well-formed; the streaming reader's maxEntryCount limit stops
#     it (the one-shot reader has no limit support).
case("limit-entry-count.tar",
     make_header(name=b"f0", size=0)
     + make_header(name=b"f1", size=0)
     + make_header(name=b"f2", size=0)
     + terminator())

# 14. Name length past the limit: one file whose name is 20 bytes; the limit
#     is 10.
case("limit-name-length.tar",
     make_header(name=b"a" * 20, size=0) + terminator())

# 15. Total size past the limit: two files of 100 bytes each (200 total); the
#     limit is 150.
case("limit-total-size.tar",
     make_header(name=b"f0", size=100) + padded(b"a" * 100)
     + make_header(name=b"f1", size=100) + padded(b"a" * 100)
     + terminator())


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, data in sorted(CASES.items()):
        path = os.path.join(OUT, name)
        with open(path, "wb") as fh:
            fh.write(data)
        print(f"{name}: {len(data)} bytes")
    print(f"wrote {len(CASES)} archives to {OUT}")


if __name__ == "__main__":
    main()
