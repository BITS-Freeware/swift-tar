# 0008. The huge-size case (M11)

## Context

`huge-size.tar` declares the largest size an 11-digit octal size field can hold
(8,589,934,591 bytes) and provides almost no content. Before M11 it gave
`truncatedFileContent`, the same case as `trunc-content.tar`, so the two
handwritten archives did not test what their names said. M11 requires it to give
a case of its own.

The ROADMAP offered two candidate definitions: a size past `maxTotalSize`, or a
size past what the source can hold when its length is known.

## Decision

`sizePastSource` is thrown when a file's declared content size is **past the
whole input the source can hold** — the source can never deliver that many
bytes, no matter how much of it is read.

- The one-shot reader knows the whole input (`data.count`), so it throws
  `sizePastSource` when the declared size exceeds `data.count`. This is precise
  and does not depend on any limit.
- The streaming reader reads from a `TarSource` that may be infinite, so it
  cannot know the total upfront. It throws `sizePastSource` when the content
  read fails because the source is exhausted (`BufferedSource.isExhausted()`)
  and the declared size exceeds every byte the source produced
  (`BufferedSource.totalProvided`). Once the source is exhausted,
  `totalProvided` is the whole input, so this matches the one-shot reader's
  check on the same archive.

This is distinct from the two neighbouring cases:

- `truncatedFileContent` — the content is genuinely short: the declared size is
  within what the input could hold, but the read runs out before the content is
  complete (`trunc-content.tar`).
- `truncatedPadding` — the content is complete but the padding block after it is
  cut off (`trunc-padding.tar`). The offset is where the padding starts.

The chosen definition ("past what the source can hold when its length is known")
was preferred over "past `maxTotalSize`" because `maxTotalSize` defaults to
unlimited and the handwritten archives do not set limits; a definition that
depends on a caller-set limit would not fire for the default reader.

## Consequences

- `huge-size.tar` gives `sizePastSource`, `trunc-content.tar` gives
  `truncatedFileContent`, and `trunc-padding.tar` gives `truncatedPadding`:
  three distinct cases, each thrown by both readers at the same offset.
- The streaming reader's check relies on the source being exhausted by the end
  of the content read, which holds for the finite sources the tests use. An
  unbounded source that never exhausts would not reach this case, which is
  correct: such a source could in principle hold any size.
