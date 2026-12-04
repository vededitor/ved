# Text rope translation

## Source and coverage

This module translates rank **132**, `crates/rope/src/rope.rs`, from Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The pinned file contributes **137
production functions and 65 production comments**. The source map records every
function, including generic trait declarations and repeated trait implementations;
`textrope/source_comments.v` retains every production comment with its Rust line
number. Inline Rust tests are excluded from the production inventory. The Zed
translation is GPL-3.0-or-later.

The module implements construction, chunk balancing, append, replace, slices,
forward cursors, byte and character iterators, line movement and iteration,
summaries, all byte/UTF-16/point conversions, clipping, formatting, and dimension
pair arithmetic. There are no unavailable operation stubs or native service
callbacks in this module. Required sibling `chunk`, point, and UTF-16 primitives
are concrete V implementations; the two 64-bit bitmap words preserve the source
production `u128` masks.

## Representation and ownership

Rust's persistent `SumTree<Chunk>` is represented by a real immutable
`sync.arc.Arc[RopeData]`. Its allocation owns the chunk array, each chunk's UTF-8
string, a flat text cache, and the aggregate summary. `Rope.clone()` retains that
same allocation. Mutations construct fresh chunk storage and release the previous
strong owner. This preserves snapshot isolation and all observable text and chunk
partition policies, with different performance: searches are linear in the chunk
count, mutations copy chunk storage, and snapshots share an entire immutable
allocation rather than independently shared tree nodes. Large insertion uses the
same UTF-8 partition algorithm serially; source `par_extend` scheduling is not
implemented as a platform service.

`Rope`, `Cursor`, `Chunks`, `Bytes`, `Lines`, and character/bitmap iterators are
actual owning types. Explicit `Drop` implementations release the real Arc or
owned buffers. Arc fields are dropped directly through their mutable storage;
they are not passed by value to a helper that could clone the field. Arrays and
strings owned by custom-drop structures are explicitly released.

Retained cursors and iterators own a cloned immutable rope snapshot. This avoids
relying on the compiler's aggregate-reference escape analysis. Direct borrowed
text accessors use apostrophe lifetimes, for example
`Rope.text['a]() &'a string`, so a direct reference cannot escape its owner.
Iterator results are independent owned strings/byte arrays, and remain valid after
the iterator is destroyed. `Cursor.suffix()` consumes its cursor. The additional
copies at those view boundaries are intentional and are tested under native
sanitizers. Text ownership is not simulated with unrelated scalar release tokens.

The ownership regression checks actual Arc counts from 1 through 5, releases and
mutates individual owners, reads surviving snapshots, and checks that a real Weak
reference can no longer upgrade after the final snapshot drops. Compile-negative
fixtures reject use after consuming a Rope and returning its borrowed text from
a local owner. The positive fixture exercises moves, clones, retained iterators,
consuming suffix, and reads after the originating owner has been dropped.

## Preserved edge behavior

Production chunks use a maximum of **128 bytes** and a minimum target of **64
bytes**. UTF-8 characters are never split. Append merges the first incoming chunk
only when the last existing or first incoming chunk underflows; two 64-byte chunks
remain separate. Prefixing, middle edits, cursor slices, and large insertions use
the same partition rules. The source test-only invariant assertion is available
as a public V check and also runs after mutations.

UTF-16 offset conversion preserves the source bitmap behavior at interior UTF-8
and surrogate positions. For a four-byte scalar, an interior UTF-16 surrogate
offset maps to the second UTF-8 byte; clipping is a separate operation. Unclipped
UTF-16 points use the source's floor-to-character-boundary rule. Byte point
columns count bytes, summaries' character counts count Unicode scalars, and UTF-16
columns count code units. Point addition and subtraction retain the source
row/column reset semantics. The longest-line summary retains the earliest row
when lengths tie.

`clip_offset` clips scalar boundaries. `clip_point` applies extended grapheme
boundaries to the current chunk-local line, including the source's ASCII fast
path and right-biased chunk lookup. Grapheme context deliberately restarts at a
chunk boundary, as it does in the pinned sibling `ChunkSlice`. The forward rules
and property tables are from the pinned **unicode-segmentation 1.13.3 / Unicode
17.0.0** dependency. All **766** independent extended-grapheme vectors shipped by
that dependency are exercised. `unicode_data/provenance.json`, `COPYRIGHT`, and
`LICENSE-MIT` retain the upstream identity, checksums, and MIT attribution. The
copied table generator is identified by its existing repository path in that
provenance record.

Chunk bitmap views shift the original masks without clearing bits beyond the
returned text's end, matching the source. Reverse chunk/byte iteration yields
chunks in reverse order while preserving the bytes inside each returned chunk;
reverse `Bytes.read()` reverses the copied bytes. Byte reads can begin inside a
UTF-8 character. Empty interior byte ranges can produce one empty chunk, and a
zero-length read advances only when that chunk is empty. Line iteration returns
the final empty line, including for an entirely empty rope. Range resets, seek
clamping, next/previous line offsets, and reversed iteration follow the source.

Rust `TextDimension` is expressed as V compile-time generic functions and methods.
The provided dimensions include byte counts, UTF-16 offsets, both point types,
full summaries, paired dimensions, and optional-valued `DimensionPair`. Both
coordinates advance together, comparison uses only the key, and absent optional
values propagate through pair arithmetic. Generic tests instantiate the supported
dimension combinations instead of relying on an uninstantiated declaration build.

Debug string escaping uses the existing repository's Rust **1.100.0 / Unicode
18.0.0** character-escape table, with its MIT attribution and exact provenance in
`unicode_data/debug_provenance.json`. This is a formatting-table dependency,
separate from the pinned editor grapheme segmentation dependency.

## Validation and reproduction

The managed, unmodified compiler is **V 0.5.2**, revision
`e35f54e0b45fc5cfdd5300b29e91a4e329649269`. Every production declaration is compiled
with `-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`. The
focused behavior suite checks Unicode summaries, partitioning, editing, offset
round trips, surrogate interiors, clipping, all pinned grapheme vectors, chunk
masks, arbitrary byte reads, lines, generic dimensions, owner lifetime, and
formatting. Behavior and positive-control binaries use both AddressSanitizer and
UndefinedBehaviorSanitizer; leak detection is disabled in the shared runner, so
the explicit Arc/Weak assertions supply the retained-owner release evidence.

From the repository root:

```sh
python3 scripts/audit_top200_batch_111_143.py ../zed-upstream --module textrope
python3 scripts/validate_top200_batch_111_143.py --module textrope --sanitizers
```

The validator creates a fresh compiler temporary directory for every invocation
and records commands, compiler revision, module fingerprint, exact-line negative
diagnostics, native exit status, and sanitizer logs under
`build/top200_batch_111_143/textrope/` and
`build/top200_batch_111_143/textrope_validation.json`. Generated build artifacts
are intentionally ignored by Git; the source map, tests, and fixtures are tracked.
