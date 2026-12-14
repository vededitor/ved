// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module buffercodegen

// buffer_codegen.rs:L47:C001
// /// Use this tool when you cannot or should not make a rewrite. This includes:

// buffer_codegen.rs:L48:C002
// /// - The user's request is unclear, ambiguous, or nonsensical

// buffer_codegen.rs:L49:C003
// /// - The requested change cannot be made by only editing the <rewrite_this> section

// buffer_codegen.rs:L52:C004
// /// A brief message to the user explaining why you're unable to fulfill the request or to ask a question about the request.

// buffer_codegen.rs:L57:C005
// /// Replaces text in <rewrite_this></rewrite_this> tags with your replacement_text.

// buffer_codegen.rs:L58:C006
// /// Only use this tool when you are confident you understand the user's request and can fulfill it

// buffer_codegen.rs:L59:C007
// /// by editing the marked section.

// buffer_codegen.rs:L62:C008
// /// The text to replace the section with.

// buffer_codegen.rs:L416:C009
// // Clear the model explanation since the user has started a new generation.

// buffer_codegen.rs:L453:C010
// /* strip_invalid_spans: */

// buffer_codegen.rs:L667:C011
// // Make a new snapshot and re-resolve anchor in case the document was modified.

// buffer_codegen.rs:L668:C012
// // This can happen often if the editor loses focus and is saved + reformatted,

// buffer_codegen.rs:L669:C013
// // as in https://github.com/zed-industries/zed/issues/39088

// buffer_codegen.rs:L683:C014
// // Start with the indentation of the first line in the selection

// buffer_codegen.rs:L690:C015
// // If the first line in the selection does not have indentation, check the following lines

// buffer_codegen.rs:L694:C016
// // Prefer tabs if a line in the selection uses tabs as indentation

// buffer_codegen.rs:L817:C017
// // Don't write out the leading indentation in empty lines on the next line

// buffer_codegen.rs:L818:C018
// // This is the case where the above if statement didn't clear the buffer

// buffer_codegen.rs:L907:C019
// // Streaming stopped and we have the new text in the buffer, and a line-based diff applied for the whole new buffer.

// buffer_codegen.rs:L908:C020
// // That diff is not what a regular diff is and might look unexpected, ergo apply a regular diff.

// buffer_codegen.rs:L909:C021
// // It's fine to apply even if the rest of the line diffing fails, as no more hunks are coming through `diff_rx`.

// buffer_codegen.rs:L995:C022
// // Avoid grouping agent edits with user edits.

// buffer_codegen.rs:L1004:C023
// // Group all agent edits into the first transaction.

// buffer_codegen.rs:L1152:C024
// // Leaving this in generation so that STOP equivalent events are respected even

// buffer_codegen.rs:L1153:C025
// // while we're still pre-processing the completion event

// buffer_codegen.rs:L1476:C026
// /* strip_invalid_spans: */
