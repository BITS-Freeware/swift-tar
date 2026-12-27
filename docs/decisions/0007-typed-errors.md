# 0007. Typed errors (M10)

## Context

Through 0.1.x every reader failure was `TarError.malformed(String)`. A caller
could only tell causes apart by matching message text, and two different faults
shared a message: a bad checksum and a non-octal number both gave "invalid tar
header". The same messages were also written out twice, once in each reader, so
the two could drift.

The 0.1.1 review (M9) closed the malformed-archive, memory, and fuzz gates but
left this API weakness. M10 replaces the string case with typed cases.

## Decision

`TarError` is now an enum with one case per cause the readers detect, written
once in `Sources/Tar/TarError.swift` and thrown by both the one-shot
`TarReader` and the streaming `TarStreamReader`. Every case that corresponds to
an archive position carries the byte offset where the reader found the fault.

- The cases are grouped by where the fault is found: the header block, the
  archive structure, content and special files, PAX records, merged PAX values,
  sparse maps, and limits.
- Each case exposes `caseName`, a stable identifier that never changes with the
  readable text, and `offset`, the byte offset (or `nil` for a case not tied to
  an archive position, such as `invalidPAXTime` which carries the record key
  instead).
- `description` reproduces the message text the readers used before, so a
  caller that matched on text keeps working and the conformance tests can still
  compare messages where an offset is not recorded.
- The writer's faults are not archive positions, so they are a separate
  `TarWriteError` enum in `Sources/Tar/TarWriteError.swift`. The writer no
  longer borrows the reader's error type.

### Offsets

The two readers agree on the offset for every fault:

- The one-shot reader tracks `offset` directly and passes the header block's
  offset into `TarHeader.decode` and `mergePAX`.
- The streaming reader tracks the absolute input position in `BufferedSource`
  (`currentOffset`, maintained as `bufferStart + bufferOffset`) and passes it
  into the same shared helpers.
- A truncation fault reports the end of the available input, not the start of
  the content: the one-shot reader reports `data.count`, the streaming reader
  reports `source.currentOffset` past the consumed bytes. Both land on the same
  value, which is where the fault is detected.

### The bad-archive list

`Tests/Fixtures/bad-archives.json` names each entry's typed `case` and, for the
handwritten archives, the byte `offset` both readers must report. The test
checks both readers give exactly that case and offset. Every handwritten
archive gives a case of its own: a bad checksum (`invalidChecksumField`) is not
shared with a non-octal number (`invalidModeField`).

## Consequences

- A caller can match on the typed case instead of message text, and read the
  byte offset of the fault.
- The cause list is written once; the two readers cannot drift.
- `description` keeps the old message text, so existing message-based behaviour
  (the conformance tests, the limit assertions) is preserved.
- This is a source-breaking API change for anyone matching on
  `TarError.malformed(String)`; it is the reason for the 0.2.0 version.
