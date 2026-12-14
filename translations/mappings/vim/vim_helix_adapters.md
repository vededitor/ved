# Helix translation and native boundaries

Rank 50 translates all **50 production function bodies** in
[`crates/vim/src/helix.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/vim/src/helix.rs)
at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The complete file
contains 176,341 bytes and 4,959 lines. Production occupies lines 1–1,936,
74,421 bytes; the inline test module at lines 1,937–4,959 is excluded under
the existing `top 200.txt` rule. All **117 production comments** are retained
verbatim in `vimhelix/source_comments.v`, with adapted explanations alongside
the V implementation. The map also records four macros, 22 action registrations
and their five explicit registration closures.

## Executed source behavior

All source-local decisions execute in V. The module implements Helix normal and
selection motion, inclusive cursor and anchor adjustment across direction
changes, word/subword range scanning, count handling, character finds,
document and line-end special cases, yanking, insertion and append state,
line selection, newest-selection retention, whitespace trimming and its fallback,
register replacement, grapheme-based replacement, substitution, search setup and
completion, search-selection extension, and word-jump UI construction.

The word scanners keep their classifier from the initial cursor position,
including across injected-language boundaries. Backward subword scanning reverses
the camel-case comparison exactly as the source requires. `gg` uses its count as
a one-based buffer line and clamps it; `ge` ignores the count. Helix line-end
motions land on the final character, and forward selection mode adjusts before
its common inclusive expansion so it does not select the newline accidentally.

The jump implementation detects Unicode alphanumeric/underscore candidates of
at least two characters, respects half-open cursor/range exclusions, merges
overlapping exclusion ranges, and alternates forward and backward targets. It
caps labels at 676 (`aa` through `zz`). Font fitting retains the four-glyph
monospace probe, 0.5-pixel tolerance, 16-character hidden-prefix limit,
32-character leading-whitespace limit, two-pixel gap between tokens, trailing
whitespace separation, full-scale line-end rule, and the source's 0.99 adjustment
when a label must shrink. The upstream minimum label scale is currently 1.0.

`Mode::has_selection` from the sibling state module includes **HelixNormal** as
well as the visual and HelixSelect modes, because its cursor represents a
one-character selection. Jump collection preserves that distinction.

## Ownership and API shape

Build with `-ownership -enable-globals -nocache -no-parallel`. `Vim`, `Editor`,
display snapshots, append/search state, registers, edits, jump UI data and native
commands own their stored data. Public motion entry points consume the existing
`vimmotion.Motion`; whole-owner readers use `&Type`, and mutations use `mut`
parameters. Points, byte offsets, goals, labels containing only scalar fields,
and boundary-predicate environments retain Rust's copyable-value behavior.

The source's methods are exported ordinary functions with explicit state
parameters, for example:

```v
vimhelix.helix_normal_motion(mut vim, movement, none)
vimhelix.helix_select_motion(mut vim, movement, count)
vimhelix.helix_replace(mut vim, &replacement)!
```

This shape uses the validated compiler's reliable function cleanup and owning
return metadata. It avoids the imported-module method defect documented in the
preceding batch. Optional owning values use zero-or-one arrays, and extraction
transfers through `pop()`. Explicit clones retain independent snapshots or shared
native leases. There are no `unsafe` blocks, compiler patches, manual-free
attributes, or ownership-check suppression.

Synchronous Rust closures become explicit contexts and free helper functions.
For example, `Boundary` stores the predicate's two captured booleans, while the
scanner borrows a complete `WordClassifier`. The map lists helpers containing
source closure bodies so the lowering remains traceable.

## Display snapshots, selections and editing

The translation reuses `vimmotion.DisplaySnapshot`, `Motion`, points, selection
goals, UTF-8 indexing, projection callbacks, and exact Rust Unicode 18 property
tables. The new `Selection` record adds Editor's stable selection ID, preserving
newest-selection behavior independently of spatial order.

`Editor` is a materialized snapshot of the native editor state. The caller
synchronizes its adjusted/display selection coordinates, layout, viewport,
read-only state, style and adapters before an action, and applies the resulting
state back to the editor. Native selection normalization/merging and GPUI
notification remain Editor responsibilities. The local plain editor is an
explicit unfolded, unwrapped text model for executable standalone use.

| Adapter | Required contract |
| --- | --- |
| `vimmotion.ProjectionAdapter` | Convert display/buffer positions, resolve native anchors, and honor folds, wraps, inlays and bias. See the rank-46 adapter guide. |
| `EditorAdapters.anchor` | Return a stable native anchor with the requested left/right bias, retaining identity through edits. |
| `EditorAdapters.edit` | Consume a batch of byte-range edits and the anchors to resolve; transact against the current snapshot, then return a new snapshot and one resolved byte offset per supplied anchor, in the same order. |
| `EditorAdapters.grapheme_count` | Return the native snapshot's grapheme count for the exact byte range. Missing segmentation returns an explicit error; the port never substitutes scalar or byte counting. |

The default `new_editor` installs a plain text edit adapter. It applies sorted,
non-overlapping UTF-8 edit ranges, rebuilds the text snapshot, and resolves the
**left-biased anchor-before positions** requested by this source's edit callers.
It preserves the original selection orientation and empty/nonempty distinction
when restoring replacement selections. CRLF and isolated CR normalize to LF,
matching `text::LineEnding::normalize`. A small executable sibling adapter
implements `helix/paste.rs::replacement_texts`, including repeated final
clipboard entries and entire-line separator rules.

### Plain anchor scope

`plain_anchor` stores a current byte offset with identity zero. It does not encode
bias or provide a persistent edit-tracking identity. All current `commit_edits`
callers request left-biased anchors, which the plain edit adapter resolves for
that one transaction. Right-biased anchors in jump overlays and append state
are valid as positions in the current plain snapshot only. They must not be
treated as native persistent anchors after subsequent edits. Asynchronous search
and native jump/append integration must install native anchor/projection and
transaction adapters, with the host retaining the associated editor/buffer.

Hosts with syntax captures, language-injection spans or nontrivial projections
must return appropriately updated snapshots from their transaction adapter.
The plain adapter does not parse languages or rebuild a native display map.

## Native Vim actions and GPUI

`Host.register_actions` receives the owned descriptor array in source order.
Native callbacks construct `ActionInput` and call `dispatch_action`. The
descriptor for sibling `HelixPaste` retains its `before` payload. The two
duplicate-selection closures consume the count before forwarding. The three
surround closures clear the operator stack, then push the appropriate operator;
replacement starts with an absent replacement character.

`Host.command` consumes commands for native register access/yanking/copying,
sibling paste and duplicate-selection operations, mark jumping, and jump UI
installation/removal. The default handler returns a named missing-adapter error.
The host must implement those sibling operations, synchronize their editor/Vim
state, and retain any command it queues. A successful jump-overlay installation
is required before the local jump operator is pushed. `context_id` routes a
synchronous call; it is not a native ownership token.

`TextSystem` supplies line layout, glyph advances and fallback glyph layout
widths. Font ID, font size and label color come from the editor's current style.
Empty strings have zero width locally. Failed glyph advances fall back to the
native layout-width callback. A missing text system fails explicitly; no font
metrics are fabricated for native UI work.

## Asynchronous search

`SearchAdapter.request` represents the existing pane/BufferSearchBar operations
individually: inspect, show, select query, focus, clear replacement, set regex and
case options, restrict to the selection, select a match, and activate the current
match. Its reply distinguishes an absent bar, an unsuccessful `show`, an absent
active match, and an optional receiver. A successful `select_match` supplies the
editor's resulting selections; HelixSelect then combines prior and current
anchor ranges locally.

A `within_selection` reply can transfer one receiver lease and one temporary
strong target lease. The continuation retains the receiver and downgrades the
target. The native host keeps its own strong search-bar owner. `SearchLease`
uses `sync.arc`, and its resource release callback runs exactly once when its
last strong owner disappears. For a pending receiver, that release callback
must close/cancel the native receiver. Search-state dismissal subscriptions,
when installed by the host, likewise belong to their containing state.

The host calls `poll_search_continuations` on its UI executor. Pending results
retain the continuation; successful completion upgrades the weak target before
activating the current match; cancelled completion performs no activation.
Dropping the target prevents its later upgrade. Dropping the Vim state releases
its retained receivers. No detached V thread is used, and the missing poll
adapter reports an error rather than inventing completion.

## Verification

`scripts/record_vim_helix_translation.py` verifies the exact pinned source hash
and regenerates the 50-function map, 117-comment ledger and macro/action records.
The full native library gate uses `-shared -no-skip-unused` together with the
ownership flags. `-no-skip-unused` is required to emit every production body;
`-shared` alone does not disable unused-function removal. The resulting native
library contains all 50 primary translated function symbols. This compilation
gate is separate from the runtime coverage of the focused suite.
`scripts/test_vimhelix.sh` runs the focused behavior suite and real standalone
example. `scripts/check_vimhelix_ownership.py` requires five negative fixtures to
fail at their intended file and line, plus a native positive borrowed-read/clone
control with exact final release. The batch sanitizer script runs the same suite
with GCC AddressSanitizer and `-gc none` and rejects guarded V double-free
diagnostics as well as sanitizer failures.

Exact commands, compiler hash, outcomes and remaining integration limits are
recorded in `vim_helix_validation.json`, `vim_helix_ownership_validation.json`
and the shared batch validation record. The example runs translated logic; it
does not launch a graphical editor.
