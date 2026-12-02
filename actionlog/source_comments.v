// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module actionlog

// action_log.rs:L20:C001
// /// Stores undo information for a single buffer's rejected edits

// action_log.rs:L28:C002
// /// Tracks the buffer status for undo purposes

// action_log.rs:L32:C003
// /// Buffer was created by the agent.

// action_log.rs:L33:C004
// /// - `had_existing_content: true` - Agent overwrote an existing file. On reject, the

// action_log.rs:L34:C005
// ///   original content was restored. Undo is supported: we restore the agent's content.

// action_log.rs:L35:C006
// /// - `had_existing_content: false` - Agent created a new file that didn't exist before.

// action_log.rs:L36:C007
// ///   On reject, the file was deleted. Undo is NOT currently supported (would require

// action_log.rs:L37:C008
// ///   recreating the file). Future TODO.

// action_log.rs:L43:C009
// /// Stores undo information for the most recent reject operation

// action_log.rs:L46:C010
// /// Per-buffer undo information

// action_log.rs:L50:C011
// /// Tracks actions performed by tools in a thread

// action_log.rs:L52:C012
// /// Buffers that we want to notify the model about when they change.

// action_log.rs:L54:C013
// /// The project this action log is associated with

// action_log.rs:L56:C014
// /// An action log to forward all public methods to

// action_log.rs:L57:C015
// /// Useful in cases like subagents, where we want to track individual diffs for this subagent,

// action_log.rs:L58:C016
// /// but also want to associate the reads/writes with a parent review experience

// action_log.rs:L60:C017
// /// Stores undo information for the most recent reject operation

// action_log.rs:L62:C018
// /// Tracks the last time files were read by the agent, to detect external modifications

// action_log.rs:L67:C019
// /// Creates a new, empty action log associated with the given project.

// action_log.rs:L258:C020
// // If the buffer had been edited by a tool, but it got

// action_log.rs:L259:C021
// // deleted externally, we want to stop tracking it.

// action_log.rs:L270:C022
// // If the buffer had been deleted by a tool, but it got

// action_log.rs:L271:C023
// // resurrected externally, we want to clear the edits we

// action_log.rs:L272:C024
// // were tracking and reset the buffer's state.

// action_log.rs:L417:C025
// // If the committed edit matches the unreviewed

// action_log.rs:L418:C026
// // edit, assume the user wants to keep it.

// action_log.rs:L532:C027
// /// Track a buffer as read by agent, so we can notify the model about user edits.

// action_log.rs:L544:C028
// // We don't want to share read times since the other agent hasn't read it necessarily

// action_log.rs:L555:C029
// /// Mark a buffer as created by agent, so we can refresh it in the context

// action_log.rs:L567:C030
// // We don't want to share read times since the other agent hasn't read it necessarily

// action_log.rs:L578:C031
// /// Mark a buffer as edited by agent, so we can refresh it in the context

// action_log.rs:L590:C032
// // We don't want to share read times since the other agent hasn't read it necessarily

// action_log.rs:L609:C033
// // Ok to propagate file read time removal to linked action log

// action_log.rs:L729:C034
// // Capture the agent's content before restoring existing file content

// action_log.rs:L756:C035
// // For a file created by AI with no pre-existing content,

// action_log.rs:L757:C036
// // only delete the file if we're certain it contains only AI content

// action_log.rs:L758:C037
// // with no edits from the user.

// action_log.rs:L784:C038
// // Not sure how to disentangle edits made by the user

// action_log.rs:L785:C039
// // from edits made by the AI at this point.

// action_log.rs:L786:C040
// // For now, preserve both to avoid data loss.

// action_log.rs:L787:C041
// //

// action_log.rs:L788:C042
// // TODO: Better solution (disable "Reject" after user makes some

// action_log.rs:L789:C043
// // edit or find a way to differentiate between AI and user edits)

// action_log.rs:L807:C044
// // Clear all tracked edits for this buffer and start over as if we just read it.

// action_log.rs:L862:C045
// // Capture the agent's text before we revert it (for undo)

// action_log.rs:L928:C046
// // Clear any previous undo state before starting a new reject operation

// action_log.rs:L954:C047
// // Store the undo information if we have any

// action_log.rs:L975:C048
// /// Undoes the most recent reject operation, restoring the rejected agent changes.

// action_log.rs:L976:C049
// /// This is a best-effort operation: if buffers have been closed or modified externally,

// action_log.rs:L977:C050
// /// those buffers will be skipped.

// action_log.rs:L986:C051
// // Skip if the buffer entity has been deallocated

// action_log.rs:L1022:C052
// /// Returns the set of buffers that contain edits that haven't been reviewed by the user.

// action_log.rs:L1033:C053
// /// Returns the total number of lines added and removed across all unreviewed buffers.

// action_log.rs:L1038:C054
// /// Iterate over buffers changed since last read or edited by the model

// action_log.rs:L1153:C055
// // Push all the old edits that are before this new edit or that intersect with it.

// action_log.rs:L1179:C056
// // This edit doesn't intersect with any old edit, so we can apply it to the old text.
