# Prediction context retrieval

Complete production translation of `crates/edit_prediction_cli/src/retrieve_context.rs` at the pinned Zed revision. It preserves context-source expansion and first-seen deduplication, retrieval short circuits, LSP registration/debug-event sequencing, oracle refreshes, editable-context collection, file merging, excerpt coalescing, priority selection, progress messages, and the two-phase language-server wait using one shared timeout.

Excerpt merging preserves LF byte offsets, CR content, stable position ordering, overlapping rows, unterminated final lines, and malformed row-range fallback. Oracle targets preserve first-seen path order, rename/new/deleted-file handling and patch-local old-side hunk association. Rust line splitting is implemented explicitly.

`Host` describes the missing GPUI/project/prediction-store operations and asynchronous scheduler waits. Native implementations await those operations and feed subscription events through `dispatch_lsp_event`; the callback implements bounded-channel `try_send` behavior and progress updates. `DiffLineParser` is the missing zeta_prompt diff parser and supplies decoded paths and zero-based old ranges; quoting and hunk grammar remain its responsibility. The test parser is only a fixture. No source-local algorithm is replaced with a no-op host method.

Project, buffer, app, progress and task/subscription handles have native-resource leaf `Drop` wrappers with scalar IDs and release callbacks. Real Arc owners retain project/buffer state and excerpt/path storage; Weak controls verify last-owner release. Custom Drop wrappers contain no owning fields. Borrowed inputs remain usable; owned context/source/target collections transfer into the appropriate host operation. Native callback tests verify subscription and timeout cancellation on success and failure, progress lifetime and release of LSP registration before editable retrieval.

The source function map includes every production function, exact Rust owner and source line, all production ranges, and all original production comment tokens. Logic comments also accompany the relevant V implementation.
