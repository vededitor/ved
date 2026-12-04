# Read file tool

Rank 144 translates all 11 production functions in
`crates/agent/src/tools/read_file_tool.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The exact function map is
`readfiletool_translation_map.json`; all production comments are retained in
`source_comments.v`. Inline source tests are outside the ranking's scope.

The port preserves inclusive one-based ranges and clamping, streamed line
numbering across arbitrary UTF-8 chunks, Unicode character truncation at
2,000 characters, CRLF and final newline preservation, global skill reads,
project and symlink resolution, all four settings exclusion checks, directory
errors, image conversion, cancellation and file existence checks, outline
responses, action logging, agent position updates, Markdown rendering and
replay. The tool's source description and schema-field comments are retained.

## Runtime boundary

`Host` holds a real `sync.arc.Arc[Native]` with an owned state and typed
request/reply callback. Requests identify each external sibling service:
project path resolution, filesystem, settings, authorization, buffer/image
loading, outline generation, action log and event stream. The placeholder
callback returns an explicit unavailable error. It never fabricates successful
filesystem or authorization results. Native hosts must implement the
`open_buffer_or_cancel` request as the race between buffer loading and the
user cancellation signal. `BufferSnapshot` represents the borrowed text and
file-existence state obtained from the native buffer.

`run` consumes the input, retained `Arc[ReadFileTool]` and event host into a
single owned `ReadTask`. `complete` consumes that task, preserving source
ordering and returning owned content. The embedding scheduler drives task
completion; no native async GPUI runtime is claimed. Project and action-log
hosts remain shared owners through the task's tool Arc. Image payloads are
shared Arc strings. All helper text/chunk arguments are immutable borrows;
returned strings have independent owned storage. Two scalar mutable Rust
arguments in line formatting are grouped in a borrowed mutable `LineState`.

The standalone implementation of the external MarkdownCodeBlock adapter
matches the pinned helper: a fence longer than every internal backtick run,
then tag, newline, text, newline, closing fence and newline.

Production is built with `-ownership -W -gc none -no-parallel -cc gcc
-no-skip-unused -shared`. Focused tests cover chunk and Unicode boundaries,
range edges, skill CRLF, ordinary/ranged/outline/image responses, exclusions,
directory/symlink/cancel/missing errors, titles, replay and unavailable hosts.
The ownership fixtures reject task reuse after completion and accept two
independent tasks retaining explicitly cloned shared tool owners.
