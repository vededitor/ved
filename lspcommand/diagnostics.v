// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

pub enum PullKind { default_response unchanged changed }
pub enum DiagnosticReportKind { full unchanged partial }
pub struct DiagnosticRecord implements IClone {
pub mut:
	uri string
	kind DiagnosticReportKind
	items []Diagnostic
	result_id ?string
	unchanged_result_id string
	version ?i64
}
pub struct DiagnosticReport implements IClone {
pub mut:
	kind DiagnosticReportKind
	items []Diagnostic
	result_id ?string
	unchanged_result_id string
	related []DiagnosticRecord
}
pub struct PulledDiagnostics implements IClone {
pub mut:
	kind PullKind
	server_id u64
	uri string
	registration_id ?string
	result_id ?string
	diagnostics []Diagnostic
}
pub struct WorkspacePulledDiagnostics implements IClone {
pub mut:
	version ?int
	diagnostics PulledDiagnostics
}

pub fn process_unchanged_diagnostics_report(mut diagnostics map[string]PulledDiagnostics, server_id u64, uri string, result_id string, registration_id ?string) {
	if prior := diagnostics[uri] {
		if prior.kind != .default_response {
			if prior.server_id != server_id || prior.uri != uri { panic('Unexpected state: file ${uri} has two different sets of diagnostics reported') }
			// A full report remains authoritative over a later unchanged report.
			if prior.kind == .unchanged { diagnostics[uri.clone()] = PulledDiagnostics{...prior, result_id: result_id} }
			return
		}
	}
	diagnostics[uri.clone()] = PulledDiagnostics{kind: .unchanged, server_id: server_id, uri: uri, result_id: result_id, registration_id: registration_id}
}
pub fn process_full_diagnostics_report(mut diagnostics map[string]PulledDiagnostics, server_id u64, uri string, items []Diagnostic, result_id ?string, registration_id ?string) {
	if prior := diagnostics[uri] {
		if prior.kind != .default_response {
			if prior.server_id != server_id || prior.uri != uri { panic('Unexpected state: file ${uri} has two different sets of diagnostics reported') }
			mut merged := prior.clone()
			if prior.kind == .changed {
				if new_id := result_id { merged.result_id = new_id.clone() }
				merged.diagnostics << items
			} else { merged.kind = .changed; merged.result_id = result_id; merged.diagnostics = items }
			diagnostics[uri.clone()] = merged
			return
		}
	}
	diagnostics[uri.clone()] = PulledDiagnostics{kind: .changed, server_id: server_id, uri: uri, diagnostics: items, result_id: result_id, registration_id: registration_id}
}
pub fn process_related_documents(mut diagnostics map[string]PulledDiagnostics, server_id u64, documents []DiagnosticRecord, registration_id ?string) {
	for report in documents {
		if report.kind == .unchanged { process_unchanged_diagnostics_report(mut diagnostics, server_id, report.uri.clone(), report.unchanged_result_id.clone(), registration_id) }
		else { process_full_diagnostics_report(mut diagnostics, server_id, report.uri.clone(), report.items.clone(), report.result_id, registration_id) }
	}
}
pub fn document_diagnostics_from_lsp(report DiagnosticReport, server_id u64, uri string, registration_id ?string) []PulledDiagnostics {
	mut diagnostics := map[string]PulledDiagnostics{}
	process_related_documents(mut diagnostics, server_id, report.related, registration_id)
	if report.kind == .full { process_full_diagnostics_report(mut diagnostics, server_id, uri, report.items, report.result_id, registration_id) }
	else if report.kind == .unchanged { process_unchanged_diagnostics_report(mut diagnostics, server_id, uri, report.unchanged_result_id, registration_id) }
	return diagnostics.values()
}
pub fn process_full_workspace_diagnostics_report(mut diagnostics map[string]WorkspacePulledDiagnostics, server_id u64, report DiagnosticRecord, registration_id ?string) {
	mut temporary := map[string]PulledDiagnostics{}
	process_full_diagnostics_report(mut temporary, server_id, report.uri.clone(), report.items, report.result_id, registration_id)
	mut version := ?int(none)
	if value := report.version { version = int(value) }
	for uri, value in temporary { diagnostics[uri.clone()] = WorkspacePulledDiagnostics{version: version, diagnostics: value.clone()} }
}
pub fn process_unchanged_workspace_diagnostics_report(mut diagnostics map[string]WorkspacePulledDiagnostics, server_id u64, report DiagnosticRecord, registration_id ?string) {
	mut temporary := map[string]PulledDiagnostics{}
	process_unchanged_diagnostics_report(mut temporary, server_id, report.uri.clone(), report.unchanged_result_id, registration_id)
	mut version := ?int(none)
	if value := report.version { version = int(value) }
	for uri, value in temporary { diagnostics[uri.clone()] = WorkspacePulledDiagnostics{version: version, diagnostics: value.clone()} }
}
pub fn deserialize_workspace_diagnostics_report(reports []DiagnosticRecord, server_id u64, registration_id ?string) []WorkspacePulledDiagnostics {
	mut result := map[string]WorkspacePulledDiagnostics{}
	for report in reports {
		// Both the complete and partial workspace result alternatives use this
		// same loop. Unlike document reports, duplicate workspace URIs replace.
		if report.kind == .unchanged { process_unchanged_workspace_diagnostics_report(mut result, server_id, report, registration_id) }
		else { process_full_workspace_diagnostics_report(mut result, server_id, report, registration_id) }
	}
	return result.values()
}
pub fn deserialize_lsp_diagnostic(value ProtoDiagnostic) !Diagnostic {
	start := value.start or { return error('invalid start range') }
	end := value.end or { return error('invalid end range') }
	mut data := ?JsonData(none)
	if encoded := value.data { if parsed := json_data(encoded.clone()) { data = parsed } }
	mut related := []DiagnosticRelated{}
	for item in value.related_information {
		item_start := item.location_start or { panic('missing related location start') }
		item_end := item.location_end or { panic('missing related location end') }
		uri := item.location_url or { panic('missing related location URL') }
		validate_uri(&uri) or { panic(err) }
		related << DiagnosticRelated{location: LspLocation{uri: uri.clone(), range: PointRange{start: item_start, end: item_end}}, message: item.message.clone()}
	}
	mut tags := []int{}
	for tag in value.tags { if tag in [1, 2] { tags << tag } }
	mut message := Markup{value: value.message.clone()}
	if kind := value.markup_message_kind { if kind in [0, 1] { message.kind = if kind == 1 { MarkupKind.markdown } else { MarkupKind.plain_text }; message.is_markup = true } }
	mut severity := ?int(none)
	if value.severity !in [0, 1, 2, 3, 4] { panic('invalid diagnostic severity') }
	if value.severity != 0 { severity = value.severity }
	if uri := value.code_description { validate_uri(&uri) or { panic(err) } }
	return Diagnostic{range: PointRange{start: start, end: end}, severity: severity, code: value.code, code_is_number: false, code_description: value.code_description, source: value.source, message: message, related: related, tags: tags, data: data}
}
pub fn serialize_lsp_diagnostic(value Diagnostic) !ProtoDiagnostic {
	mut related := []ProtoDiagnosticRelated{}
	for item in value.related { related << ProtoDiagnosticRelated{location_url: item.location.uri.clone(), location_start: item.location.range.start, location_end: item.location.range.end, message: item.message.clone()} }
	mut tags := []int{}
	for tag in value.tags { tags << if tag in [1, 2] { tag } else { 0 } }
	mut kind := ?int(none)
	if value.message.is_markup { kind = if value.message.kind == .markdown { 1 } else { 0 } }
	mut severity := value.severity or { 0 }
	if severity !in [1, 2, 3, 4] { severity = 0 }
	mut data := ?string(none)
	if json := value.data { data = json.encoded.clone() }
	return ProtoDiagnostic{start: value.range.start, end: value.range.end, severity: severity, code: value.code, source: value.source, related_information: related, tags: tags, code_description: value.code_description, message: value.message.value, markup_message_kind: kind, data: data}
}
pub fn diagnostics_to_proto(response []PulledDiagnostics, host &Host) []ProtoPulledDiagnostics {
	mut result := []ProtoPulledDiagnostics{}
	for report in response {
		if report.kind == .default_response { continue }
		mut diagnostics := []ProtoDiagnostic{}
		if report.kind == .changed {
			for diagnostic in report.diagnostics { if converted := serialize_lsp_diagnostic(diagnostic) { diagnostics << converted } else { host.log('serializing diagnostics: ${err}') } }
		}
		result << ProtoPulledDiagnostics{changed: report.kind == .changed, result_id: report.result_id, uri: report.uri.clone(), server_id: report.server_id, diagnostics: diagnostics, registration_id: report.registration_id}
	}
	return result
}
pub fn diagnostics_from_proto(response []ProtoPulledDiagnostics, host &Host) []PulledDiagnostics {
	mut result := []PulledDiagnostics{}
	for report in response {
		validate_uri(&report.uri) or { host.log(err.msg()); continue }
		// Preserve the pinned source's wire decoding branch exactly: `changed`
		// selects Unchanged here, although the serializer sets it for Changed.
		if report.changed {
			id := report.result_id or { continue }
			result << PulledDiagnostics{kind: .unchanged, server_id: report.server_id, uri: report.uri.clone(), result_id: id.clone(), registration_id: report.registration_id}
		} else {
			mut diagnostics := []Diagnostic{}
			for diagnostic in report.diagnostics { if converted := deserialize_lsp_diagnostic(diagnostic) { diagnostics << converted } else { host.log('deserializing diagnostics: ${err}') } }
			result << PulledDiagnostics{kind: .changed, server_id: report.server_id, uri: report.uri.clone(), result_id: report.result_id, registration_id: report.registration_id, diagnostics: diagnostics}
		}
	}
	return result
}
