// SPDX-License-Identifier: GPL-3.0-or-later
module completionprovider

// BEGIN completion_provider adapted L520
// This ensures that when a user accepts this completion, the
// END completion_provider adapted
// BEGIN completion_provider adapted L521
// completion menu will still be shown after "@category " is
// END completion_provider adapted
// BEGIN completion_provider adapted L522
// inserted
// END completion_provider adapted
pub fn (provider &PromptCompletionProvider) completion_for_entry(entry PromptContextEntry, range AnchorRange, workspace &Handle) !CompletionResult {
	c := provider.host.core.get()
	if entry.kind == .mode {
		return CompletionResult{ found: true, value: Completion{ replace_range: range, new_text: '@${entry.mode.keyword()} ', label: plain_label(entry.mode.label()), icon_path: some_text(c.api.icon_path(c.id, entry.mode.icon())!), confirm: new_confirm(Confirmation{ kind: .keep_open }) } }
	}
	snapshot := c.api.workspace_snapshot(c.id, workspace)!
	context := context_from_active(&snapshot) or { return CompletionResult{} }
	selection := context.read_selection(&provider.host, &snapshot, false)!
	if !selection.found { return CompletionResult{} }
	return CompletionResult{ found: true, value: provider.completion_for_action(entry.action, range, workspace, &selection.value)! }
}

pub fn confirm_completion_callback(crease_text string, start Anchor, length int, uri MentionUri, source Delegate, editor WeakHandle, mention_set WeakHandle, workspace Handle) Confirm {
	return new_confirm(Confirmation{ kind: .mention, crease_text: crease_text, start: start, content_len: length, uri: uri, source: source, editor: editor, mention_set: mention_set, workspace: workspace })
}

fn (provider &PromptCompletionProvider) mention_confirm(crease_text string, range AnchorRange, length int, uri MentionUri, workspace &Handle) Confirm {
	return confirm_completion_callback(crease_text, range.start, length, uri, provider.source.clone(), provider.editor.clone(), provider.mention_set.downgrade(), workspace.clone())
}

pub fn (provider &PromptCompletionProvider) completion_for_thread(session_id string, title OptionalText, range AnchorRange, recent bool, workspace &Handle) !Completion {
	c := provider.host.core.get()
	name := session_title(&title)
	uri := MentionUri{ kind: .thread, session_id: session_id, name: name.clone() }
	icon := if recent {
		c.api.icon_path(c.id, 'history-rerun')!
	} else {
		c.api.mention_icon(c.id, &uri)!
	}
	new_text := '${c.api.mention_link(c.id, &uri)!} '
	confirm := provider.mention_confirm(name.clone(), range, new_text.len - 1, uri.clone(), workspace)
	return Completion{ replace_range: range, new_text: new_text, label: plain_label(name.clone()), icon_path: some_text(icon), confirm: confirm }
}

// BEGIN completion_provider adapted L345
// Scope prefix for this skill: empty for global skills, or the
// END completion_provider adapted
// BEGIN completion_provider adapted L346
// worktree root name for project-local skills.
// END completion_provider adapted
pub fn (provider &PromptCompletionProvider) completion_for_skill(skill &AvailableSkill, range AnchorRange, workspace &Handle, style Style) !Completion {
	c := provider.host.core.get()
	uri := MentionUri{ kind: .skill, name: skill.name.clone(), source: skill.source.clone(), skill_file_path: skill.skill_file_path.clone() }
	new_text := '${c.api.mention_link(c.id, &uri)!} '
	icon := skill_completion_icon_path(&provider.host, skill, &uri)!
	crease := c.api.mention_name(c.id, &uri)!
	confirm := provider.mention_confirm(crease, range, new_text.len - 1, uri.clone(), workspace)
	origin := some_text(skill.source.clone())
	return Completion{ replace_range: range, new_text: new_text, label: build_slash_item_label(&skill.name, &origin, style.highlight_id), documentation: skill_completion_documentation(skill), icon_path: some_text(icon), icon_color: skill_completion_icon_color(skill, style), confirm: confirm }
}

pub fn (provider &PromptCompletionProvider) completion_for_path(path &ProjectPath, prefix &string, recent bool, directory bool, range AnchorRange, workspace &Handle, project &Handle, style Style, path_style PathStyle) !CompletionResult {
	c := provider.host.core.get()
	name, parent := extract_file_name_and_directory(&path.path, prefix, path_style)
	label := build_code_label_for_path(&name, &parent, none, label_max_chars(style), style.highlight_id)
	absolute := c.api.absolute_path(c.id, project, path)!
	if !absolute.present { return CompletionResult{} }
	uri := MentionUri{ kind: if directory { .directory } else { .file }, absolute_path: absolute.value.clone() }
	crease_icon := c.api.mention_icon(c.id, &uri)!
	icon := if recent { c.api.icon_path(c.id, 'history-rerun')! } else { crease_icon.clone() }
	new_text := '${c.api.mention_link(c.id, &uri)!} '
	confirm := provider.mention_confirm(name.clone(), range, new_text.len - 1, uri.clone(), workspace)
	return CompletionResult{ found: true, value: Completion{ replace_range: range, new_text: new_text, label: label, icon_path: some_text(icon), confirm: confirm } }
}

pub fn (provider &PromptCompletionProvider) completion_for_symbol(symbol &Symbol, range AnchorRange, workspace &Handle, project &Handle, style Style) !CompletionResult {
	c := provider.host.core.get()
	mut absolute := ''.to_owned()
	mut file := ''.to_owned()
	if symbol.in_project {
		path := c.api.absolute_path(c.id, project, &symbol.project_path)!
		if !path.present { return CompletionResult{} }
		absolute = path.value.clone()
		file = path_file_name(&symbol.project_path.path)
	} else {
		absolute = symbol.absolute_path.clone()
		file = path_file_name(&symbol.absolute_path)
	}
	if file.len == 0 { return CompletionResult{} }
	parent := some_text(file)
	label := build_code_label_for_path(&symbol.name, &parent, symbol.range.start.row + 1, label_max_chars(style), style.highlight_id)
	uri := MentionUri{ kind: .symbol, absolute_path: absolute, name: symbol.name.clone(), start_row: symbol.range.start.row, end_row: symbol.range.end.row }
	new_text := '${c.api.mention_link(c.id, &uri)!} '
	icon := c.api.mention_icon(c.id, &uri)!
	confirm := provider.mention_confirm(symbol.name.clone(), range, new_text.len - 1, uri.clone(), workspace)
	return CompletionResult{ found: true, value: Completion{ replace_range: range, new_text: new_text, label: label, icon_path: some_text(icon), confirm: confirm } }
}

fn path_file_name(path &string) string {
	mut end := path.len
	for end > 0 && ((*path)[end - 1] == `/` || (*path)[end - 1] == `\\`) { end-- }
	mut start := end
	for start > 0 && (*path)[start - 1] != `/` && (*path)[start - 1] != `\\` { start-- }
	return (*path)[start..end].clone()
}

pub fn (provider &PromptCompletionProvider) completion_for_fetch(range AnchorRange, url &string, workspace &Handle) !CompletionResult {
	c := provider.host.core.get()
	new_text := '@fetch ${*url} '
	normalized := c.api.parse_url(c.id, url) or {
		prefixed := 'https://${*url}'
		c.api.parse_url(c.id, &prefixed) or { return CompletionResult{} }
	}
	uri := MentionUri{ kind: .fetch, url: normalized.clone() }
	icon := c.api.mention_icon(c.id, &uri)!
	confirm := provider.mention_confirm(normalized.clone(), range, new_text.len - 1, uri.clone(), workspace)
	return CompletionResult{ found: true, value: Completion{ replace_range: range, new_text: new_text, label: plain_label(normalized.clone()), icon_path: some_text(icon), confirm: confirm } }
}

// BEGIN completion_provider adapted L861
// Selection entries use the supplied deferred action callback; mode entries
// END completion_provider adapted
// BEGIN completion_provider adapted L862
// keep the completion menu visible after inserting @category. The original
// END completion_provider adapted
// BEGIN completion_provider adapted L863
// on_action callback itself returns false after queuing the selection work.
// END completion_provider adapted
pub fn (provider &PromptCompletionProvider) completion_for_action(action PromptContextAction, range AnchorRange, workspace &Handle, selection &AgentContextSelection) !Completion {
	c := provider.host.core.get()
	mut text := ''.to_owned()
	mut callback := new_confirm(Confirmation{})
	if selection.kind == .editor {
		t, action_callback := completion_text_for_editor_selections(range, provider.editor.clone(), provider.mention_set.downgrade(), workspace.downgrade(), selection.editor.clone())
		text = t
		callback = action_callback
	} else {
		t, action_callback := completion_text_for_terminal_selections(range, provider.editor.clone(), provider.mention_set.downgrade(), selection.terminal.clone())
		text = t
		callback = action_callback
	}
	// Mode entries keep the menu open after inserting @category. Selection
	// entries carry their deferred on_action callback, whose return is false.
	return Completion{ replace_range: range, new_text: text, label: plain_label(action.label()), icon_path: some_text(c.api.icon_path(c.id, action.icon())!), confirm: callback }
}

pub fn (provider &PromptCompletionProvider) completion_for_diagnostics(range AnchorRange, workspace &Handle) ![]Completion {
	c := provider.host.core.get()
	snapshot := c.api.workspace_snapshot(c.id, workspace)!
	summary := snapshot.diagnostics
	if summary.error_count == 0 && summary.warning_count == 0 { return []Completion{} }
	icon_uri := MentionUri{ kind: .diagnostics, include_errors: true }
	icon := c.api.mention_icon(c.id, &icon_uri)!
	mut result := []Completion{}
	if summary.error_count > 0 {
		result << provider.build_diagnostics_completion(range, workspace, &icon, true, false, summary)!
	}
	if summary.warning_count > 0 {
		result << provider.build_diagnostics_completion(range, workspace, &icon, false, true, summary)!
	}
	if summary.error_count > 0 && summary.warning_count > 0 {
		result << provider.build_diagnostics_completion(range, workspace, &icon, true, true, summary)!
	}
	return result
}

pub fn (provider &PromptCompletionProvider) build_diagnostics_completion(range AnchorRange, workspace &Handle, icon &string, errors bool, warnings bool, summary DiagnosticSummary) !Completion {
	c := provider.host.core.get()
	uri := MentionUri{ kind: .diagnostics, include_errors: errors, include_warnings: warnings }
	crease := diagnostics_crease_label(summary, errors, warnings)
	new_text := '[@${crease}](${c.api.mention_uri(c.id, &uri)!}) '
	confirm := provider.mention_confirm(crease.clone(), range, new_text.len - 1, uri.clone(), workspace)
	return Completion{ replace_range: range, new_text: new_text, label: plain_label(diagnostics_submenu_label(summary, errors, warnings)), icon_path: some_text(icon.clone()), confirm: confirm }
}

pub fn (provider &PromptCompletionProvider) build_branch_diff_completion(base &string, range AnchorRange, workspace &Handle) !Completion {
	c := provider.host.core.get()
	uri := MentionUri{ kind: .git_diff, base_ref: base.clone() }
	crease := 'Branch Diff (vs ${*base})'
	new_text := '[@${crease}](${c.api.mention_uri(c.id, &uri)!}) '
	icon := c.api.mention_icon(c.id, &uri)!
	confirm := provider.mention_confirm(crease.clone(), range, new_text.len - 1, uri.clone(), workspace)
	return Completion{ replace_range: range, new_text: new_text, label: plain_label(crease.clone()), icon_path: some_text(icon), confirm: confirm }
}

pub fn completion_text_for_editor_selections(range AnchorRange, editor WeakHandle, mention_set WeakHandle, workspace WeakHandle, selections []EditorSelection) (string, Confirm) {
	placeholder := 'selection '
	mut captures := []EditorCapture{}
	for i, selection in selections {
		captures << EditorCapture{ selection: selection.clone(), placeholder: OffsetRange{ start: placeholder.len * i, end: placeholder.len * (i + 1) - 1 } }
	}
	text := placeholder.repeat(captures.len)
	return text, new_confirm(Confirmation{ kind: .editor_selections, range: range, editor: editor, mention_set: mention_set, weak_workspace: workspace, editor_selections: captures })
}

pub fn completion_text_for_terminal_selections(range AnchorRange, editor WeakHandle, mention_set WeakHandle, selections []string) (string, Confirm) {
	placeholder := 'terminal '
	mut text := ''.to_owned()
	mut captures := []TerminalCapture{}
	for selection in selections {
		start := text.len
		text += placeholder
		captures << TerminalCapture{ text: selection.clone(), placeholder: OffsetRange{ start: start, end: text.len - 1 } }
	}
	return text, new_confirm(Confirmation{ kind: .terminal_selections, range: range, editor: editor, mention_set: mention_set, terminal_selections: captures })
}

pub fn (confirm &Confirm) invoke(host &Host, intent CompletionIntent) !bool {
	value := confirm.core.get()
	if value.kind == .keep_open { return true }
	if value.kind == .command && value.missing_argument { return false }
	c := host.core.get()
	c.api.defer(c.id, Deferred{ confirmation: confirm.clone(), intent: intent })!
	return false
}

pub fn (deferred Deferred) run(host &Host) ! { return run_deferred(deferred, host) }

pub fn run_deferred(deferred Deferred, host &Host) ! {
	value := deferred.confirmation.core.get()
	if value.kind == .command || value.kind == .local_command {
		if deferred.intent == .compose { return }
		if value.kind == .command {
			value.source.confirm_command()
		} else {
			value.source.run_local_command(value.local_command)
		}
		return
	}
	if value.kind == .keep_open { return }
	editor := value.editor.upgrade() or { return }
	c := host.core.get()
	if value.kind == .mention {
		store := value.mention_set.upgrade() or { return }
		c.api.confirm_mention(c.id, &store, &editor, &value.workspace, &value.crease_text, value.start, value.content_len, &value.uri, value.source.supports_images())!
	} else if value.kind == .editor_selections {
		if value.editor_selections.len == 0 { return }
		store := value.mention_set.upgrade() or { return }
		c.api.confirm_selections(c.id, &store, &editor, &value.weak_workspace, value.range, &value.editor_selections)!
	} else {
		for selection in value.terminal_selections {
			// Refresh the editor snapshot before each insertion; excerpt/anchor
			// resolution follows preceding crease insertions exactly as upstream.
			start := c.api.anchor_in_excerpt(c.id, &editor, value.range.start)!
			if !start.found { return }
			uri := MentionUri{ kind: .terminal_selection, line_count: rust_line_count(&selection.text) }
			a := c.api.anchor_after(c.id, &editor, int(start.value) + selection.placeholder.start)!
			b := c.api.anchor_after(c.id, &editor, int(start.value) + selection.placeholder.end)!
			name := c.api.mention_name(c.id, &uri)!
			icon := c.api.mention_icon(c.id, &uri)!
			crease := c.api.insert_fold_crease(c.id, &editor, &uri, &name, &icon, AnchorRange{ start: a, end: b })!
			if !crease.found {
				message := 'insert_creases returned no ids for terminal selection'
				c.api.log_error(c.id, &message)
				continue
			}
			if store := value.mention_set.upgrade() {
				c.api.insert_terminal_mention(c.id, &store, crease.value, &uri, &selection.text)!
			}
		}
	}
}

fn rust_line_count(value &string) int {
	if value.len == 0 { return 0 }
	mut count := 0
	for b in value.bytes() { if b == `\n` { count++ } }
	if (*value)[value.len - 1] != `\n` { count++ }
	return count
}
