# Status

- **Current milestone:** M11 (Finish the bad-archive cases, 0.2.1) — done: every handwritten archive gives a case of its own; `checksumMismatch` reached; limit archives added; `v0.2.1` tagged.
- **Last done:** M11 — `bad-checksum.tar` now a valid octal off-by-one (`checksumMismatch`), old file kept as `non-octal-checksum.tar`; new `TarError.truncatedPadding` and `TarError.sizePastSource`, both thrown by both readers; `docs/decisions/0008-huge-size-case.md`; limit archives for the three limits; CHANGELOG 0.2.1; tag `v0.2.1` on `9880b21` (CI green on both platforms).
- **Next step:** swift-tar is complete; the only remaining item is moving the repository to BITS-Freeware (Needs the Maintainer).
- **Blocked on:** nothing.

## M11 progress

- **Checksum:** `bad-checksum.tar` writes a well-formed octal checksum off by one, giving `checksumMismatch` (a case no other handwritten archive gave). The old non-octal-checksum file is kept as `non-octal-checksum.tar` (`invalidChecksumField`).
- **Padding:** new `TarError.truncatedPadding`, thrown by both readers with the offset where the padding starts; `trunc-padding.tar` gives it instead of `truncatedFileContent`.
- **Huge size:** new `TarError.sizePastSource` (declared size past the whole input the source can hold), thrown by both readers; `huge-size.tar` gives it instead of `truncatedFileContent`. The one-shot reader checks `size > data.count`; the streaming reader checks source exhaustion plus `declared > totalProvided`. Definition in `docs/decisions/0008-huge-size-case.md`.
- **Limits:** added `limit-entry-count.tar`, `limit-name-length.tar`, `limit-total-size.tar`, each with its limits object, case, and offset (streaming-only, since the one-shot reader has no limit support).
- **Uniqueness:** all 16 handwritten archives give a distinct case; `bad-archives.json` names each case and offset and the test checks both readers (20 entries checked).

## M10 progress

- **Typed errors:** `TarError` is an enum with one case per cause the readers detect, each archive-position case carrying the byte offset; written once in `Sources/Tar/TarError.swift` and thrown by both readers. The writer's faults are a separate `TarWriteError`.
- **Offset consistency:** both readers agree on the offset for every fault; a truncation fault reports the end of the available input in both.
- **bad-archives.json:** each entry names its typed `case` and offset; the conformance test checks both readers.
- **Docs:** README error section with a test-verified example; `docs/decisions/0007-typed-errors.md`; CHANGELOG 0.2.0.

Older milestones (M0–M9): see `docs/LOG.md`.

## Needs the Maintainer

- Move the repository to BITS-Freeware (swift-tar is done and tagged `v0.2.1`).

## Log

- 2026-12-27: M11 done: tagged `v0.2.1` on `9880b21` (CI green both platforms); swift-tar complete.
- 2026-12-27: M11: finished the bad-archive cases (checksumMismatch, truncatedPadding, sizePastSource, limit archives), decision 0008, CHANGELOG 0.2.1.
- 2026-12-27: M10 done: tagged `v0.2.0` on `a664538` (CI green both platforms).
- 2026-12-26: M10: typed `TarError` cases with offsets, `TarWriteError`, bad-archives case+offset, README/decision/CHANGELOG.
- 2026-12-26: M9 done: tagged `v0.1.1` on `7e2658d` (CI green both platforms).
- Older log lines: see `docs/LOG.md`.
