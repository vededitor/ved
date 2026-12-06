module deletepathtool

pub fn execute(work RunWork) ToolOutcome {
	mut owner := work
	input := receive(owner.inputs.pop()) or { return failed(err.msg()) }
	path := input.path.clone()
	decision := owner.runtime.get().decide_permission_for_path(&name, &path)
	if decision.kind == .deny { return failed(decision.reason.clone()) }
	fs := owner.project.get().filesystem()
	roots := canonical_roots(owner.runtime.get().canonicalize_worktree_roots(&owner.project, &fs))
	global_files := owner.runtime.get().global_skill_files(&owner.project)
	if skills_directory(global_files.get().is_skills_dir(path.clone())) {
		return failed('Cannot delete the global agent skills directory itself. Delete a skill directory or file beneath it instead.')
	}
	global_path := descendant(global_files.get().resolve_descendant(path.clone()))
	symlink_target := owner.runtime.get().detect_symlink_escape(owner.project.get(), &path, &roots)
	settings := sensitive_kind(owner.runtime.get().sensitive_settings_kind(path.clone(), roots.clone(), fs.clone()))
	global_settings := owner.runtime.get().global_skill_settings_kind(&global_path)
	settings_kind := if existing := settings { ?SensitiveSettingsKind(existing.clone()) } else { global_settings }
	decision_kind := if decision.kind == .allow && settings_kind != none { DecisionKind.confirm } else { decision.kind }
	mut authorizations := []AuthorizationFuture{}
	if canonical_target := symlink_target {
		authorizations << owner.runtime.get().authorize_symlink_access(SymlinkAuthorization{tool_name: name.to_owned(), path: path.clone(), canonical_target: canonical_target.clone()}, owner.events.get())
	} else {
		match decision_kind {
			.allow {}
			.confirm {
				authorizations << owner.runtime.get().authorize_with_sensitive_settings(SensitiveAuthorization{
					settings: settings_kind
					context: PermissionContext{tool_name: name.to_owned(), paths: [path.clone()]}
					title: 'Delete ${markdown_inline_code(&path)}'
				}, owner.events.get())
			}
			.deny {}
		}
	}
	if authorizations.len > 0 { authorize(authorizations.pop()) or { return failed(err.msg()) } }
	if global_path != none {
		deletion := global_files.get().apply(GlobalSkillFileOperation{path: path.clone()})
		mut result := owner.runtime.get().select_delete(deletion, owner.events.get().cancelled_by_user())
		if result.cancelled { return failed('Delete cancelled by user') }
		if result.errors.len > 0 { failure := result.errors.pop(); return failed('Deleting ${path}: ${failure}') }
		return ToolOutcome{succeeded: true, text: 'Deleted ${path}'}
	}
	project_path := owner.project.get().find_project_path(&path) or { return not_in_project(&path) }
	snapshot := owner.project.get().worktree_snapshot(project_path.worktree_id) or { return not_in_project(&path) }
	mut channel := owner.runtime.get().channel(256)
	sender := channel.senders.pop()
	mut receiver := channel.receivers.pop()
	owner.runtime.get().background_spawn_detached(TraversalWork{project_path: project_path.clone(), snapshot: snapshot, sender: sender})
	for {
		mut result := owner.runtime.get().select_path(mut receiver, owner.events.get().cancelled_by_user())
		if result.cancelled { return failed('Delete cancelled by user') }
		if result.paths.len > 0 {
			opening := owner.project.get().open_buffer(result.paths.pop())
			if buffer := opened_buffer(opening) {
				owner.action_log.get().will_delete_buffer(buffer_owner(buffer.clone()))
				drop_owned(buffer)
			}
		} else { break }
	}
	if deletion := owner.project.get().delete_file(project_path) {
		mut result := owner.runtime.get().select_delete(deletion, owner.events.get().cancelled_by_user())
		if result.cancelled { return failed('Delete cancelled by user') }
		if result.errors.len > 0 { failure := result.errors.pop(); return failed('Deleting ${path}: ${failure}') }
	} else { return not_in_project(&path) }
	return ToolOutcome{succeeded: true, text: 'Deleted ${path}'}
}

// The imported MarkdownInlineCode formatter uses Unicode whitespace and a
// delimiter longer than any embedded backtick run. This narrow adapter retains
// that formatting exactly for the permission prompt title.
pub fn markdown_inline_code(input &string) string {
	mut chars := []rune{}
	mut all_whitespace := true
	mut consecutive := 0
	mut longest := 0
	for ch in input.runes() {
		whitespace := (ch >= 9 && ch <= 13) || ch == 32 || ch == 0x85 || ch == 0xa0 || ch == 0x1680 || (ch >= 0x2000 && ch <= 0x200a) || ch == 0x2028 || ch == 0x2029 || ch == 0x202f || ch == 0x205f || ch == 0x3000
		if whitespace { chars << ` ` } else { chars << ch; all_whitespace = false }
		if ch == `\`` { consecutive++; if consecutive > longest { longest = consecutive } } else { consecutive = 0 }
	}
	text := chars.string()
	if all_whitespace { return '`${text}`' }
	backticks := '`'.repeat(longest + 1)
	space := if text[0] == `\`` || text[text.len - 1] == `\`` || (text[0] == ` ` && text[text.len - 1] == ` `) { ' ' } else { '' }
	return '${backticks}${space}${text}${space}${backticks}'
}
