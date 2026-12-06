// SPDX-License-Identifier: GPL-3.0-or-later
module languagediagnostic

import json2

pub enum DiagnosticSourceKind {
	pulled
	pushed
	other
}

pub enum DiagnosticSeverity {
	error = 1
	warning
	information
	hint
}

pub type NumberOrString = int | string

/// A diagnostic associated with a certain range of a buffer.
pub struct Diagnostic {
pub:
	/// The name of the service that produced this diagnostic.
	source ?string
	/// The ID provided by the dynamic registration that produced this diagnostic.
	registration_id ?string
	/// A machine-readable code that identifies this diagnostic.
	code ?NumberOrString
	code_description ?string
	/// Whether this diagnostic is a hint, warning, or error.
	severity DiagnosticSeverity = .error
	/// The human-readable message associated with this diagnostic.
	message DiagnosticMessage @[required]
	/// An id that identifies the group to which this diagnostic belongs.
	///
	/// When a language server produces a diagnostic with
	/// one or more associated diagnostics, those diagnostics are all
	/// assigned a single group ID.
	group_id u64
	/// Whether this diagnostic is the primary diagnostic for its group.
	///
	/// In a given group, the primary diagnostic is the top-level diagnostic
	/// returned by the language server. The non-primary diagnostics are the
	/// associated diagnostics.
	is_primary bool
	/// Whether this diagnostic is considered to originate from an analysis of
	/// files on disk, as opposed to any unsaved buffer contents. This is a
	/// property of a given diagnostic source, and is configured for a given
	/// language server via the `LspAdapter::disk_based_diagnostic_sources` method
	/// for the language server.
	is_disk_based bool
	/// Whether this diagnostic marks unnecessary code.
	is_unnecessary bool
	/// Quick separation of diagnostics groups based by their source.
	source_kind DiagnosticSourceKind = .other
	/// Data from language server that produced this diagnostic. Passed back to the LS when we request code actions for this diagnostic.
	data ?json2.Any
	/// Whether to underline the corresponding text range in the editor.
	underline bool = true
}

pub struct Position implements Copy {
pub:
	line u32
	character u32
}

pub struct Range[T] implements Owned, IClone {
pub:
	start T
	end T
}

pub struct LspLocation implements IClone {
pub:
	uri string
	range Range[Position]
}

/// Where a [`RelatedInformation`] points.
pub struct RelatedLocation[T] {
pub:
	/// A range of the buffer the diagnostic belongs to, in the same coordinates as the
	/// diagnostic's own range, so that it follows edits the same way.
	in_buffer ?Range[T]
	/// A location in another file, as the language server published it. There is
	/// nothing in this buffer to anchor it to.
	in_another_file ?LspLocation
}

/// A location and message the language server attached to a diagnostic.
///
/// Kept as the server sent it, since flattening it into non-primary entries is lossy,
/// and passed back to the LS when we request code actions for the diagnostic.
pub struct RelatedInformation[T] {
pub:
	/// The location the diagnostic points at.
	location RelatedLocation[T]
	/// The message as the language server sent it.
	message string
}

/// Converts the coordinates of this related information to a different type.
pub fn (related &RelatedInformation[T]) map_location[T, O](map_range fn (&Range[T]) Range[O]) RelatedInformation[O] {
	return RelatedInformation[O]{
		location: RelatedLocation[O]{
			in_buffer: if range := related.location.in_buffer { map_range(&range) } else { none }
			in_another_file: if other := related.location.in_another_file { other.clone() } else { none }
		}
		message: related.message.clone()
	}
}

pub fn default_diagnostic() Diagnostic { return Diagnostic{message: default_message()} }
