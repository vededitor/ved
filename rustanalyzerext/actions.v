module rustanalyzerext

pub fn is_rust_language(language &string) bool { return *language == 'Rust' }

pub fn apply_related_actions(editor &EditorState, mut host Host) ! {
	if editor.project.len > 0 {
		statuses := host.language_server_names(&editor.project[0])
		if rust_analyzer_name in statuses {
			for action in [ActionKind.cancel_flycheck, .run_flycheck, .clear_flycheck] {
				host.register_action(editor.target, action)!
			}
		}
	}
	mut has_rust := false
	for language in &editor.buffer_languages {
		if is_rust_language(language) { has_rust = true; break }
	}
	if has_rust {
		for action in [ActionKind.go_to_parent_module, .expand_macro_recursively, .open_docs] {
			host.register_action(editor.target, action)!
		}
	}
}

fn find_match(editor &EditorState, mut host Host) !SelectionMatchOption {
	language := 'Rust'
	server := rust_analyzer_name
	return host.find_specific_language_server(editor, &language, &server)
}

fn selected_job(kind ActionKind, editor &EditorState, selected &SelectionMatch, navigation []Handle, mut host Host) !Job {
	lsp_store := host.lsp_store(&editor.project[0])!
	return Job{
		kind: kind
		project: editor.project[0].clone()
		buffer: [selected.buffer.clone()]
		language: if kind == .expand_macro_recursively { [selected.language.clone()] } else { []Handle{} }
		anchor: selected.anchor.clone()
		server_id: selected.server_id
		upstream: host.upstream_client(&lsp_store)
		lsp_store: [lsp_store]
		editor: editor.target
		workspace: editor.workspace.clone()
		navigation: navigation
	}
}

pub fn go_to_parent_module(editor &EditorState, mut host Host) !bool {
	if editor.selection_count == 0 || editor.project.len == 0 { return false }
	selected := find_match(editor, mut host)!
	if selected.values.len == 0 { return false }
	navigation := host.navigation_entry(editor, &editor.newest_head)!
	host.spawn(selected_job(.go_to_parent_module, editor, &selected.values[0], [navigation], mut host)!)!
	return true
}

pub fn expand_macro_recursively(editor &EditorState, mut host Host) !bool {
	if editor.project.len == 0 || editor.workspace.len == 0 { return false }
	selected := find_match(editor, mut host)!
	if selected.values.len == 0 { return false }
	host.spawn(selected_job(.expand_macro_recursively, editor, &selected.values[0], []Handle{}, mut host)!)!
	return true
}

pub fn open_docs(editor &EditorState, mut host Host) !bool {
	if editor.selection_count == 0 || editor.project.len == 0 || editor.workspace.len == 0 { return false }
	selected := find_match(editor, mut host)!
	if selected.values.len == 0 { return false }
	host.spawn(selected_job(.open_docs, editor, &selected.values[0], []Handle{}, mut host)!)!
	return true
}

fn start_flycheck(editor &EditorState, kind ActionKind, use_start bool, mut host Host) !bool {
	if editor.project.len == 0 { return false }
	snapshot := host.multibuffer_snapshot(editor)!
	defer { drop_owned(snapshot) }
	mut path := []ProjectPath{}
	for selection in &editor.disjoint_selections {
		anchor := if use_start { &selection.start } else { &selection.head }
		candidate := host.path_for_anchor(&editor.project[0], &snapshot, anchor)
		if candidate.len > 0 { path << candidate[0].clone(); break }
	}
	host.spawn(Job{kind: kind, project: editor.project[0].clone(), path: path})!
	return true
}

pub fn cancel_flycheck_action(editor &EditorState, mut host Host) !bool {
	return start_flycheck(editor, .cancel_flycheck, true, mut host)
}
pub fn run_flycheck_action(editor &EditorState, mut host Host) !bool {
	return start_flycheck(editor, .run_flycheck, false, mut host)
}
pub fn clear_flycheck_action(editor &EditorState, mut host Host) !bool {
	return start_flycheck(editor, .clear_flycheck, false, mut host)
}
