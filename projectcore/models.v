// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

import math

pub fn ProjectPath.from_file(file &File) ProjectPath {
	return ProjectPath{ worktree_id: file.worktree_id, path: file.path.clone() }
}

pub fn ProjectPath.from_proto(value ProtoProjectPath) ?ProjectPath {
	path := from_unix_path(&value.path) or { return none }
	return ProjectPath{ worktree_id: value.worktree_id, path: path }
}

pub fn (path &ProjectPath) to_proto() ProtoProjectPath {
	return ProtoProjectPath{ worktree_id: path.worktree_id, path: path.path.clone() }
}

pub fn ProjectPath.root_path(worktree_id u64) ProjectPath {
	return ProjectPath{ worktree_id: worktree_id }
}

pub fn ProjectPath.from(worktree_id u64, path string) ProjectPath {
	return ProjectPath{ worktree_id: worktree_id, path: path }
}

pub fn (path &ProjectPath) starts_with(other &ProjectPath) bool {
	return path.worktree_id == other.worktree_id && path_starts_with(&path.path, &other.path, .unix)
}

pub fn SettingsLocation.from(path &ProjectPath) SettingsLocation {
	return SettingsLocation{ worktree_id: path.worktree_id, path: path.path.clone() }
}

// project.rs adapted L506:C017
// LSP
// end project.rs adapted L506:C017
pub fn (value InlayId) id() u64 { return value.value }

// project.rs adapted L541:C018
// The user's intent behind a given completion confirmation.
// end project.rs adapted L541:C018
// project.rs adapted L544:C019
// The user intends to 'commit' this result, if possible.
// end project.rs adapted L544:C019
// project.rs adapted L545:C020
// Completion confirmations should run side effects.
// end project.rs adapted L545:C020
// project.rs adapted L546:C021
// Source paragraph separator.
// end project.rs adapted L546:C021
// project.rs adapted L547:C022
// For LSP completions, will respect the setting `completions.lsp_insert_mode`.
// end project.rs adapted L547:C022
// project.rs adapted L549:C023
// Similar to [Complete], but behaves like `lsp_insert_mode` is set to `insert`.
// end project.rs adapted L549:C023
// project.rs adapted L551:C024
// Similar to [Complete], but behaves like `lsp_insert_mode` is set to `replace`.
// end project.rs adapted L551:C024
// project.rs adapted L553:C025
// The user intends to continue 'composing' this completion.
// end project.rs adapted L553:C025
// project.rs adapted L554:C026
// Completion confirmations should not run side effects and
// end project.rs adapted L554:C026
// project.rs adapted L555:C027
// let the user continue composing their action.
// end project.rs adapted L555:C027
pub fn (intent CompletionIntent) is_complete() bool { return intent == .complete }

pub fn (intent CompletionIntent) is_compose() bool { return intent == .compose }

// project.rs adapted L569:C028
// Describes a visual group for a completion item in the menu.
// end project.rs adapted L569:C028
// project.rs adapted L570:C029
// When the group changes between consecutive completions, the menu inserts a divider.
// end project.rs adapted L570:C029
pub fn (source &CompletionSource) server_id() Number {
	return Number{ present: source.kind == .lsp, value: source.server }
}

pub fn (source &CompletionSource) filter_text() Text {
	if source.kind != .lsp || source.completion.len == 0 { return Text{} }
	item := &source.completion[0]
	return if item.filter_text.present {
		item.filter_text.clone()
	} else {
		some_text(item.label.clone())
	}
}

pub fn (source &CompletionSource) lsp_completion(apply_defaults bool) ?CompletionItem {
	if source.kind != .lsp || source.completion.len == 0 { return none }
	mut item := source.completion[0].clone()
	if apply_defaults && source.defaults.len > 0 {
		defaults := source.defaults[0].get()
		if !item.has_commit_characters && defaults.has_commit_characters {
			item.commit_characters = defaults.commit_characters.clone()
			item.has_commit_characters = true
		}
		if !item.text_edit.present && defaults.edit_range.present {
			item.text_edit = CompletionEdit{ ...defaults.edit_range, new_text: item.label.clone() }
		}
		if !item.insert_text_format.present {
			item.insert_text_format = defaults.insert_text_format
		}
		if !item.insert_text_mode.present { item.insert_text_mode = defaults.insert_text_mode }
	}
	// Rust Cow's borrowed variant is an independent immutable value at this public
	// boundary; its owning fields cannot outlive or alias the source's lifetime.
	return item
}

// project.rs adapted L571:C030
// If a label is provided, a non-selectable header row is also rendered.
// end project.rs adapted L571:C030
// project.rs adapted L574:C031
// Identity of this group, used to detect transitions between consecutive items.
// end project.rs adapted L574:C031
// project.rs adapted L576:C032
// When set, a non-selectable header with this text is rendered below the divider.
// end project.rs adapted L576:C032
// project.rs adapted L580:C033
// Similar to `CoreCompletion`, but with extra metadata attached.
// end project.rs adapted L580:C033
// project.rs adapted L583:C034
// The range of text that will be replaced by this completion.
// end project.rs adapted L583:C034
// project.rs adapted L585:C035
// The new text that will be inserted.
// end project.rs adapted L585:C035
// project.rs adapted L587:C036
// A label for this completion that is shown in the menu.
// end project.rs adapted L587:C036
// project.rs adapted L589:C037
// The documentation for this completion.
// end project.rs adapted L589:C037
// project.rs adapted L591:C038
// Completion data source which it was constructed from.
// end project.rs adapted L591:C038
// project.rs adapted L593:C039
// A path to an icon for this completion that is shown in the menu.
// end project.rs adapted L593:C039
// project.rs adapted L595:C040
// An optional color to tint this completion's icon with in the menu.
// end project.rs adapted L595:C040
// project.rs adapted L596:C041
// When an absent value, the menu's default muted color is used.
// end project.rs adapted L596:C041
// project.rs adapted L598:C042
// Text starting here and ending at the cursor will be used as the query for filtering this completion.
// end project.rs adapted L598:C042
// project.rs adapted L599:C043
// Source paragraph separator.
// end project.rs adapted L599:C043
// project.rs adapted L600:C044
// If None, the start of the surrounding word is used.
// end project.rs adapted L600:C044
// project.rs adapted L602:C045
// Key used for de-duplicating snippets. If None, always considered unique.
// end project.rs adapted L602:C045
// project.rs adapted L604:C046
// Whether to adjust indentation (the default) or not.
// end project.rs adapted L604:C046
// project.rs adapted L606:C047
// An optional callback to invoke when this completion is confirmed.
// end project.rs adapted L606:C047
// project.rs adapted L607:C048
// Returns whether new completions should be retriggered after the current one.
// end project.rs adapted L607:C048
// project.rs adapted L608:C049
// If `true` is returned, the editor will show a new completion menu after this completion is confirmed.
// end project.rs adapted L608:C049
// project.rs adapted L609:C050
// if no confirmation is provided or `false` is returned, the completion will be committed.
// end project.rs adapted L609:C050
// project.rs adapted L611:C051
// An optional group for this completion. When the group changes between consecutive
// end project.rs adapted L611:C051
// project.rs adapted L612:C052
// items, the completion menu inserts a divider. If the group also carries a label,
// end project.rs adapted L612:C052
// project.rs adapted L613:C053
// a non-selectable header row is rendered below the divider.
// end project.rs adapted L613:C053
// project.rs adapted L620:C054
// The alternate `insert` range, if provided by the LSP server.
// end project.rs adapted L620:C054
// project.rs adapted L622:C055
// The id of the language server that produced this completion.
// end project.rs adapted L622:C055
// project.rs adapted L624:C056
// The raw completion provided by the language server.
// end project.rs adapted L624:C056
// project.rs adapted L626:C057
// A set of defaults for this completion item.
// end project.rs adapted L626:C057
// project.rs adapted L628:C058
// Whether this completion has been resolved, to ensure it happens once per completion.
// end project.rs adapted L628:C058
// project.rs adapted L632:C059
// The sort text for this completion.
// end project.rs adapted L632:C059
pub fn (completion &Completion) fmt() string {
	return 'Completion { replace_range: ${completion.replace_range}, new_text: ${completion.new_text}, label: ${completion.code_label}, documentation: ${completion.documentation.value}, source: ${completion.source.kind} }'
}

// project.rs adapted L748:C060
// Response from a source of completions.
// end project.rs adapted L748:C060
// project.rs adapted L752:C061
// When false, indicates that the list is complete and does not need to be re-queried if it
// end project.rs adapted L752:C061
// project.rs adapted L753:C062
// can be filtered instead.
// end project.rs adapted L753:C062
pub fn (mut options CompletionDisplayOptions) merge(other &CompletionDisplayOptions) {
	options.dynamic_width = options.dynamic_width && other.dynamic_width
}

// project.rs adapted L768:C063
// Response from language server completion request.
// end project.rs adapted L768:C063
// project.rs adapted L772:C064
// When false, indicates that the list is complete and does not need to be re-queried if it
// end project.rs adapted L772:C064
// project.rs adapted L773:C065
// can be filtered instead.
// end project.rs adapted L773:C065
// project.rs adapted L777:C066
// A generic completion that can come from different sources.
// end project.rs adapted L777:C066
// project.rs adapted L785:C067
// A code action provided by a language server.
// end project.rs adapted L785:C067
// project.rs adapted L788:C068
// The id of the language server that produced this code action.
// end project.rs adapted L788:C068
// project.rs adapted L790:C069
// The range of the buffer where this code action is applicable.
// end project.rs adapted L790:C069
// project.rs adapted L792:C070
// The raw code action provided by the language server.
// end project.rs adapted L792:C070
// project.rs adapted L793:C071
// Can be either an action or a command.
// end project.rs adapted L793:C071
// project.rs adapted L795:C072
// Whether the action needs to be resolved using the language server.
// end project.rs adapted L795:C072
// project.rs adapted L799:C073
// An action sent back by a language server.
// end project.rs adapted L799:C073
// project.rs adapted L802:C074
// An action with the full data, may have a command or may not.
// end project.rs adapted L802:C074
// project.rs adapted L803:C075
// May require resolving.
// end project.rs adapted L803:C075
// project.rs adapted L805:C076
// A command data to run as an action.
// end project.rs adapted L805:C076
// project.rs adapted L807:C077
// A code lens data to run as an action.
// end project.rs adapted L807:C077
pub fn (action &LspAction) title() string {
	if action.kind == .code_lens {
		return if action.commands.len > 0 {
			action.commands[0].title.clone()
		} else {
			'Unknown command'
		}
	}
	return if action.kind == .command && action.commands.len > 0 {
		action.commands[0].title.clone()
	} else {
		action.title_text.clone()
	}
}

pub fn (action &LspAction) action_kind() Text {
	return match action.kind {
		.action { action.action_type.clone() }
		.command { some_text('command') }
		.code_lens { some_text('code lens') }
	}
}

pub fn (action &LspAction) edit() Text {
	return if action.kind == .action { action.workspace_edit.clone() } else { Text{} }
}

pub fn (action &LspAction) command() ?Command {
	return if action.commands.len > 0 { action.commands[0].clone() } else { none }
}

pub fn (hint &InlayHint) text() string {
	if hint.label_parts.len == 0 { return hint.label.clone() }
	mut result := ''
	for part in hint.label_parts { result += part.value }
	return result
}

pub fn (hint &InlayHint) has_text_edits() bool {
	return hint.text_edits.len > 0 && hint.text_edits[0].edits.len > 0
}

pub fn DebuggerHoverVariable.from_evaluate_response(expression string, response &EvaluateResponse) DebuggerHoverVariable {
	return DebuggerHoverVariable{ name: expression.clone(), evaluate_name: some_text(expression), value: response.result.clone(), type_name: if response.type_name.value.len > 0 {
		response.type_name.clone()
	} else {
		Text{}
	}, variables_reference: response.variables_reference }
}

pub fn DebuggerHoverVariable.from_dap_variable(variable DapVariable) DebuggerHoverVariable {
	return DebuggerHoverVariable{ name: variable.name.clone(), evaluate_name: if variable.evaluate_name.value.len > 0 {
		variable.evaluate_name.clone()
	} else {
		Text{}
	}, value: variable.value.clone(), type_name: if variable.type_name.value.len > 0 {
		variable.type_name.clone()
	} else {
		Text{}
	}, variables_reference: variable.variables_reference }
}

pub fn (variable &DebuggerHoverVariable) has_children() bool {
	return variable.variables_reference != 0
}

pub fn (hover &Hover) is_empty() bool {
	for block in hover.contents { if block.text.len > 0 { return false } }
	return true
}

// Hash transcripts mirror Rust's calls into a caller-supplied Hasher. The
// adapter chooses the concrete hash algorithm, preserving Eq/Hash consistency.
pub interface HashSink {
mut:
	hash_u64(value u64)
	hash_text(value &string)
}

fn canonical_float(value f64) u64 {
	if value == 0 { return 0 }
	if math.is_nan(value) { return u64(0x7ff8000000000000) }
	return math.f64_bits(value)
}

fn hash_range(mut state HashSink, range PointRange) {
	state.hash_u64(range.start.row)
	state.hash_u64(range.start.column)
	state.hash_u64(range.end.row)
	state.hash_u64(range.end.column)
}

pub fn (presentation &ColorPresentation) hash(mut state HashSink) {
	state.hash_text(&presentation.label)
	if presentation.text_edit.len > 0 {
		hash_range(mut state, presentation.text_edit[0].range)
		state.hash_text(&presentation.text_edit[0].new_text)
	}
	state.hash_u64(u64(presentation.additional_text_edits.len))
	for edit in presentation.additional_text_edits {
		hash_range(mut state, edit.range)
		state.hash_text(&edit.new_text)
	}
}

pub fn (color &DocumentColor) hash(mut state HashSink) {
	hash_range(mut state, color.lsp_range)
	state.hash_u64(canonical_float(color.red))
	state.hash_u64(canonical_float(color.green))
	state.hash_u64(canonical_float(color.blue))
	state.hash_u64(canonical_float(color.alpha))
	state.hash_u64(if color.resolved { u64(1) } else { u64(0) })
	state.hash_u64(u64(color.color_presentations.len))
	for presentation in color.color_presentations { presentation.hash(mut state) }
}

// project.rs adapted L1211:C085
// If given, can be used to query workspace diagnostics partially.
// end project.rs adapted L1211:C085
// project.rs adapted L1220:C086
// Whether to disable all AI features in Zed.
// end project.rs adapted L1220:C086
// project.rs adapted L1221:C087
// Source paragraph separator.
// end project.rs adapted L1221:C087
// project.rs adapted L1222:C088
// Default: false
// end project.rs adapted L1222:C088
pub fn DisableAiSettings.from_settings(disable_ai bool) DisableAiSettings {
	return DisableAiSettings{ disable_ai: disable_ai }
}

// project.rs adapted L1237:C089
// Returns whether AI is disabled for the given file.
// end project.rs adapted L1237:C089
// project.rs adapted L1238:C090
// Source paragraph separator.
// end project.rs adapted L1238:C090
// project.rs adapted L1239:C091
// This checks the project-level settings for the file's worktree,
// end project.rs adapted L1239:C091
// project.rs adapted L1240:C092
// allowing `disable_ai` to be configured per-project in `.zed/settings.json`.
// end project.rs adapted L1240:C092
pub fn DisableAiSettings.is_ai_disabled_for_buffer(project &Project, buffer &Buffer) !bool {
	return DisableAiSettings.is_ai_disabled_for_file(project, &buffer.file)
}

pub fn DisableAiSettings.is_ai_disabled_for_file(project &Project, files &[]File) !bool {
	mut request := NativeRequest{}
	if files.len > 0 {
		request.path = ProjectPath.from_file(files[0])
		request.flag = true
	}
	reply := project.call(.settings, .disable_ai_setting, request)!
	return reply.flag
}

// project.rs adapted L7234:C235
// `lsp::CompletionListItemDefaults` has no `kind` field
// end project.rs adapted L7234:C235
pub fn (completion &Completion) kind() Number {
	if item := completion.source.lsp_completion(false) { return item.kind }
	return Number{}
}

pub fn (completion &Completion) label() Text {
	if item := completion.source.lsp_completion(false) { return some_text(item.label.clone()) }
	return Text{}
}

pub fn (completion &Completion) filter_text() string {
	text := completion.source.filter_text()
	return if text.present { text.value.clone() } else { completion.label_filter.clone() }
}

// project.rs adapted L7251:C236
// A key that can be used to sort completions when displaying
// end project.rs adapted L7251:C236
// project.rs adapted L7252:C237
// them to the user.
// end project.rs adapted L7252:C237
pub fn (completion &Completion) sort_key() (int, string) {
	kind := completion.kind()
	key := if !kind.present {
		4
	} else {
		match kind.value {
			14 { 0 }
			6 { 1 }
			21 { 2 }
			10 { 3 }
			else { 4 }
		}
	}
	return key, completion.label_filter.clone()
}

// project.rs adapted L7268:C238
// Whether this completion is a snippet.
// end project.rs adapted L7268:C238
pub fn (completion &Completion) is_snippet_kind() bool {
	kind := completion.kind()
	return kind.present && kind.value == 15
}

// project.rs adapted L7277:C239
// Whether this completion is a snippet or snippet-style LSP completion.
// end project.rs adapted L7277:C239
// project.rs adapted L7280:C240
// `lsp::CompletionListItemDefaults` has `insert_text_format` field
// end project.rs adapted L7280:C240
pub fn (completion &Completion) is_snippet() bool {
	if item := completion.source.lsp_completion(true) {
		return item.insert_text_format.present && item.insert_text_format.value == 2
	}
	return false
}

// project.rs adapted L7287:C241
// Returns the corresponding color for this completion.
// end project.rs adapted L7287:C241
// project.rs adapted L7288:C242
// Source paragraph separator.
// end project.rs adapted L7288:C242
// project.rs adapted L7289:C243
// Will return an absent value if this completion's kind is not [`CompletionItemKind::COLOR`].
// end project.rs adapted L7289:C243
// project.rs adapted L7291:C244
// `lsp::CompletionListItemDefaults` has no `kind` field
// end project.rs adapted L7291:C244
pub fn (completion &Completion) color(host &Host) ![]f64 {
	item := completion.source.lsp_completion(false) or { return []f64{} }
	if !item.kind.present || item.kind.value != 16 { return []f64{} }
	reply := host.request(NativeRequest{ service: .lsp, op: .extract_completion_color, text: item.label.clone(), payload: item.data.clone() })!
	if !reply.present { return []f64{} }
	// The color extractor returns its canonical serialized Hsla. All color
	// interpretation remains at that sibling-module dependency boundary.
	mut values := []f64{}
	for value in reply.texts { values << value.f64() }
	return values
}

// project.rs adapted L7156:C233
// ResolvedPath is a path that has been resolved to either a ProjectPath
// end project.rs adapted L7156:C233
// project.rs adapted L7157:C234
// or an AbsPath and that *exists*.
// end project.rs adapted L7157:C234
pub fn (path &ResolvedPath) abs_path() Text {
	return if path.absolute { some_text(path.path.clone()) } else { Text{} }
}

pub fn (path ResolvedPath) into_abs_path() Text {
	return if path.absolute { some_text(path.path.clone()) } else { Text{} }
}

pub fn (path &ResolvedPath) project_path() ?ProjectPath {
	return if !path.absolute { path.project.clone() } else { none }
}

pub fn (path &ResolvedPath) is_file() bool { return !path.directory }

pub fn (path &ResolvedPath) is_dir() bool { return path.directory }

pub fn Buffer.try_open(project &Project, path &ProjectPath) !Buffer {
	return project.open_buffer(path)
}

pub fn (buffer &Buffer) entry_id() Number {
	return if buffer.file.len > 0 { buffer.file[0].entry_id } else { Number{} }
}

pub fn (buffer &Buffer) project_path() ?ProjectPath {
	if buffer.file.len == 0 || buffer.file[0].historic { return none }
	return ProjectPath.from_file(&buffer.file[0])
}

pub fn (buffer &Buffer) is_dirty() bool { return buffer.dirty }
