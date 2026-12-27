# Status

- **Current milestone:** M11 (Finish the bad-archive cases, 0.2.1) — done: every handwritten archive gives a case of its own; `checksumMismatch` reached; limit archives added. Tagging `v0.2.1` next.
- **Last done:** M11 — `bad-checksum.tar` now a valid octal off-by-one (`checksumMismatch`), old file kept as `non-octal-checksum.tar`; new `TarError.truncatedPadding` (offset = padding start) and `TarError.sizePastSource` (declared size past the whole input), both thrown by both readers; `docs/decisions/0008-huge-size-case.md`; limit archives for `maxEntryCount`, `maxNameLength`, `maxTotalSize`; CHANGELOG 0.2.1.
- **Next step:** tag `v0.2.1` on a green-CI commit, then list "Move to BITS-Freeware" under Needs the Maintainer.
- **Blocked on:** nothing.

## M11 progress

- **Checksum:** `bad-checksum.tar` writes a well-formed octal checksum off by one, giving `checksumMismatch` (a case no other handwritten archive gave). The old non-octal-checksum file is kept as `non-octal-checksum.tar` (`invalidChecksumField`).
- **Padding:** new `TarError.truncatedPadding`, thrown by both readers with the offset where the padding starts; `trunc-padding.tar` gives it instead of `truncatedFileContent`.
- **Huge size:** new `TarError.sizePastSource` (declared size past the whole input the source can hold), thrown by both readers; `huge-size.tar` gives it instead of `truncatedFileContent`. The one-shot reader checks `size > data.count`; the streaming reader checks source exhaustion plus `declared > totalProvided`. Definition recorded in `docs/decisions/0008-huge-size-case.md`.
- **Limits:** added `limit-entry-count.tar`, `limit-name-length.tar`, `limit-total-size.tar`, each with its limits object, case, and offset (streaming-only, since the one-shot reader has no limit support).
- **Uniqueness:** all 16 handwritten archives give a distinct case; `bad-archives.json` names each case and offset and the test checks both readers (20 entries checked).

## M10 progress

- **Typed errors:** `TarError` is now an enum with one case per cause the readers detect (header block, archive structure, content and special files, PAX records, merged PAX values, sparse maps, limits), each archive-position case carrying the byte offset. `caseName` is a stable identifier, `offset` the byte offset, and `description` reproduces the old message text. The cause list is written once in `Sources/Tar/TarError.swift` and thrown by both the one-shot and the streaming reader. The writer's faults are a separate `TarWriteError`.
- **Offset consistency:** both readers agree on the offset for every fault. The one-shot reader passes the header block's offset into `TarHeader.decode` and `mergePAX`; the streaming reader tracks the absolute input position in `BufferedSource.currentOffset`. A truncation fault reports the end of the available input in both.
- **bad-archives.json:** each entry names its typed `case` and, for the handwritten archives, the byte `offset` both readers must report; the conformance test checks both readers give exactly that. Every handwritten archive gives a case of its own (bad checksum `invalidChecksumField`, non-octal number `invalidModeField`).
- **Docs:** README error section with a test-verified example (`ReadmeExamplesTests.testReadmeErrorExample`); `docs/decisions/0007-typed-errors.md`; CHANGELOG 0.2.0 names the source-breaking API change.

## M9 progress

- **Step 1 (malformed archives):** `scripts/gen-bad-archives.py` builds 12 hand-written malformed archives into `Tests/Fixtures/handwritten/` (committed with their output): bad checksum, non-octal number, negative size, huge size, truncation inside a header / inside content / inside padding, a PAX record whose length disagrees with its text, a PAX record past the size limit, a sparse map out of order, a sparse map past the file size, and a long-name record with no entry after it. Each is recorded in `bad-archives.json` with its exact error and checked through **both** the one-shot and the streaming reader. Two streaming-reader parity gaps surfaced and were fixed: a negative content size was silently accepted, and a truncated tail was treated as a clean end of input (`BufferedSource` now tracks a truncated tail).
- **Step 2 (peak memory):** deleted `testStreamingPeakMemoryUnder16MiB` (it recorded its own source's chunk size, so it could never fail). Added `scripts/gen-memory-sample.swift`, a release-mode executable that streams a generated 1 GB archive (one 1 GB entry and 100,000 small entries) and reads the process's peak resident memory from `getrusage(ru_maxrss)` (bytes on macOS, KiB on Linux), exiting non-zero at 16 MiB or more over its baseline. `scripts/check.sh` runs it on both platforms. Measured: ~0.6–0.9 MiB over baseline, well under the limit.

## M8 progress

- `README.md`: full API guide — installation, reading (one-shot and streaming), writing (one-shot and streaming), safe extraction with the refusal taxonomy, `.tar.gz` via the system Compression framework, and a performance pointer to `docs/PERF.md`.
- `Tests/TarTests/ReadmeExamplesTests.swift` (7 tests): every README example runs against the real API. The `.tar.gz` example is a real DEFLATE round-trip (`compression_encode_buffer`/`compression_decode_buffer` with `COMPRESSION_ZLIB`), guarded by `#if canImport(Compression)` so it runs on macOS and is skipped on Linux.
- `CHANGELOG.md`: Keep-a-Changelog format; the 0.1.0 entry lists the reader, streaming reader, writer, streaming writer, safe extractor, sparse files, conformance, and docs.

## M7 progress

- `scripts/gen-perf-sample.swift`: 200 MB mixed archive (24,276 entries), benchmarks write one-shot, write streaming, read one-shot, read streaming (memory), and read streaming from disk (`DiskSource`, real I/O). Size via `PERF_TARGET_BYTES`; scratch via `PERF_SCRATCH`.
- `scripts/perf-tarfile.py`: Python `tarfile` comparison on the same archive.
- `docs/PERF.md`: release numbers. Swift read ~3,500–3,950 MB/s vs Python ~570–747 (~5–6x); write ~2,600–2,950 vs ~274–299 (~9x).
- `scripts/check.sh`: quick mode (20 MB) by default; `PERF_FULL=1` for the full 200 MB.

## M6 progress

- `Sources/Tar/TarExtractor.swift` (333): two-phase validate-then-write; refuses `..` escapes, absolute paths, absolute/outside link targets, and specials (unless allowed); masks modes, preserves mtimes, never sets ownership; dirs/symlinks fixed `0o755`; dir mtime deferred until after children.
- `scripts/gen-unsafe-fixtures.py` + `Tests/Fixtures/unsafe-archives.json`: 10 unsafe cases + the fixture-tree oracle, each cross-checked against a real `extractall(filter="data")` (umask 0o022).
- `Tests/TarTests/TarExtractorTests.swift` (4 tests): unsafe refusals, fixture-tree oracle (62 entries), specials refusal, allowSpecials.
- `docs/decisions/0006-safe-extraction.md`: the design and mode/mtime rules.

## Needs the Maintainer

- Move the repository to BITS-Freeware (after M11 and `v0.2.1`).

## Log

- 2026-12-27: M11: finished the bad-archive cases (checksumMismatch, truncatedPadding, sizePastSource, limit archives), decision 0008, CHANGELOG 0.2.1.
- 2026-12-27: M10 done: tagged `v0.2.0` on `a664538` (CI green both platforms); swift-tar complete.
- 2026-12-26: M10: typed `TarError` cases with offsets (written once, thrown by both readers), `TarWriteError` for the writer, bad-archives case+offset, README/decision/CHANGELOG.
- 2026-12-26: M9 done: tagged `v0.1.1` on `7e2658d` (CI green both platforms); swift-tar complete.
- 2026-12-26: M9: 12 handwritten malformed archives (both readers), getrusage memory gate, 100k fuzz recorded; CHANGELOG 0.1.1.
- 2026-12-12: review of 0.1.0: bad-archives list, 1 GB memory test, and 100,000 fuzz run fall short of their gates; M9 added.
- 2026-12-12: M8 done: tagged `v0.1.0` on `7221932` (CI green both platforms); swift-tar complete.
- 2026-12-12: M8: README API guide + 7 example tests (incl. tested .tar.gz round-trip) + CHANGELOG.
- 2026-12-12: M7 performance: benchmark script, Python comparison, docs/PERF.md, quick mode in check.sh.
- 2026-12-12: M6 complete: fixture-tree oracle (62 entries), Linux stat fix, 74 tests.
- Older milestones (M0–M5): see `docs/LOG.md`.
