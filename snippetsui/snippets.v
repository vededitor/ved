// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/snippets_ui/src/snippets_ui.rs.
module snippetsui

import sync.arc

pub const global_scope_name = 'global'
pub const global_scope_file_name = 'snippets'
pub struct ScopeName implements Owned { pub: value string }
pub struct ScopeFileName implements Owned { pub: value string }
pub fn (name ScopeFileName) with_extension() string { return '${name.value}.json' }
pub fn scope_file_name(name ScopeName) ScopeFileName {
	if name.value == global_scope_name { return ScopeFileName{value: global_scope_file_name} }
	return ScopeFileName{value: name.value}
}
pub fn scope_name(name ScopeFileName) ScopeName {
	if name.value == global_scope_file_name { return ScopeName{value: global_scope_name} }
	return ScopeName{value: name.value}
}
pub enum Action {
	/// Opens the snippets configuration file.
	configure_snippets
	/// Opens the snippets folder in the file manager.
	open_folder
}
pub struct WorkspaceIdentity implements Copy { pub: id u64 }
pub struct SelectorIdentity implements Copy { pub: id u64 focus_id u64 }
pub struct Language implements IClone {
pub:
	name string
	path_suffixes []string
	load_error ?string
}
pub struct LanguageRegistry implements Owned { pub: languages []Language }
// LanguageName's pinned adapter: Plain Text uses plaintext; all other names
// are lowercased, then path separators are removed from the snippet scope ID.
pub fn snippet_scope_id(name &string) string {
	return if *name == 'Plain Text' { 'plaintext' } else { name.to_lower().replace('/', '').replace('\\', '') }
}
pub struct DirectoryEntry implements IClone {
pub:
	name string
	valid_utf8 bool = true
	error_message ?string
}
// The host supplies filesystem, workspace, GPUI event, and native-opening
// effects. No placeholder silently claims that it opened a real file/window.
pub interface Host {
mut:
	observe_workspaces() !
	register_action(workspace u64, action Action) !
	toggle_modal(workspace u64) !bool
	read_dir(path &string) ![]DirectoryEntry
	create_dir_all(path &string) !
	open_with_system(path &string) !
	open_file(workspace u64, path &string, visible_none bool) !
	notify_error(workspace u64, message string)
	log_error(message string)
	dismiss(selector u64)
	notify_picker(selector u64)
}
pub fn init(mut host Host) ! { host.observe_workspaces()! }
pub fn register(workspace &WorkspaceIdentity, mut host Host) ! {
	host.register_action(workspace.id, .configure_snippets)!
	host.register_action(workspace.id, .open_folder)!
}
pub struct Configuration implements Owned { pub: selector []ScopeSelector }
pub fn configure_snippets(workspace &arc.Arc[WorkspaceIdentity], registry arc.Arc[LanguageRegistry], directory string, selector_id u64, focus_id u64, mut host Host) !Configuration {
	if !host.toggle_modal(workspace.get().id)! { return Configuration{} }
	selector := new_selector(registry, workspace.downgrade(), directory, selector_id, focus_id, mut host)
	return Configuration{selector: [selector]}
}
pub fn open_folder(workspace &WorkspaceIdentity, directory &string, mut host Host) ! {
	host.create_dir_all(directory) or { host.notify_error(workspace.id, err.msg()) }
	// The source opens the folder even when creation produced a notification.
	host.open_with_system(directory)!
}
pub struct Candidate implements IClone {
pub:
	id int
	text string
}
pub struct StringMatch implements IClone {
pub:
	candidate_id int
	text string
	positions []int
	score f64
}
pub struct ScopeSelector implements Owned {
pub:
	identity arc.Arc[SelectorIdentity]
pub mut:
	delegate ScopeSelectorDelegate
}
pub struct ScopeSelectorDelegate implements Owned {
	workspace arc.Weak[WorkspaceIdentity]
	scope_selector arc.Weak[SelectorIdentity]
	language_registry arc.Arc[LanguageRegistry]
	directory string
	candidates []Candidate
	existing_scopes map[string]bool
mut:
	matches []StringMatch
	selection int
}
pub fn new_selector(registry arc.Arc[LanguageRegistry], workspace arc.Weak[WorkspaceIdentity], directory string, selector_id u64, focus_id u64, mut host Host) ScopeSelector {
	identity := arc.new(SelectorIdentity{id: selector_id, focus_id: focus_id})
	delegate := new_delegate(workspace, identity.downgrade(), registry, directory, mut host)
	return ScopeSelector{identity: identity, delegate: delegate}
}
pub fn (selector &ScopeSelector) focus_handle() u64 { return selector.identity.get().focus_id }
pub struct SelectorView implements Owned { pub: picker arc.Arc[SelectorIdentity] vertical bool = true }
pub fn (selector &ScopeSelector) render() SelectorView { return SelectorView{picker: selector.identity.clone()} }
pub fn new_delegate(workspace arc.Weak[WorkspaceIdentity], selector arc.Weak[SelectorIdentity], registry arc.Arc[LanguageRegistry], directory string, mut host Host) ScopeSelectorDelegate {
	mut candidates := [Candidate{id: 0, text: global_scope_name}]
	for index, language in registry.get().languages { candidates << Candidate{id: index + 1, text: language.name.clone()} }
	mut existing_scopes := map[string]bool{}
	entries := host.read_dir(&directory) or {
		host.log_error(err.msg())
		[]DirectoryEntry{}
	}
	for entry in entries {
		if message := entry.error_message { host.log_error(message.clone()); continue }
		if !entry.valid_utf8 || !entry.name.ends_with('.json') || entry.name.len <= 5 { continue }
		stem := entry.name[..entry.name.len - 5]
		existing_scope := scope_name(ScopeFileName{value: stem})
		existing_scopes[existing_scope.value] = true
	}
	return ScopeSelectorDelegate{workspace: workspace, scope_selector: selector, language_registry: registry, directory: directory, candidates: candidates, existing_scopes: existing_scopes}
}
pub struct IconCatalog {
pub:
	by_path map[string]string
	default_icon ?string
	tool_web_icon string
}
pub fn (delegate &ScopeSelectorDelegate) scope_icon(language &Language, icons &IconCatalog) ?string {
	for suffix in language.path_suffixes {
		if icon := icons.by_path[suffix] { return icon.clone() }
	}
	if icon := icons.default_icon { return icon.clone() }
	return none
}
pub fn name() string { return 'snippet scope selector' }
pub fn (_ &ScopeSelectorDelegate) placeholder_text() string { return 'Select snippet scope...' }
pub fn (delegate &ScopeSelectorDelegate) match_count() int { return delegate.matches.len }
pub fn (delegate &ScopeSelectorDelegate) selected_index() int { return delegate.selection }
pub fn (mut delegate ScopeSelectorDelegate) set_selected_index(index int) {
	assert index >= 0
	delegate.selection = index
}
// The detached source future becomes an owned task. It holds a strong
// workspace lease after Weak::upgrade and the shared language registry until
// the host resolves/open request completes.
pub struct OpenTask implements Owned {
	workspace arc.Arc[WorkspaceIdentity]
	registry arc.Arc[LanguageRegistry]
	scope string
	directory string
}
pub fn (delegate &ScopeSelectorDelegate) confirm(mut host Host) ?OpenTask {
	defer { delegate.dismissed(mut host) }
	if delegate.selection >= delegate.matches.len { return none }
	matched := &delegate.matches[delegate.selection]
	if matched.candidate_id < 0 || matched.candidate_id >= delegate.candidates.len { return none }
	workspace := delegate.workspace.upgrade() or { return none }
	return OpenTask{workspace: workspace, registry: delegate.language_registry.clone(), scope: delegate.candidates[matched.candidate_id].text.clone(), directory: delegate.directory.clone()}
}
fn path_join(directory &string, file &string) string {
	return if directory.ends_with('/') { '${*directory}${*file}' } else { '${*directory}/${*file}' }
}
pub fn (task OpenTask) run(mut host Host) ! {
	execute_open_task(task, mut host)!
}
// A free by-value function makes the task transfer explicit; a read-only
// method receiver can otherwise be inferred as a borrow by V.
fn execute_open_task(task OpenTask, mut host Host) ! {
	mut filename := ''
	if task.scope.to_lower() == global_scope_name {
		filename = global_scope_file_name
	} else {
		mut found := false
		for language in task.registry.get().languages {
			if language.name == task.scope {
				if message := language.load_error { return error(message) }
				filename = snippet_scope_id(&language.name)
				found = true
				break
			}
		}
		if !found { return error('language not found: ${task.scope}') }
	}
	file := ScopeFileName{value: filename}.with_extension()
	path := path_join(&task.directory, &file)
	host.open_file(task.workspace.get().id, &path, true)!
}
pub fn (delegate &ScopeSelectorDelegate) dismissed(mut host Host) {
	if selector := delegate.scope_selector.upgrade() { host.dismiss(selector.get().id) }
}
pub interface FuzzyMatcher {
	match_strings(candidates &[]Candidate, query &string, case_sensitive bool, smart_case bool, max_results int) ![]StringMatch
}
pub struct MatchTask implements Owned {
	candidates []Candidate
	query string
}
pub fn (delegate &ScopeSelectorDelegate) update_matches(query string) MatchTask {
	return MatchTask{candidates: delegate.candidates.clone(), query: query}
}
pub fn (task MatchTask) run(matcher &FuzzyMatcher) ![]StringMatch {
	return execute_match_task(task, matcher)
}
fn execute_match_task(task MatchTask, matcher &FuzzyMatcher) ![]StringMatch {
	if task.query.len == 0 {
		mut matches := []StringMatch{cap: task.candidates.len}
		for index, candidate in task.candidates {
			matches << StringMatch{candidate_id: index, text: candidate.text.clone()}
		}
		return matches
	}
	return matcher.match_strings(&task.candidates, &task.query, false, true, 100)
}
pub fn (mut delegate ScopeSelectorDelegate) accept_matches(matches []StringMatch, mut host Host) {
	delegate.matches = matches
	maximum := if delegate.matches.len == 0 { 0 } else { delegate.matches.len - 1 }
	if delegate.selection > maximum { delegate.selection = maximum }
	if selector := delegate.scope_selector.upgrade() { host.notify_picker(selector.get().id) }
}
pub struct ListItem implements Owned {
pub:
	id int
	inset bool = true
	spacing string = 'Sparse'
	selected bool
	icon ?string
	icon_muted bool = true
	label string
	positions []int
	file_label ?string
	file_label_muted bool = true
	file_label_size string = 'Small'
	gap_x_rems f32 = 0.5
}
pub fn (delegate &ScopeSelectorDelegate) render_match(index int, selected bool, file_icons bool, icons &IconCatalog) ?ListItem {
	if index < 0 || index >= delegate.matches.len { return none }
	matched := &delegate.matches[index]
	if matched.candidate_id < 0 || matched.candidate_id >= delegate.candidates.len { return none }
	candidate := &delegate.candidates[matched.candidate_id]
	scope := snippet_scope_id(&candidate.text)
	mut file_label := ?string(none)
	if scope in delegate.existing_scopes { file_label = scope_file_name(ScopeName{value: scope.clone()}).with_extension() }
	mut language_icon := ?string(none)
	if file_icons {
		for language in delegate.language_registry.get().languages {
			if language.name == matched.text { language_icon = delegate.scope_icon(&language, icons); break }
		}
		if language_icon == none { language_icon = icons.tool_web_icon.clone() }
	}
	return ListItem{id: index, selected: selected, icon: language_icon, label: matched.text.clone(), positions: matched.positions.clone(), file_label: file_label}
}
