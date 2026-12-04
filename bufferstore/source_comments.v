// SPDX-License-Identifier: GPL-3.0-or-later
module bufferstore

// Exact production Rust comment tokens, pinned to 1ee5d079e0c70319134f3579db345be210b808bb.
// Source line 33
/// A set of open buffers.

// Source line 50
// List of ongoing project search chunks from our remote host. Used by the side issuing a search RPC request.

// Source line 52
// Monotonously-increasing handle to hand out to remote host in order to identify the project search result chunk.

// Source line 54
// Used by the side running the actual search for match candidates to potentially cancel the search prematurely.

// Source line 245
// retain buffers sent by peers to avoid races.

// Source line 389
/// `old_file` is given when saving the buffer to a new path, holding the file the buffer had

// Source line 390
/// before, if any.

// Source line 444
// Report the new path before the save, so that observers like language servers know

// Source line 445
// the document by its new path when they learn about the save.

// Source line 758
// Check if the file should be read-only based on settings

// Source line 845
/// Creates a buffer store, optionally retaining its buffers.

// Source line 951
// Record the fact that the buffer is no longer loading.

// Source line 1173
// Wake up all futures currently waiting on a buffer to get opened,

// Source line 1174
// to give them a chance to fail now that we've disconnected.

// Source line 1343
// TODO(max): do something

// Source line 1344
// client

// Source line 1345
//     .send(proto::UpdateStagedText {

// Source line 1346
//         project_id,

// Source line 1347
//         buffer_id: buffer_id.into(),

// Source line 1348
//         diff_base: buffer.diff_base().map(ToString::to_string),

// Source line 1349
//     })

// Source line 1350
//     .log_err();

// Source line 1924
// Only applies for empty rope or a single line with no trailing newline.
