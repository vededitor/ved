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
sequencing. Native multi-buffer/excerpt mapping, display wrapping, per-language
settings and project file lookup are sibling-module services. A host supplies
the projected selections, absolute file path, image parent directory, settings,
and `language_at` callback. `last_batch` preserves the exact edits, block
autoindent flag and original indent columns for the native Buffer edit adapter;
the in-memory buffer applies raw replacement text. Syntax-aware indentation
itself is external to this Rust source.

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
