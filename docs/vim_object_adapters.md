# Rank 67: Vim text object adapters

`vimobject` translates `crates/vim/src/object.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Production occupies lines 1–1944;
the inline test module at 1945–4113 is excluded. All 44 production function
bodies, 100 comments, 19 macro sites, 76 closure expressions, 11 derives and
25 action registrations have source-indexed mappings. The duplicate BackQuotes
registration in the pinned source is retained.

## Ownership

Compile with V `-ownership`. `Snapshot`, `SyntaxBuffer`, `SyntaxNode`,
`ActionRegistry`, schemas and action descriptors own their strings and arrays.
Their explicit `IClone` support creates independently retained snapshots.
All text-object algorithms borrow complete snapshot owners. Syntax cursors use
integer indices into the borrowed node arena; they cannot leave references to
temporary nodes in returned ranges. Returned ranges contain scalar coordinates.

Rust's `Copy` Object enum contains only a tag and boolean payloads. The V Object,
selection coordinates, delimiter ranges, tree layers and excerpt records keep
those copy semantics. `object_equal` and `action_equal` compare only the active
payload, so unused fields of the flattened V representation do not affect
equality. Rust `&mut Selection` and `&mut Vim` become exclusive V `mut` arguments.

Synchronous iterator and predicate closures are lowered into loops, typed
predicate functions and mutable scalar scanner state. A classifier is borrowed
from an independently owned snapshot selected at the original cursor, including
when a repeated word object crosses a language boundary. No async operation
exists in this source file, and no borrowing closure escapes a call.

The native registration boundary consumes `ActionRegistry implements Owned`.
The registry owns its descriptor array and transfers once to the host. This
makes the ownership contract explicit for the pinned compiler instead of
depending on how it infers ownership of a bare array parameter. The six negative
fixtures verify moves of snapshots, syntax buffers, registrations and Vim state,
plus moving/reassigning a snapshot during a live borrow.

The pinned compiler rejects copying a scalar range directly through a nested
borrowed owning node projection. `node_range` rebuilds the two integer fields
into a Copy range; no ownership check is disabled and no unsafe pointer cast or
compiler patch is used.

## Native dependency contracts

| Boundary | Host responsibility | Decisions performed in V |
|---|---|---|
| `Snapshot.display` | Supply the existing `vimmotion.DisplaySnapshot`, its UTF-8 text and position-specific classifiers; replace its projection adapter for shaped/folded/wrapped display coordinates | Original-cursor classification, scalar iteration, all object boundaries, clipping calls and whitespace handling |
| `SyntaxBuffer.brackets` | Supply language-query bracket pairs in their native iterator order | Delimiter validation, innermost pair choice, exact-match expansion, same-line cover/next selection and fallback |
| `SyntaxBuffer.nodes` and `layers` | Supply immutable tree-sitter node byte ranges, kinds, parent IDs, ordered children and syntax layers | Deepest-node traversal, matching tag names, selection expansion, argument parent coverage, sibling scans and comma inclusion |
| `SyntaxBuffer.objects` | Supply merged text-object captures in source query order for the frozen syntax tree | UTF-8 query widening, capture filtering/sorting, inner/around fallback and empty-inner behavior |
| `Snapshot.excerpts` | Supply ordered coherent global/buffer byte ranges referencing owned buffers; preserve buffer text and display projection | Single-excerpt validation, local-offset conversion and clipping results to visible excerpt content |
| `Host.register_actions` | Consume the registry and register its 25 descriptors with GPUI; route native callbacks through `Vim.dispatch_action` | Action order, kinds, default-false fields, payload restrictions and duplicate registration |
| `Host.command` | Implement sibling `normal_object`, `visual_object` and `push_operator` operations | Mode routing, count consumption, opening flags, comment's implicit around operator and insert/replace suppression |
| `BooleanField`, `ObjectSchema` and action descriptors | Parse actual JSON into typed fields and render native JSON Schema/GPUI Action metadata | Required Object booleans, unknown/duplicate field rules, action defaults, snake-case enum tags and active-payload equality |
| `PointDebugHost` | Format a native DisplayPoint using the external Rust-compatible Debug contract | Candidate record labels, field order and offset-range structure |

Missing GPUI, Vim-operation and Debug handlers return explicit errors. An absent
syntax tree or bracket query produces `none`, as the source does when the
language provides no such data. The module does not invent a text-only parser
for syntax-dependent HTML tags, arguments or closest-pair objects.

The supplied excerpt model represents linear main-buffer excerpt spans. A
native integration must project diff/inlay/deleted regions into coherent
snapshot coordinates before invoking this module, and must not represent a
deleted-region position as main-buffer text. Cross-excerpt selections return
`none`. Display adapter callbacks execute synchronously and must only access
state alive for the call; a native integration retaining an opaque callback
context must keep its owning lease alive with the snapshot.

## Deliberately preserved source details

Word counts distinguish punctuation units unless `ignore_punctuation` is set.
Counted `iw` uses the source whitespace expansion routine, including its
preceding-whitespace fallback. First-word handling preserves the original
indentation test. Subwords use `._-` separators and the repository's pinned Rust
Unicode property data rather than byte/ASCII case tests.

Around quotes prefer trailing horizontal whitespace, then preceding whitespace.
The forward-opening marker fallback retains the source's lack of a newline
guard. Multiline inner brackets trim whitespace only if the body contains a
non-whitespace character. Closest-pair expansion changes `mim` to `mam` without
expanding outward; other exact selections expand to the enclosing pair.

Sentence terminators accept only the source's ASCII space/tab/newline set after
punctuation/fillers, while general whitespace expansion uses Unicode. Paragraph
objects exclude their trailing newline and preserve blank-at-EOF failure and
preceding-paragraph fallback. Indent objects compare spaces and tabs separately
and skip blank lines during both scans.

HTML tags read names using Unicode alphanumeric characters plus `:`, `-`, `_`
and `.`. Argument selection follows the native syntax siblings instead of
splitting text on commas, preserving nested expressions, separators and the
first/last argument cases.

## Validation

`scripts/test_vim_object.sh` runs focused original V behavior checks.
`scripts/check_vim_object_ownership.sh` verifies diagnostics at the intended
fixture file and line, then compiles and executes an imported-module positive
clone/borrow/Copy control. The shared batch build compiles every production body
with `-no-skip-unused -shared`. Source inventory checks prove coverage and exact
comment retention; they do not establish equivalence to the complete native
Zed editor/runtime. See `vim_object_validation.json` and the batch validation
record for measured results and hashes.
