module lspstore

import json2

pub fn DiagnosticSummary.new(entries []DiagnosticEntry) DiagnosticSummary {
	mut summary := DiagnosticSummary{}
	for entry in entries {
		if !entry.diagnostic.is_primary { continue }
		match entry.diagnostic.severity {
			.error { summary.error_count++ }
			.warning { summary.warning_count++ }
			else {}
		}
	}
	return summary
}

pub fn (summary &DiagnosticSummary) is_empty() bool {
	return summary.error_count == 0 && summary.warning_count == 0
}

pub fn (summary &DiagnosticSummary) to_proto(server_id u64, path string) ProtoDiagnosticSummary {
	return ProtoDiagnosticSummary{ path: path.replace('\\', '/'), language_server_id: server_id, error_count: summary.error_count, warning_count: summary.warning_count }
}

pub fn (store &LspStore) diagnostic_summary_for_path(path &ProjectPath) DiagnosticSummary {
	mut sum := DiagnosticSummary{}
	for _, item in store.diagnostic_summaries[path.worktree_id][path.path] {
		sum.error_count += item.error_count
		sum.warning_count += item.warning_count
	}
	return sum
}

pub fn (store &LspStore) diagnostic_summaries(include_ignored bool, cx &LspContext) []PathDiagnosticSummary {
	mut result := []PathDiagnosticSummary{}
	for worktree_id, worktree in cx.worktrees {
		if !worktree.visible { continue }
		for path, by_server in store.diagnostic_summaries[worktree_id] {
			if !include_ignored {
				entry := worktree.entries[path] or { continue }
				if entry.is_ignored { continue }
			}
			for server_id, summary in by_server {
				result << PathDiagnosticSummary{ path: ProjectPath{ worktree_id: worktree_id, path: path }, server_id: server_id, summary: summary }
			}
		}
	}
	return result
}

fn diagnostic_find_path(abs_path string, cx &LspContext) ?ProjectPath {
	// A file can fall under nested worktrees; prefer the deepest matching root.
	mut best := -1
	mut result := ProjectPath{}
	for id, worktree in cx.worktrees {
		root := worktree.abs_path.trim_right('/\\')
		if abs_path == root || abs_path.starts_with(root + '/') || abs_path.starts_with(root + '\\') {
			if root.len > best {
				best = root.len
				result = ProjectPath{ worktree_id: id, path: abs_path[root.len..].trim_left('/\\').replace('\\', '/') }
			}
		}
	}
	if best < 0 { return none }
	return result
}

fn diagnostic_buffer_for_path(path &ProjectPath, cx &LspContext) ?u64 {
	for id, buffer in cx.buffers {
		if file := buffer.file {
			if file.worktree_id == path.worktree_id && file.path == path.path { return id }
		}
	}
	return none
}

pub fn (mut store LspStore) clear_path_diagnostics_for_servers(abs_path string, server_ids []u64, retention DiagnosticRetention, mut cx LspContext) {
	if server_ids.len == 0 { return }
	mut updates := []DocumentDiagnosticsUpdate{}
	for server_id in server_ids {
		updates << DocumentDiagnosticsUpdate{ server_id: server_id, diagnostics: DocumentDiagnostics{ document_abs_path: abs_path.clone() } }
	}
	store.merge_diagnostic_entries(updates, retention, mut cx) or {
		cx.emit('log.error', 0, {
			'message': 'clearing path diagnostics: ${err}'
		})
	}
}

pub fn (mut store LspStore) merge_diagnostic_entries(updates []DocumentDiagnosticsUpdate, retention DiagnosticRetention, mut cx LspContext) ! {
	mut summaries := map[u64][]ProtoDiagnosticSummary{}
	mut updated_paths := map[u64][]ProjectPath{}
	for original in updates {
		mut update := original.clone()
		path := diagnostic_find_path(update.diagnostics.document_abs_path, cx) or {
			cx.emit('log.warn', update.server_id, {
				'message': 'skipping diagnostics update, no worktree found for path ${update.diagnostics.document_abs_path}'
			})
			continue
		}
		uri := file_path_to_lsp_url(update.diagnostics.document_abs_path)!
		mut reused := []DiagnosticEntry{}
		if buffer_id := diagnostic_buffer_for_path(&path, cx) {
			buffer := cx.buffers[buffer_id] or { continue }
			for entry in buffer.diagnostics[update.server_id] {
				if retention.retain(uri, &entry.diagnostic) { reused << entry.clone() }
			}
			if store.mode != .local {
				return error('cannot merge diagnostics on a remote LspStore')
			}
			store.local.update_buffer_diagnostics(buffer_id, update.server_id, true, update.registration_id, update.result_id, update.diagnostics.version, update.diagnostics.diagnostics.clone(), reused.clone(), mut cx)!
		} else if store.mode == .local {
			for server_entries in store.local.diagnostics[path.worktree_id][path.path] {
				if server_entries.server_id != update.server_id { continue }
				for entry in server_entries.diagnostics {
					if retention.retain(uri, &entry.diagnostic) { reused << entry.clone() }
				}
			}
		}
		update.diagnostics.diagnostics << reused
		if store.update_worktree_diagnostics(path.worktree_id, update.server_id, path.path.clone(), update.diagnostics.diagnostics, mut cx)! {
			mut paths := updated_paths[update.server_id].clone()
			paths << path.clone()
			updated_paths[update.server_id] = paths
			if store.downstream_client_connected {
				summary := store.diagnostic_summaries[path.worktree_id][path.path][update.server_id]
				mut tree_summaries := summaries[path.worktree_id].clone()
				tree_summaries << summary.to_proto(update.server_id, path.path.clone())
				summaries[path.worktree_id] = tree_summaries
			}
		}
	}
	for worktree_id, summary in summaries {
		cx.emit('proto.UpdateDiagnosticSummary', store.downstream_project_id, {
			'worktree_id': worktree_id.str()
			'summaries':   json2.encode(summary)
		})
	}
	for server_id, paths in updated_paths {
		cx.emit('DiagnosticsUpdated', server_id, {
			'paths': json2.encode(paths)
		})
	}
}

pub fn (mut store LspStore) update_worktree_diagnostics(worktree_id u64, server_id u64, path string, diagnostics []DiagnosticEntry, mut cx LspContext) !bool {
	if store.mode != .local { return error('update_worktree_diagnostics called on remote') }
	mut tree_summaries := store.diagnostic_summaries[worktree_id].clone()
	mut summaries := tree_summaries[path].clone()
	old_summary := summaries[server_id]
	summaries.delete(server_id)
	new_summary := DiagnosticSummary.new(diagnostics.clone())
	mut tree_diagnostics := store.local.diagnostics[worktree_id].clone()
	mut by_server := tree_diagnostics[path].clone()
	mut previous := -1
	for i, entries in by_server {
		if entries.server_id == server_id {
			previous = i
			break
		}
	}
	if diagnostics.len == 0 {
		if previous >= 0 { by_server.delete(previous) }
		if by_server.len == 0 {
			tree_diagnostics.delete(path)
		} else {
			tree_diagnostics[path.clone()] = by_server
		}
	} else {
		summaries[server_id] = new_summary
		entry := ServerDiagnostics{ server_id: server_id, diagnostics: diagnostics }
		if previous >= 0 {
			by_server[previous] = entry
		} else {
			by_server << entry
			by_server.sort(a.server_id < b.server_id)
		}
		tree_diagnostics[path.clone()] = by_server
	}
	tree_summaries[path] = summaries
	store.diagnostic_summaries[worktree_id] = tree_summaries
	store.local.diagnostics[worktree_id] = tree_diagnostics
	return !old_summary.is_empty() || !new_summary.is_empty()
}

fn diagnostic_group_key(source ?string, code ?string, code_is_number bool, range &LspRange) string {
	return json2.encode([optional_token_key(source), optional_token_key(code), code_is_number.str(),
		json2.encode(range)])
}

pub fn (mut store LspStore) merge_lsp_diagnostics(source_kind DiagnosticSourceKind, updates []LspDiagnosticsUpdate, retention DiagnosticRetention, mut cx LspContext) ! {
	if store.mode != .local { return error('called update_diagnostics on remote') }
	mut converted := []DocumentDiagnosticsUpdate{}
	for update in updates {
		abs_path := lsp_uri_to_path(update.diagnostics.uri) or { continue }
		converted << DocumentDiagnosticsUpdate{
			diagnostics:        store.lsp_to_document_diagnostics(abs_path, source_kind, update.server_id, update.diagnostics, update.disk_based_sources, update.registration_id)
			result_id:          update.result_id
			registration_id:    update.registration_id
			server_id:          update.server_id
			disk_based_sources: update.disk_based_sources
		}
	}
	store.merge_diagnostic_entries(converted, retention, mut cx)!
}

pub fn (mut store LspStore) lsp_to_document_diagnostics(abs_path string, source_kind DiagnosticSourceKind, server_id u64, report PublishDiagnosticsParams, disk_sources []string, registration_id ?string) DocumentDiagnostics {
	mut items := report.diagnostics.clone()
	// Rust Option orders absent severities before present ones; severity order
	// itself is ERROR, WARNING, INFORMATION, HINT.
	items.sort_with_compare(fn (a &LspDiagnostic, b &LspDiagnostic) int {
		av := if severity := a.severity { int(severity) + 1 } else { 0 }
		bv := if severity := b.severity { int(severity) + 1 } else { 0 }
		return av - bv
	})
	mut diagnostics := []DiagnosticEntry{}
	mut primary_groups := map[string]u64{}
	mut sources_by_group := map[u64]string{}
	mut supporting := map[string]LspDiagnostic{}
	adapter_exists := store.language_server_adapter_for_id(server_id) != none
	for diagnostic in items {
		mut is_supporting := false
		for info in diagnostic.related_information {
			if diagnostic_group_key(diagnostic.source, diagnostic.code, diagnostic.code_is_number, &info.range) in primary_groups {
				is_supporting = true
				break
			}
		}
		if is_supporting {
			supporting[diagnostic_group_key(diagnostic.source, diagnostic.code, diagnostic.code_is_number, &diagnostic.range)] = diagnostic.clone()
			continue
		}
		group_id := store.local.next_diagnostic_group_id
		store.local.next_diagnostic_group_id++
		sources_by_group[group_id] = optional_token_key(diagnostic.source)
		primary_groups[diagnostic_group_key(diagnostic.source, diagnostic.code, diagnostic.code_is_number, &diagnostic.range)] = group_id
		mut is_disk_based := false
		if source := diagnostic.source { is_disk_based = source in disk_sources }
		value := Diagnostic{
			source:           diagnostic.source
			source_kind:      source_kind
			code:             diagnostic.code
			code_is_number:   diagnostic.code_is_number
			code_description: diagnostic.code_description
			severity:         diagnostic.severity or { DiagnosticSeverity.error }
			message:          diagnostic.message.trim_space()
			markdown:         if diagnostic.markup_kind == 'markdown' {
				?string(diagnostic.message.clone())
			} else {
				if adapter_exists { diagnostic.adapter_markdown } else { ?string(none) }
			}
			group_id:         group_id
			is_primary:       true
			is_disk_based:    is_disk_based
			is_unnecessary:   1 in diagnostic.tags
			underline:        !adapter_exists || diagnostic.adapter_underline
			data:             diagnostic.data
			registration_id:  registration_id
		}
		diagnostics << DiagnosticEntry{ range: diagnostic.range, diagnostic: value.clone(), related_information: related_information_from_lsp(&diagnostic, report.uri.clone()) or { []RelatedInformation{} } }
		for info in diagnostic.related_information {
			if info.uri == report.uri && info.message.len > 0 {
				mut secondary := value.clone()
				secondary.message = info.message.trim_space()
				secondary.markdown = if adapter_exists {
					info.adapter_markdown
				} else {
					?string(none)
				}
				secondary.severity = .information
				secondary.is_primary = false
				secondary.is_unnecessary = false
				diagnostics << DiagnosticEntry{ range: info.range, diagnostic: secondary }
			}
		}
	}
	for mut entry in diagnostics {
		if entry.diagnostic.is_primary { continue }
		source := token_from_key(sources_by_group[entry.diagnostic.group_id])
		if support := supporting[diagnostic_group_key(source, entry.diagnostic.code, entry.diagnostic.code_is_number, &entry.range)] {
			if severity := support.severity { entry.diagnostic.severity = severity }
			entry.diagnostic.is_unnecessary = 1 in support.tags
			entry.related_information = related_information_from_lsp(&support, report.uri.clone()) or { []RelatedInformation{} }
		}
	}
	return DocumentDiagnostics{ document_abs_path: abs_path, version: report.version, diagnostics: diagnostics }
}

pub fn (mut store LspStore) apply_workspace_diagnostic_report(server_id u64, report WorkspaceDiagnosticReport, registration_id ?string, mut cx LspContext) {
	if store.mode != .local || !store.diagnostic_registration_exists(server_id, registration_id) {
		return
	}
	key := optional_token_key(registration_id)
	mut unchanged := map[string]bool{}
	mut updates := []LspDiagnosticsUpdate{}
	mut sources := []string{}
	if adapter := store.language_server_adapter_for_id(server_id) {
		sources = adapter.disk_based_diagnostic_sources.clone()
	}
	for item in report.items {
		if item.unchanged { unchanged[item.uri.clone()] = true }
		abs_path := lsp_uri_to_path(item.uri) or { continue }
		path := diagnostic_find_path(abs_path.clone(), cx) or { continue }
		mut server_results := store.local.workspace_pull_diagnostics_result_ids[server_id].clone()
		mut registrations := server_results[key].clone()
		registrations[abs_path] = optional_token_key(item.result_id)
		server_results[key.clone()] = registrations
		store.local.workspace_pull_diagnostics_result_ids[server_id] = server_results
		// A document pull has priority for open documents. Keep the workspace's
		// result id but do not replace the document's diagnostics.
		if diagnostic_buffer_for_path(&path, cx) != none { continue }
		updates << LspDiagnosticsUpdate{
			server_id:          server_id
			registration_id:    registration_id
			result_id:          item.result_id
			disk_based_sources: sources.clone()
			diagnostics:        PublishDiagnosticsParams{
				uri:         item.uri
				version:     item.version
				diagnostics: if item.unchanged {
					[]LspDiagnostic{}
				} else {
					item.diagnostics
				}
			}
		}
	}
	store.merge_lsp_diagnostics(.pulled, updates, DiagnosticRetention{ kind: .workspace_report, registration_id: registration_id, unchanged_uris: unchanged }, mut cx) or {
		cx.emit('log.error', server_id, {
			'message': err.msg()
		})
	}
}

pub fn (mut store LspStore) clear_unregistered_diagnostics(server_id u64, registration_id string, mut cx LspContext) ! {
	if store.mode != .local { return error('Expected LSP Store to be local') }
	mut paths := map[string]bool{}
	for _, buffer in cx.buffers { if file := buffer.file { paths[file.abs_path.clone()] = true } }
	for worktree_id, by_path in store.local.diagnostics {
		worktree := cx.worktrees[worktree_id] or { continue }
		for path, by_server in by_path {
			for entry in by_server {
				if entry.server_id != server_id { continue }
				for diagnostic in entry.diagnostics {
					if optional_token_key(diagnostic.diagnostic.registration_id) == optional_token_key(registration_id) {
						paths[worktree.abs_path.trim_right('/\\') + '/' + path] = true
						break
					}
				}
			}
		}
	}
	if paths.len == 0 { return }
	// A synthetic empty update clears only this registration through the same
	// buffer/worktree/summary propagation path as a real diagnostic report.
	mut updates := []DocumentDiagnosticsUpdate{}
	for path, _ in paths {
		updates << DocumentDiagnosticsUpdate{ server_id: server_id, registration_id: registration_id, diagnostics: DocumentDiagnostics{ document_abs_path: path } }
	}
	store.merge_diagnostic_entries(updates, DiagnosticRetention{ kind: .other_registration, registration_id: registration_id }, mut cx)!
}
