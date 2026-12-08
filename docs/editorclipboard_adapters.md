# Editor clipboard (#481)

All 17 production functions are translated: clipboard metadata, paste with or
without per-selection metadata, line distribution, full-line insertion,
Markdown URL wrapping, image selection/naming, cut/copy/indent trimming,
kill-ring coalescing and yank, diff dispatch, and standalone URL boundaries.
The comment archive preserves every source comment, including the completion
trigger truth table and the multi-cursor paste rationale.

## Ownership

`Editor` uniquely owns its UTF-8 text and selection arrays. `contents` returns a
named lifetime borrow. Clipboard strings and images are owned values; borrowed
clipboard input is copied only into the edit batch or into an asynchronous
image job that must outlive the clipboard. The batch consumes the source's
borrowed-or-owned edit text into owned storage because the public adapter can
retain it after this function returns. `IClone` is explicit on the Rust Clone
metadata and kill-ring values. Immutable snapshot helpers inspect optional
owned fields without moving them out of mutable owners.

The image job retains a real `sync.arc.Weak` editor lifetime and owns its image
bytes, filename and worktree path. Consuming completion performs image creation
before upgrading the weak editor, preserves failure propagation, and refuses
to update a different editor. The final strong editor owner releasing makes the
weak job expire.

## Imported boundaries

The concrete in-memory buffer implements UTF-8 byte offsets, rows/columns,
selection adjustment, replacement, indentation measurement and transaction
sequencing. Expanded cut ranges are coalesced before deletion, as the native
selection adapter does, while clipboard text and metadata retain every original
selection. Kill-ring display-range expansion also coalesces overlaps before
clipboard capture, matching native `move_with`, while its append eligibility
still uses the original selection count. Adjacent nonempty selections remain
distinct for clipboard capture; equal or overlapping cursor positions coalesce
after editing, as in the native selection collection.

Native multi-buffer/excerpt mapping, display wrapping, per-language settings,
and project lookup are callable `Editor` boundaries. Every callback borrows
`&Editor`, and `adapter_id` lets a native host identify its context. Defaults
retain the concrete single-buffer behavior:

| Callback | Result and source behavior | Single-buffer default |
| --- | --- | --- |
| `file_metadata(&Editor, Range)` | Returns an owned `FileRangeMetadata` containing optional absolute file path and optional buffer-relative inclusive rows for this selection. A range spanning buffers may resolve a path but no row range. `for_buffer` invokes it only when `project_available`, and suppresses rows when no path resolves. | Clones `file_path` and maps the selection to physical rows when `file_range_available`. |
| `display_line_end(&Editor, offset)` | Returns the projected byte offset at the end of the current displayed line, including a wrapped or folded line. `kill_ring_cut` calls it for an empty selection. | Returns the physical newline-based line end. |
| `next_display_line_start(&Editor, offset)` | Returns the projected byte offset at the start of the next displayed line. `kill_ring_cut` calls it if the selection remains empty after reaching the display-line end. | Returns the next physical line start, clipped to the end of the buffer. |
| `source_buffer_id_at(&Editor, offset)` | Resolves the text-anchor buffer at the first selection's start before any mutation. Failure aborts the cut. The resolved identity is stored and compared when deciding whether to append to the kill ring. | Returns `buffer_id`, or absence when it is zero. |
| `auto_indent_at(&Editor, offset)` | Resolves the language setting at the last selection's head for pastes carrying metadata. Pasting without metadata preserves the source's unconditional block-indent choice for nonempty text. | Returns `auto_indent_on_paste`. |

Display callbacks return valid UTF-8 byte offsets in the current projected
editor text; the native host supplies the display-map conversion and clipping.
File metadata transfers owned strings into the clipboard, so it remains valid
after the editor and native callback context are released. Callback results are
not inferred from the editor's global fallback path or buffer ID.

A host also supplies the projected selections, image parent directory, and
`language_at` callback. `last_batch` preserves the exact edits, block autoindent
flag and original indent columns for the native Buffer edit adapter; the
in-memory buffer applies raw replacement text. Syntax-aware indentation itself
is external to this Rust source.

`Services.url_links` is the typed linkify URL-only span adapter. The local
`is_standalone_url` algorithm requires the first link to cover the entire text.
The default returns no links until a host installs linkify. Worktree existence
and image creation are explicit callbacks; missing creation returns an error.
The host schedules an owned `ImagePasteJob` when paste returns one. Native
snippet parsing/insertion consumes `take_snippet`, preserving both tab stops
and every insertion range. Clipboard reads/writes, GPUI transaction/completion
notifications, and diff window dispatch are represented by owned inputs,
returned clipboard/diff values and recorded completion/transaction data. These
adapters make this module compilable without claiming native GUI/OS integration.

## Native-boundary validation

Focused behavior checks copy selections from separate excerpts to distinct
absolute paths and buffer-relative rows, preserve those owned paths after the
editor drops, and preserve a path with no rows for a range crossing buffers.
Other checks cut at a projected wrapped-line boundary, advance through a line
end, coalesce overlapping expanded kill ranges before capture, prevent kill-ring append across different resolved source buffers, abort
before mutation when anchor lookup fails, and resolve auto-indent using the
last selection's head while preserving metadata-free paste behavior. The
existing image-job liveness and overlapping expanded-cut regressions remain
covered. These run with the full batch17 ownership and sanitizer gate.
