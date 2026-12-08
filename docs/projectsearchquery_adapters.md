# Project search queries (rank 412)

The port covers all 43 production functions and 52 production comment tokens
from `crates/project/src/search.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`.

## Preserved behavior

The text and regex constructors retain line-ending normalization, ASCII text
matching, Unicode case-insensitive fallback, `\c`/`\C` overrides, whole-word
handling, local-buffer restrictions and legacy protocol pattern fields.
Search results retain byte ranges relative to a requested subrange. The
one-match-per-line filter resolves rows using the original buffer offset.

Replacement preparation resolves only the supported escape sequences and
delimits capture names followed by non-ASCII text. Replacement expansion uses
the complete line for lookaround context and retries the selected hit when the
surrounding line prevents the match. The behavior suite includes every edge
case in the pinned source's replacement tests, including numeric and Unicode
capture names, literal malformed braced references, optional captures, and
repreparing a changed replacement.

Streaming detection preserves the bounded byte window, overlapping pattern
suffix, line hints, complete-prefix UTF-8 validation, interrupted read retries,
early success after a complete matching line, and propagation of later I/O
errors when no completed matching line exists. Reader yielding is an explicit
executor hook.

## Ownership and external adapters

Queries own their input strings and matcher data. `with_replacement` consumes
the old query. Read-only projections borrow through named lifetimes. The
compiled native expression has one `Drop` owner behind `sync.arc.Arc`; clones
share the allocation and its destructor. The raw PCRE2 program has its own custom destructor; the surrounding regex
uses derived ownership cleanup for both that native owner and its capture-name
map. Match data is released with a local
`defer`, including error paths.

The external `fancy_regex` dependency is implemented by a PCRE2 adapter. It uses
UTF/UCP, multiline, CRLF-aware and case-insensitive settings. Capture names are
rewritten to PCRE2 identifiers while original numeric/Unicode names remain
available to replacement expansion. PCRE2 error messages and resource limits
are native-backend contracts; this is not a claim of identical acceptance or
backtracking limits for every possible `fancy_regex` expression.

`PathMatcher`, `BufferSnapshot`, `BufferHandle` and `Reader` are typed sibling
adapters. `PathMatcher.matches` is injectable for a full globset provider; its
default supports conventional `*`, `**`, `?` and character-class patterns.
The buffer adapter supplies owned text, a character-classifier callback and a
yield hook. Live buffer/entity access, all globset extensions and the async
executor are integration boundaries.

V cannot directly express `Result<Option<T>>` as a nested return wrapper here,
so `MatchDetection` and the private `CaptureResult` carry an option inside an
ordinary result. Borrowed optional projections use presence bits plus owned
storage, retaining the original `None` versus empty distinction.

The allocator's process-wide out-of-memory policy replaces Rust's recoverable
`Vec::try_reserve_exact` failure. The original capacity bound is checked before
extending the streaming window.

## Validation

Twelve focused behavior groups cover the source replacement tests, native
matching, protocol/path behavior, subrange row accounting, streaming chunk
boundaries, UTF-8 errors, I/O failures, explicit native destruction, descendant
map cleanup, and expiry of a Weak handle after the final Arc release. Ownership fixtures retain a borrowed
query view and reject reuse after a consuming replacement call. Batch receipts
record actual builds, normal execution and sanitizer results separately.
