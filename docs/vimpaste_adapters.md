# Vim paste integration boundaries

The translation preserves all three production functions from
`crates/vim/src/normal/paste.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Native editor, Vim global-register,
and GPUI operations are separate modules in Rust. This standalone module uses
an executable flat UTF-8 buffer and explicit adapters for those boundaries.

## Register reads and visual copies are synchronous

Install `Vim.register_reader` and `Vim.selection_copier` when connecting native
Vim state. Their signatures are:

```v
pub type RegisterReader = fn (vim &Vim, selected ?rune, mut editor Editor) ?Register
pub type SelectionCopier = fn (mut vim Vim, mut editor Editor, mode Mode)
```

`RegisterReader` must return an independently owned register snapshot. It runs
after the selected register is taken from Vim. In object and motion replacement,
it also runs after the selection expands, matching the editor-dependent native
read. The default clones an explicitly supplied in-memory register. Native
integration supplies global Vim settings, special/filename-register lookup and
system/primary clipboard access through this callback.

For a nonempty visual paste without `preserve_clipboard`, `SelectionCopier` runs
immediately after the register read and before the display snapshot and edits.
It receives the original editor text and selections, the original visual mode,
and exclusive access to Vim and Editor. The already-taken selected paste
register is `none`. Connect this callback to the sibling
`Vim.copy_selections_content` operation; do not defer it until after `paste`
returns. The callback may update register state while the original paste
snapshot remains valid. An absent callback fails explicitly instead of silently
discarding the copy.

At the pinned source revision, `normal/yank.rs:119` invokes `copy_ranges` with
`is_yank = false`; `state.rs:834` applies the resulting register effects. These
include replacing the unnamed register, recording single-line deletes in `-`,
rotating numbered delete registers for linewise or multiline content, and
following native clipboard policy. The yank register `0` is preserved for the
implicit-register replacement. These sibling algorithms remain native adapter
responsibilities; the translation now exposes their complete input and call
ordering. The focused tests install deterministic adapters and verify their
register effects and access to the original selection.

## Editing and anchors

The flat editor sorts edit indices by original byte offset and then source
index. Thus block fragments that clip to the same end-of-file insertion point
retain their original order. Indentation metadata is reordered with each edit.
The stored edit records own independent text strings.

A right-biased anchor at a boundary resolves after all zero-width insertions
at that boundary. This includes the source's `anchor_after(EOF)` behavior: all
extra block fragments must precede that anchor. A left-biased anchor remains
before the inserted batch. Tests cover two fragments and a larger equal-offset
batch, including cursor position and metadata order.

The adapter retains `block_indent_requested` and `original_indent_columns`, but
does not implement language-aware indentation. Native integration must apply
that operation before resolving native anchors. Native folds, wraps, display
layout and anchors across future unrelated transactions likewise require the
real editor implementation. Object and motion expansion hooks fail explicitly
until their sibling implementations are installed.

## Validation

Run the repository's focused gate with the latest unmodified compiler:

```sh
TMPDIR="$PWD/build/tmp" python3 scripts/validate_top400_batch2.py --module vimpaste
```

The gate audits pinned function/comment coverage, compiles all production
declarations with `-ownership -no-skip-unused`, runs the behavior tests, and
checks both an ownership-negative fixture and its positive control. The
translation record contains the actual compiler revision and validation result.
