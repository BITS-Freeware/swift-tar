# Changelog

All notable changes to swift-tar are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.1] - 2026-12-27

Finishes the handwritten bad-archive cases so every one tests what its name
says and gives a case no other handwritten archive gives.

### Added

- **`TarError.truncatedPadding`** — the input ended in the middle of a file's
  content padding. The offset is where the padding starts (the end of the
  content). Thrown by both readers; `trunc-padding.tar` now gives it instead of
  `truncatedFileContent`.
- **`TarError.sizePastSource`** — a file declares a content size past the whole
  input the source can hold. Thrown by both readers; `huge-size.tar` now gives
  it instead of `truncatedFileContent`. See
  `docs/decisions/0008-huge-size-case.md` for the definition.
- **`non-octal-checksum.tar`** — the old `bad-checksum.tar`, whose checksum
  field held a non-octal digit (`invalidChecksumField`).
- Bad-archive cases for the `maxEntryCount`, `maxNameLength`, and `maxTotalSize`
  limits (`limit-entry-count.tar`, `limit-name-length.tar`,
  `limit-total-size.tar`), each with its limits object, case, and offset.

### Changed

- **`bad-checksum.tar`** now writes a well-formed octal checksum that is off by
  one, so the field parses but does not match, and gives `checksumMismatch` —
  a case no other handwritten archive gave before.

## [0.2.0] - 2026-12-26

Typed reader errors. **This is a source-breaking API change.**

### Changed

- **`TarError` is now an enum with one typed case per cause the readers
  detect**, replacing `TarError.malformed(String)`. Code that matched on
  `TarError.malformed` must switch on the typed cases instead. Every case that
  corresponds to an archive position carries the byte offset where the reader
  found the fault, exposed as `offset`; every case exposes a stable
  `caseName`. `description` reproduces the old message text, so message-based
  behaviour is preserved. The cause list is written once
  (`Sources/Tar/TarError.swift`) and thrown by both the one-shot `TarReader`
  and the streaming `TarStreamReader`, so the two cannot drift.
- **The writer's faults are a separate `TarWriteError` enum**
  (`Sources/Tar/TarWriteError.swift`); the writer no longer borrows the
  reader's error type.

### Added

- `Tests/Fixtures/bad-archives.json` names each entry's typed `case` and, for
  the handwritten archives, the byte `offset` both readers must report; the
  conformance test checks both readers give exactly that. Every handwritten
  archive gives a case of its own (a bad checksum is `invalidChecksumField`, a
  non-octal number is `invalidModeField`).
- The README documents the typed errors with a test-verified example
  (`ReadmeExamplesTests.testReadmeErrorExample`).
- `docs/decisions/0007-typed-errors.md` records the design.

## [0.1.1] - 2026-12-26

Closes the three gates the 0.1.0 review found the tests didn't actually check.

### Fixed

- **Streaming reader: negative content size.** A regular file declaring a
  negative size was silently accepted; the streaming reader now throws
  `negative file size`, matching the one-shot reader.
- **Streaming reader: truncated tail.** An archive cut off mid-header was
  treated as a clean end of input; the streaming reader now throws
  `truncated header block`, matching the one-shot reader. `BufferedSource`
  tracks a truncated tail so `hasMore()` cannot report a clean end after a
  partial read.

### Added

- **Handwritten malformed archives.** `scripts/gen-bad-archives.py` builds
  twelve hand-written malformed archives (bad checksum, non-octal number,
  negative size, huge size, truncation inside a header, inside content, and
  inside padding, a PAX record whose length disagrees with its text, a PAX
  record past the size limit, a sparse map out of order, a sparse map past
  the file size, and a long-name record with no entry after it) into
  `Tests/Fixtures/handwritten/`, recorded in `bad-archives.json` with their
  exact errors and checked through both the one-shot and the streaming
  reader.
- **Peak-memory gate.** `scripts/gen-memory-sample.swift`, a release-mode
  executable that streams a generated 1 GB archive (one 1 GB entry and
  100,000 small entries) and reads the process's peak resident memory from
  `getrusage(ru_maxrss)`, failing at 16 MiB or more over its baseline.
  `scripts/check.sh` runs it on both platforms. Replaces the old
  `testStreamingPeakMemoryUnder16MiB`, which recorded its own source's chunk
  size and could never fail.
- **Recorded fuzz run.** The 100,000-archive fuzz run (seed
  `0x5EED_2026_1211`, 122.2 s, 0 failures) is recorded in `docs/PERF.md`.

## [0.1.0] - 2026-12-12

First release. A dependency-free Swift library for reading and writing tar
archives in the POSIX ustar and pax formats and GNU tar's, including its long
names and sparse files, one-shot and streaming, with limits against hostile
archives and an extractor that never writes outside its folder.

### Added

- **Reader** (`TarReader`): reads ustar, v7, pax, and GNU archives, including
  GNU long-name (`L`) and long-link (`K`) records, PAX extended (`x`) and
  global (`g`) headers with every standard keyword, hard links, content
  padding, and the end of the archive. Mirrors Go's `archive/tar` dispatch.
- **Streaming reader** (`TarStreamReader`): reads from any `TarSource` in
  chunks of any size and yields one entry at a time, holding at most one block
  plus the current content piece. Enforces `TarLimits` (entry count, total
  size, name length, PAX record size) so a hostile archive is an error, never
  a crash or a hang.
- **Writer** (`TarWriter`): writes ustar, pax, and GNU archives, picking the
  representation that fits each entry (PAX records for long names and large
  numbers, GNU `L`/`K` long-name records, base-256 for negative values).
- **Streaming writer** (`TarStreamWriter`): writes entry content in pieces.
- **Safe extractor** (`TarExtractor`): extracts into a folder, refusing
  anything that would write outside it before it writes anything. Mirrors
  Python's `tarfile` data filter: refuses `..` escapes, absolute paths,
  absolute and outside link targets, and device files and FIFOs unless the
  caller allows them. Masks modes by a caller-set mask, preserves mtimes,
  never sets ownership.
- **Sparse files**: reads GNU and PAX sparse files (old-GNU sparse, PAX
  `GNU.sparse.*` 0.0, 0.1, and 1.0).
- **Conformance**: held to Python's `tarfile` and Go's `archive/tar` test
  archives, with a generated fixture set and a Go oracle.
- **Documentation**: README API guide with examples verified against the real
  API by a test, including a `.tar.gz` example; `docs/PERF.md` with
  release-mode benchmarks.

### Notes

- No compression inside the library, by design: pair it with a DEFLATE
  library for `.tar.gz`.
- Works on macOS, iOS, and Linux.
