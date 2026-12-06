// SPDX-License-Identifier: GPL-3.0-or-later
module languagediagnostic

import json2

// These are the LSP/serde boundary records. The fields of DiagnosticMessage
// are flattened into the diagnostic, as required by the Rust serde attribute.
struct WireDiagnostic {
	source ?string @[json_null]
	registration_id ?string @[json_null]
	code ?NumberOrString @[json_null]
	code_description ?string @[json_null]
	severity int @[required]
	message string @[required]
	markdown ?string @[json_null]
	lsp_markup ?WireMarkup @[json_null]
	group_id u64 @[required]
	is_primary bool @[required]
	is_disk_based bool @[required]
	is_unnecessary bool @[required]
	source_kind string @[required]
	data ?json2.Any @[json_null]
	underline bool @[required]
}

fn copy_code(code &NumberOrString) NumberOrString {
	return match code {
		int { code }
		string { code.clone() }
	}
}

pub fn (diagnostic &Diagnostic) serialize() !string {
	message := json2.decode[WireMessage](diagnostic.message.serialize())!
	wire := WireDiagnostic{
		source: if value := diagnostic.source { value.clone() } else { none }
		registration_id: if value := diagnostic.registration_id { value.clone() } else { none }
		code: if value := diagnostic.code { copy_code(&value) } else { none }
		code_description: if value := diagnostic.code_description { value.clone() } else { none }
		severity: int(diagnostic.severity)
		message: message.message.clone()
		markdown: if value := message.markdown { value.clone() } else { none }
		lsp_markup: if value := message.lsp_markup { WireMarkup{kind: value.kind.clone(), value: value.value.clone()} } else { none }
		group_id: diagnostic.group_id
		is_primary: diagnostic.is_primary
		is_disk_based: diagnostic.is_disk_based
		is_unnecessary: diagnostic.is_unnecessary
		source_kind: match diagnostic.source_kind { .pulled { 'Pulled' } .pushed { 'Pushed' } .other { 'Other' } }
		data: if value := diagnostic.data { json2.decode[json2.Any](json2.encode(value))! } else { none }
		underline: diagnostic.underline
	}
	return json2.encode(wire)
}

pub fn deserialize_diagnostic(encoded &string) !Diagnostic {
	wire := json2.decode[WireDiagnostic](*encoded)!
	message := deserialize(encoded)!
	severity := match wire.severity {
		1 { DiagnosticSeverity.error }
		2 { DiagnosticSeverity.warning }
		3 { DiagnosticSeverity.information }
		4 { DiagnosticSeverity.hint }
		else { return error('invalid diagnostic severity') }
	}
	kind := match wire.source_kind {
		'Pulled' { DiagnosticSourceKind.pulled }
		'Pushed' { DiagnosticSourceKind.pushed }
		'Other' { DiagnosticSourceKind.other }
		else { return error('invalid diagnostic source kind') }
	}
	return Diagnostic{
		source: if value := wire.source { value.clone() } else { none }
		registration_id: if value := wire.registration_id { value.clone() } else { none }
		code: if value := wire.code { copy_code(&value) } else { none }
		code_description: if value := wire.code_description { value.clone() } else { none }
		severity: severity
		message: message
		group_id: wire.group_id
		is_primary: wire.is_primary
		is_disk_based: wire.is_disk_based
		is_unnecessary: wire.is_unnecessary
		source_kind: kind
		data: wire.data
		underline: wire.underline
	}
}
