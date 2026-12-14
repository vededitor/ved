// SPDX-License-Identifier: GPL-3.0-or-later
module diagnosticset

/// A set of diagnostics associated with a given buffer, provided
/// by a single language server.
///
/// The diagnostics are stored in a [`SumTree`], which allows this struct
/// to be cheaply copied, and allows for efficient retrieval of the
/// diagnostics that intersect a given range of the buffer.
/// A single diagnostic in a set. Generic over its range type, because
/// the diagnostics are stored internally as [`Anchor`]s, but can be
/// resolved to different coordinates types like [`usize`] byte offsets or
/// [`Point`](gpui::Point)s.
/// The range of the buffer where the diagnostic applies.
/// The information about the diagnostic.
/// The related information the language server attached to the diagnostic. Its
/// locations are in the same coordinates as `range`, so that they are converted
/// and followed the same way.
/// Converts the entry to a different buffer coordinate type, taking the related
/// information with it so that its locations stay in the same space as the range.
/// A single diagnostic in a set. Generic over its range type, because
/// the diagnostics are stored internally as [`Anchor`]s, but can be
/// resolved to different coordinates types like [`usize`] byte offsets or
/// [`Point`](gpui::Point)s.
/// The range of the buffer where the diagnostic applies.
/// The information about the diagnostic.
/// The related information is not part of a reference, so the entry is returned
/// without it.
/// Converts the [DiagnosticEntry] to a different buffer coordinate type.
/// A group of related diagnostics, ordered by their start position
/// in the buffer.
/// The diagnostics.
/// The index into `entries` where the primary diagnostic is stored.
/// Converts the entries in this [`DiagnosticGroup`] to a different buffer coordinate type.
/// Returns a raw LSP diagnostic used to provide diagnostic context to LSP
/// codeAction request. `uri` names the file this entry belongs to, which the
/// related information of that same file is reported against.
/// Constructs a [DiagnosticSet] from a sequence of entries, ordered by
/// their position in the buffer.
/// Constructs a [DiagnosticSet] from a sequence of entries in an arbitrary order.
/// Returns the number of diagnostics in the set.
/// Returns true when there are no diagnostics in this diagnostic set
/// Returns an iterator over the diagnostic entries in the set.
/// Returns an iterator over the diagnostic entries that intersect the
/// given range of the buffer.
/// Returns an iterator over the stored entries that intersect the given range of
/// the buffer, with their ranges left in the buffer's own coordinates.
/// Adds all of this set's diagnostic groups to the given output vector.
/// Returns all of the diagnostics in a particular diagnostic group,
/// in order of their position in the buffer.
/// Converts the [DiagnosticEntry] to a different buffer coordinate type.
