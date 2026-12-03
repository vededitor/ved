# Ranks 38, 40 and 42: translation and validation

> Historical record: compiler versions, syntax, workarounds and results below
> describe the original validation. Current builds use the latest upstream V
> and apostrophe lifetimes; see the [compiler setup instructions](../README.md#compiler-bootstrap).

The three sources were translated in parallel from Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`, the revision recorded in
[`top50.txt`](<../top 200.txt>). This batch adds `languagebuffer`, `lspcommand` and
`editorsplit`, bringing the repository to 35 ranked source files in 34 V modules.

A subsequent parallel review of commit `51ad14c` corrected the split toolbar's
layout/text-size metadata and the final release of an optional call-hierarchy
command item. It also corrected the buffer map's summary of borrowed cursors
versus owning yielded values. Rank 38's V source and tests remain unchanged;
its recorded hashes still match. The changed rank-40 and rank-42 modules were
validated again, and the combined example was rebuilt against the updated code.

## Source coverage

| Rank | Rust source | V module | Function bodies | Trait declarations | Preserved prefix comments |
| --- | --- | --- | ---: | ---: | ---: |
| 38 | `crates/language/src/buffer.rs` | `languagebuffer` | 251 | 12 | 535 |
| 40 | `crates/project/src/lsp_command.rs` | `lspcommand` | 319 | 9 | 40 |
| 42 | `crates/editor/src/split.rs` | `editorsplit` | 79 | 0 | 40 |
| Total | | | 649 | 21 | 615 |

The inventories distinguish executable bodies from bodyless trait declarations.
Rank 38 excludes 17 test helpers and its trailing Rust test module; rank 42
excludes eight test helpers and its trailing test module. Prefix comments inside
excluded helpers remain in the comment ledgers. Rank 42's 40 comments therefore
include 16 production comments and 24 excluded-helper comments. Rank 40 contains
no excluded test helpers or inline test module.

The exact source hashes, boundaries and mappings are recorded in
[buffer provenance](language_buffer_upstream.json),
[buffer mapping](language_buffer_translation_map.json),
[LSP provenance](lsp_command_upstream.json),
[LSP mapping](lsp_command_translation_map.json),
[split provenance](editor_split_upstream.json), and
[split mapping](editor_split_translation_map.json).

Each module includes an indexed `source_comments.v` ledger. The shared checker
compares every comment's text and order with the pinned source inventory and
requires a real V declaration for every production mapping. This structural
audit is separate from the behavior and lifetime tests.

## Ownership mapping

All target builds use `-ownership -enable-globals -nocache -no-parallel`.
Owning strings, collections, DTOs and continuation state move by value.
Shared files, languages, buffers, servers, settings, caches and native entities
retain actual `sync.arc.Arc` owners. Weak callbacks and cancellation tickets use
`arc.Weak`; a numeric native ID only routes calls and releases.

Public borrowed views retain an explicit reference to their owner. `TextView`
keeps its `TextSnapshot` borrowed, `BufferView` keeps its `BufferHandle` borrowed,
and `EditorRef` keeps its `SplittableEditor` borrowed. Explicit copy or retain
operations create independent owners. Public ownership fixtures test owner
moves, escaping views and permitted scoped use at their actual API call sites.

Buffer cursors borrow their snapshot. Their yielded values can outlive the cursor:
chunks retain the shared text allocation, selections retain their shared array,
diagnostics own copied payloads, and syntax results retain a selected DTO and
the native syntax registration. The port does not copy an entire buffer snapshot
for each yielded item. LSP language and server metadata accessors return explicit
owned copies; raw Arc payload getters are private to the module.

The pinned compiler loses some loans through raw reference returns and optional
borrowed views. The translated APIs use explicit owner fields and presence tags
where needed. Owning optional task and native-resource transfers use private
zero-or-one arrays and `pop()` when the compiler cannot safely transfer an
Option payload. The implementation keeps the original present/absent behavior;
it does not disable ownership checking. Module records document the observed
compiler failures and the final API forms.

One checker limitation remains: a moved receiver can evade detection when its
copy method is embedded in a chained call-result field expression. The
equivalent explicit copied-value assignment is rejected. Invalid examples were
compiled only, never executed. The strict public tests check the documented
API operations at exact filenames and lines; they do not establish universal
soundness of the experimental compiler. See the
[language-buffer compiler limits](language_buffer_compiler_limitations.md),
[LSP compiler constraints](lsp_command_compiler_constraints.md), and
[split-editor compiler limits](editor_split_compiler_limitations.md).

The split editor's hosted state keeps a weak self reference. The external native
entity registration owns the state; outward handles retain that registration.
This avoids a strong reference cycle. Its final-release test stores the actual
V state in the fixture registration and checks editor, split-state and
subscription releases, with scroll-anchor conversion before teardown.

## Text and protocol details

Character classification and lowercase conversion use the exact Unicode tables
from Rust 1.100.0, the Rust toolchain pinned by this Zed revision. The Python
generator decodes the Rust property and lowercase tables into V data. The
regression suite enumerates all 1,114,112 code-point slots for classification and
all 1,112,064 valid scalar values for lowercase conversion, then compares the
aggregate counts and reference digests. The source hash, counts and digests are in
[the Unicode record](language_buffer_unicode.json), and the source's MIT license
is preserved in [rust_unicode_LICENSE-MIT](rust_unicode_LICENSE-MIT).

Buffer helpers preserve UTF-8 byte offsets, chunk boundaries, indentation kinds,
tab stops and row-filter semantics. Word collection keeps the pinned Rust
behavior of emitting a word only when a delimiter is encountered, and its
digit-leading filter uses ASCII digits. Parsing retains incomplete foreground
progress, checks the live registry version after background work, and schedules
another parse when needed. A replacement reload cancels preceding work even
when the new request has no local file.

LSP commands retain their distinct capability checks, validation and wait order,
request versions, anchor biases and wire conversions. Source-specific behavior
is preserved, including the remote semantic-delta request restriction and the
pinned semantic-token and diagnostic decoding branches. Split diff callbacks
use a distinct inclusive range type; an edit at the final union point is covered
by a regression.

The split toolbar also preserves the source's layout and text sizing: horizontal
toolbar, vertical tooltip content, horizontal modifier-hint row, small hint
text and small modifier glyphs. These are explicit fields in the native UI
description. The render regression checks them in unified, pending-split and
realized-split states, including secondary-click settings behavior.

## Native and sibling-module boundaries

| Module | Dependencies supplied through typed adapters |
| --- | --- |
| `languagebuffer` | Lower text/CRDT state and history, syntax parsing and queries, filesystem/encoding, native entities, settings and task scheduling |
| `lspcommand` | Language servers, project/buffer readiness, workspace edits, sibling codecs, completion processing, signature help and transport |
| `editorsplit` | Native Editor, GPUI, Workspace, settings, buffer-diff engine and split-view services |

Default unavailable operations report named errors or explicit missing-adapter
panics. Local source algorithms execute in V. The adapter contracts describe
what a host must retain, what it may borrow during a call, and when a returned
result represents completed external work. See the
[buffer](language_buffer_adapters.md), [LSP](lsp_command_adapters.md), and
[split](editor_split_adapters.md) guides.

## Verification records

| Module | Native tests | AddressSanitizer tests | Invalid ownership programs rejected | Valid ownership programs accepted | Shared library |
| --- | ---: | ---: | ---: | ---: | --- |
| `languagebuffer` | 30 | 30 | 12 | 1 | Passed |
| `lspcommand` | 49 | 49 | 11 | 2 | Passed |
| `editorsplit` | 25 | 25 | 8 | 1 | Passed |
| Total | 104 | 104 | 31 | 4 | All three passed |

The language-buffer positive consumer also ran and read retained results after
the original cursor and snapshot were destroyed. Every negative ownership case
requires the intended diagnostic at its exact fixture filename and line;
unrelated errors cannot satisfy a rejection. The source checker passed for all
35 ranked files, and independent inventories matched all three pinned Rust
sources byte-for-byte. Recorded source hashes were checked again before push.

The combined example built and ran with these results:

```text
languagebuffer: indent=2; trailing_ranges=2; unicode_word=true; preview="first line"; more=true
lspcommand: Get code actions, supported=true, UTF-16 range bytes=1..5, file:///workspace/example%20zed.v
Editor split: 2 projected edits; 4 excerpt rows
```

The machine-readable batch record is
[`ranks_38_40_42_validation.json`](ranks_38_40_42_validation.json).
It consolidates the final module results, exact tested source hashes and the
three-module integration run. Detailed records are
[language_buffer_validation.json](language_buffer_validation.json),
[lsp_command_validation.json](lsp_command_validation.json), and
[editor_split_validation.json](editor_split_validation.json).

## Reproduction

Use the compiler pinned in [toolchain.json](toolchain.json): V 0.5.2 at
`947109a59b33200ab5e6e1c9f9a9eebba63628be`, with the recorded repository patches.
The validated compiler SHA-256 is
`014894e54a73dad42d1d507beff88be2d8a2d2d06fb7ad1041d8b34e3ad817d7`.
No compiler source changes were introduced for this batch.

This pin uses `^a` for named lifetimes. Upstream V changed the spelling to `'a`
in [`b3a25fb`](https://github.com/vlang/v/commit/b3a25fb854304f4b73dc17efa0d84784237cb45d).
The batch retains the existing repository toolchain and syntax. Its reference is
[the ownership documentation at the pinned compiler revision](https://github.com/vlang/v/blob/947109a59b33200ab5e6e1c9f9a9eebba63628be/doc/ownership.md).

```sh
export V_COMPILER=/absolute/path/to/v_ownership_serial
python3 scripts/check_translation.py
./scripts/build_ranks_38_40_42.sh
./scripts/test_languagebuffer.sh
./scripts/test_lspcommand.sh
./scripts/test_editorsplit.sh
./scripts/test_languagebuffer_asan.sh
./scripts/test_lspcommand_asan.sh
./scripts/test_editorsplit_asan.sh
python3 scripts/check_languagebuffer_ownership.py
python3 scripts/check_lspcommand_ownership.py
python3 scripts/check_editorsplit_ownership.py
```

Sanitizer builds add `-gc none`, GCC, `-fsanitize=address`, frame pointers and
debug information. They run with `ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`.
Native release and cancellation counts are asserted separately; this is not
a claim that leak scanning passed.

The focused integration imports all three requested modules and their existing
dependencies. It exercises local production operations without requiring a
native editor host. A complete graphical Zed runtime and the excluded Rust
test suites are outside these recorded checks.

The combined link required one dependency adjustment:
`multibuffer.NativeAnchorWait.drop` is now marked `@[markused]`. Generated
cleanup for its retained array referenced the destructor after the compiler
had omitted its declaration and body. The annotation retains that existing
destructor; its cancellation and resource-release logic is unchanged. The
three-module example compiled and ran successfully after this adjustment.

The full 34-module native application is not claimed as built. The previous
31-module attempt exited 137 at 5,039,364 KiB peak RSS in this workspace, as
recorded in [the preceding batch](ranks_32_34_36_validation.json). This batch's
module and focused integration results are recorded separately from that
historical memory limit.
