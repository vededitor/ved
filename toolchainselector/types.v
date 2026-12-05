// SPDX-License-Identifier: GPL-3.0-or-later
module toolchainselector

import sync.arc

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut value NativeLease) drop() {
	if !value.released {
		value.released = true
		value.release(value.id)
	}
}

pub struct Entity implements Owned, IClone, Drop {
	owner arc.Arc[NativeLease] @[required]
}

pub struct WeakEntity implements Owned, IClone, Drop {
	owner arc.Weak[NativeLease] @[required]
}

pub fn (value &WeakEntity) clone() WeakEntity { return WeakEntity{ owner: value.owner.clone() } }

pub fn (value &WeakEntity) upgrade() ?Entity {
	return Entity{ owner: value.owner.upgrade() or { return none } }
}

pub fn (mut value WeakEntity) drop() { value.owner.drop() }

pub fn entity(lease NativeLease) Entity { return Entity{ owner: arc.new(lease) } }

pub fn (value &Entity) clone() Entity { return Entity{ owner: value.owner.clone() } }

pub fn (value &Entity) id() u64 { return value.owner.get().id }

pub fn (value &Entity) downgrade() WeakEntity {
	return WeakEntity{ owner: value.owner.downgrade() }
}

pub fn (value &Entity) strong_count() int { return value.owner.strong_count() }

pub fn (value &'a Entity) borrowed_resource['a]() &'a NativeLease { return value.owner.get() }

pub fn (value &'a Entity) get['a]() &'a NativeLease { return value.owner.get() }

pub fn (mut value Entity) drop() { value.owner.drop() }

// Empty SharedString may use static storage; non-empty strings share Arc data.
pub struct SharedText implements Owned, IClone, Drop {
mut:
	values []arc.Arc[string]
}

pub fn (mut value SharedText) drop() {
	for value.values.len > 0 {
		mut owner := value.values.pop()
		owner.drop()
	}
	value.values = []arc.Arc[string]{}
}

pub fn shared_text(value string) SharedText { return SharedText{ values: [arc.new(value)] } }

pub fn (value &SharedText) clone() SharedText {
	return SharedText{
		values: if value.values.len > 0 {
			[value.values[0].clone()]
		} else {
			[]arc.Arc[string]{}
		}
	}
}

pub fn (value &SharedText) text() string {
	return if value.values.len > 0 { value.values[0].get().clone() } else { '' }
}

pub fn (value &SharedText) is_empty() bool {
	return value.values.len == 0 || value.values[0].get().len == 0
}

pub struct AbsPath implements Owned, IClone, Drop {
pub mut:
	native Entity @[required]
}

pub fn (mut path AbsPath) drop() { path.native.drop() }

pub struct RelPath implements Owned, IClone, Drop {
pub mut:
	value SharedText
}

pub fn (mut path RelPath) drop() { path.value.drop() }

pub fn rel_path(value string) RelPath { return RelPath{ value: shared_text(value) } }

pub fn (path &RelPath) clone() RelPath { return RelPath{ value: path.value.clone() } }

pub fn (path &RelPath) is_empty() bool { return path.value.is_empty() }

pub struct ProjectPath implements Owned, IClone, Drop {
pub:
	worktree_id u64
pub mut:
	path RelPath
}

pub fn (mut path ProjectPath) drop() { path.path.drop() }

pub enum PathStyle {
	unix
	windows
}

pub fn (style PathStyle) primary_separator() string {
	return if style == .windows { '\\' } else { '/' }
}

pub struct Worktree implements Owned, Drop {
pub:
	root_entry_is_file bool
pub mut:
	abs_path AbsPath @[required]
}

pub fn (mut worktree Worktree) drop() { worktree.abs_path.drop() }

pub struct BufferFile implements Owned {
pub:
	worktree_id u64
	path        RelPath
}

pub struct JsonValue implements Owned, IClone {
pub:
	native Entity @[required]
}

pub struct Toolchain implements Owned, IClone {
pub mut:
	name          SharedText
	path          SharedText
	language_name SharedText
	as_json       []JsonValue
}

pub fn (a &Toolchain) equals(b &Toolchain) bool {
	return a.name.text() == b.name.text() && a.path.text() == b.path.text() && a.language_name.text() == b.language_name.text()
}

pub enum ScopeKind {
	subproject
	project
	global
}

pub struct ToolchainScope implements Owned, IClone, Drop {
pub:
	kind ScopeKind
pub mut:
	roots []AbsPath
	paths []RelPath
}

pub fn (mut scope ToolchainScope) drop() {
	scope.roots = []AbsPath{}
	scope.paths = []RelPath{}
}

pub fn global_scope() ToolchainScope { return ToolchainScope{ kind: .global } }

pub fn project_scope() ToolchainScope { return ToolchainScope{ kind: .project } }

pub fn subproject_scope(root &AbsPath, relative &RelPath) ToolchainScope {
	return ToolchainScope{ kind: .subproject, roots: [root.clone()], paths: [relative.clone()] }
}

pub fn (scope &ToolchainScope) label() string {
	return match scope.kind {
		.subproject { 'Subproject' }
		.project { 'Project' }
		.global { 'Global' }
	}
}

pub fn (scope &ToolchainScope) description() string {
	return match scope.kind {
		.subproject { "Available only in the subproject you're currently in." }
		.project { 'Available in all locations in your current project.' }
		.global { 'Available in all of your projects on this machine.' }
	}
}

pub struct ToolchainMetadata implements Owned, IClone {
pub:
	term          SharedText
	manifest_name SharedText
}

pub struct UserToolchains implements Owned, IClone {
pub:
	scope      ToolchainScope
	toolchains []Toolchain
}

pub struct Toolchains implements Owned {
pub:
	toolchains []Toolchain
	root_path  RelPath
	// Rust BTreeMap scope ordering, then IndexSet insertion ordering within a group.
	user_toolchains []UserToolchains
}

pub struct Candidate implements Owned, IClone {
pub:
	toolchain Toolchain
	scopes    []ToolchainScope
}

pub struct CandidateSnapshot implements Owned, IClone, Drop {
	owner arc.Arc[[]Candidate] @[required]
}

pub fn candidate_snapshot(values []Candidate) CandidateSnapshot {
	return CandidateSnapshot{ owner: arc.new(values) }
}

pub fn (value &CandidateSnapshot) clone() CandidateSnapshot {
	return CandidateSnapshot{ owner: value.owner.clone() }
}

pub fn (value &'a CandidateSnapshot) get['a]() &'a []Candidate { return value.owner.get() }

pub fn (value &CandidateSnapshot) strong_count() int { return value.owner.strong_count() }

pub fn (mut value CandidateSnapshot) drop() { value.owner.drop() }

pub struct StringMatch implements Owned, IClone {
pub mut:
	candidate_id int
	string_value string
	positions    []int
	score        f64
}

pub struct StringMatchCandidate implements Owned {
pub:
	candidate_id int
	string_value string
}

pub enum PollState {
	pending
	ready
	failed
}

pub struct PathPoll implements Owned {
pub mut:
	state PollState
	paths []AbsPath
	error string
}

pub struct ToolchainPoll implements Owned {
pub mut:
	state  PollState
	values []Toolchain
	error  string
}

pub struct MetadataPoll implements Owned {
pub mut:
	state  PollState
	values []ToolchainMetadata
}

pub struct ToolchainsPoll implements Owned {
pub mut:
	state  PollState
	values []Toolchains
}

pub struct MatchesPoll implements Owned {
pub mut:
	state  PollState
	values []StringMatch
}

pub struct OperationPoll implements Owned {
pub:
	state PollState
	error string
}

pub fn (mut result PathPoll) release() {
	result.paths = []AbsPath{}
	result.error = ''
}

pub fn (mut result ToolchainPoll) release() {
	result.values = []Toolchain{}
	result.error = ''
}

pub fn (mut result MetadataPoll) release() { result.values = []ToolchainMetadata{} }

pub fn (mut result ToolchainsPoll) release() { result.values = []Toolchains{} }

pub fn (mut result MatchesPoll) release() { result.values = []StringMatch{} }

pub struct Channel implements Owned {
pub mut:
	senders   []Entity
	receivers []Entity
}

pub struct WindowHandle {
pub:
	id u64
}

pub enum Action {
	/// Selects a toolchain for the current project.
	select
	/// Adds a new toolchain for the current project.
	add_toolchain
	confirm
	cancel
}

pub enum ViewKind {
	selector
	add_toolchain
	search_picker
	path_picker
}

pub struct PathBrowserDelegate implements Owned {
pub:
	sender      Entity  @[required]
	project     Entity  @[required]
	relative_to AbsPath @[required]
	multiple    bool
	show_hidden bool
	footer      WeakEntity @[required]
}

pub struct PathBrowser implements Owned {
pub mut:
	delegates []PathBrowserDelegate
	receivers []Entity
}

pub struct ScopePickerState implements Owned {
pub:
	entries []Entity
pub mut:
	selected_scope ToolchainScope
}

pub enum InputKind {
	waiting
	resolving
}

pub struct PathInputState implements Owned {
pub mut:
	kind      InputKind
	waiting   []WaitForPath
	resolving []ResolvePath
}

pub struct PathState implements Owned {
pub:
	picker       Entity      @[required]
	subscription NativeLease @[required]
pub mut:
	error []SharedText
	input PathInputState
}

pub struct NameState implements Owned {
pub:
	editor Entity @[required]
pub mut:
	toolchain    Toolchain
	scope_picker ScopePickerState
}

pub enum AddKind {
	path
	name
}

pub struct AddToolchainState implements Owned {
pub:
	identity           WeakEntity @[required]
	project            Entity     @[required]
	language_name      SharedText
	root_path          ProjectPath
	weak               WeakEntity @[required]
	worktree_root_path AbsPath    @[required]
pub mut:
	kind  AddKind
	paths []PathState
	names []NameState
}

pub enum StateKind {
	search
	add_toolchain
}

pub struct State implements Owned, IClone, Drop {
pub:
	kind StateKind
	view Entity @[required]
}

pub fn (mut state State) drop() { state.view.drop() }

pub struct SearchFactory implements Owned {
pub:
	active_toolchains []Toolchain
	workspace         WeakEntity @[required]
	worktree_id       u64
	worktree_root     AbsPath @[required]
	project           Entity  @[required]
	relative_path     RelPath
	language_name     SharedText
}

pub struct SearchFactoryRef implements Owned, IClone, Drop {
	owner arc.Arc[SearchFactory] @[required]
}

pub fn search_factory_ref(value SearchFactory) SearchFactoryRef {
	return SearchFactoryRef{ owner: arc.new(value) }
}

pub fn (value &SearchFactoryRef) clone() SearchFactoryRef {
	return SearchFactoryRef{ owner: value.owner.clone() }
}

pub fn (value &'a SearchFactoryRef) get['a]() &'a SearchFactory { return value.owner.get() }

pub fn (mut value SearchFactoryRef) drop() { value.owner.drop() }

pub struct ToolchainSelector implements Owned {
pub:
	identity            WeakEntity       @[required]
	create_search_state SearchFactoryRef @[required]
	project             Entity           @[required]
	language_name       SharedText
	worktree_id         u64
	relative_path       RelPath
pub mut:
	state State @[required]
}

pub struct SelectorFactory implements Owned {
pub:
	workspace         WeakEntity @[required]
	project           Entity     @[required]
	active_toolchains []Toolchain
	worktree_id       u64
	worktree_root     AbsPath @[required]
	relative_path     RelPath
	language_name     SharedText
}

pub struct ToolchainSelectorDelegate implements Owned {
pub:
	identity               WeakEntity @[required]
	toolchain_selector     WeakEntity @[required]
	workspace              WeakEntity @[required]
	worktree_id            u64
	worktree_abs_path_root AbsPath @[required]
	project                Entity  @[required]
pub mut:
	candidates            CandidateSnapshot @[required]
	matches               []StringMatch
	selected              int
	relative_path         RelPath
	placeholder           SharedText
	add_toolchain_text    SharedText
	focus                 Entity @[required]
	fetch_candidates_task []FetchCandidates
}

// GPUI creates/stores local view/delegate values and routes typed update
// callbacks to their apply methods below. No source algorithms live in Host.
pub interface Host {
mut:
	observe_new_workspaces()
	register_workspace_action(workspace &Entity, action Action)
	active_selector(workspace &Entity) ?Entity
	active_item(workspace &Entity) ?Entity
	as_editor(item &Entity) ?Entity
	active_buffer(editor &Entity) ?Entity
	buffer_language(buffer &Entity) ?SharedText
	buffer_file(buffer &Entity) ?BufferFile
	workspace_project(workspace &Entity) Entity
	worktree(project &Entity, id u64) ?Worktree
	path_style(project &Entity) PathStyle
	path_lossy(path &AbsPath) string
	path_parent(path &AbsPath, style PathStyle) ?AbsPath
	path_equal(a &AbsPath, b &AbsPath) bool
	native_strip_prefix_utf8(path &SharedText, root &AbsPath) ?string
	rel_parent(path &RelPath) ?RelPath
	rel_display(path &RelPath, style PathStyle) string
	project_path_starts_with(path &ProjectPath, root &ProjectPath) bool
	current_dir() !AbsPath
	path_from_string(path string) AbsPath
	one_shot() Channel
	new_identity(kind ViewKind) Entity
	new_path_picker(identity Entity, delegate PathBrowserDelegate) Entity
	replace_path_picker(picker &Entity, delegate PathBrowserDelegate)
	set_picker_query(picker &Entity, query string)
	subscribe_path_dismiss(picker &Entity, add WeakEntity) NativeLease
	new_add_view(identity Entity, model AddToolchainState) Entity
	new_search_picker(identity Entity, delegate ToolchainSelectorDelegate) Entity
	focus_handle(view &Entity) Entity
	focus(handle &Entity)
	contains_focused(handle &Entity) bool
	new_focus() Entity
	new_single_line_editor(text string) Entity
	editor_text(editor &Entity) string
	editor_is_empty(editor &Entity) bool
	notify(target &NativeLease)
	stop_propagation()
	emit_dismiss(target &NativeLease)
	schedule_add_poll(target WeakEntity)
	schedule_picker_poll(target WeakEntity)
	spawn_toggle(task ToggleTask)
	spawn_persist(task PersistTask)
	update_selector(target &NativeLease, update SelectorUpdate) !
	update_picker(target &NativeLease, update PickerUpdate) !PickerReply
	toggle_modal(workspace &NativeLease, factory SelectorFactory)
	picker_query(picker &NativeLease) string
	refresh_placeholder(picker &NativeLease)
	picker_update_matches(picker &NativeLease, query string)
	begin_active_toolchain(project &Entity, path ProjectPath, language SharedText) Entity
	poll_active_toolchain(task &Entity) ToolchainPoll
	poll_paths(receiver &Entity) PathPoll
	begin_resolve_toolchain(project &Entity, path AbsPath, language SharedText) Entity
	poll_resolve_toolchain(task &Entity) ToolchainPoll
	find_project_path(project &Entity, path &SharedText) ?ProjectPath
	add_toolchain(project &Entity, toolchain Toolchain, scope ToolchainScope)
	remove_toolchain(project &Entity, toolchain Toolchain, scope ToolchainScope)
	language_registry(project &Entity) Entity
	begin_toolchain_metadata(registry Entity, language SharedText) Entity
	poll_toolchain_metadata(task &Entity) MetadataPoll
	begin_available_toolchains(project &Entity, path ProjectPath, language SharedText) Entity
	poll_available_toolchains(task &Entity) ToolchainsPoll
	to_title_case(value &SharedText) string
	unicode_lowercase(value &SharedText) string
	background_executor() Entity
	begin_match_strings(candidates []StringMatchCandidate, query string, smart_case bool, penalize_length bool, max_results int, cancel arc.Atomic[bool], executor Entity) Entity
	poll_match_strings(task &Entity) MatchesPoll
	workspace_database_id(workspace &NativeLease) ?u64
	project_for_workspace(workspace &NativeLease) Entity
	workspace_db() Entity
	begin_set_toolchain(db &Entity, workspace_id u64, root AbsPath, relative RelPath, toolchain Toolchain) Entity
	poll_set_toolchain(task &Entity) OperationPoll
	begin_activate_toolchain(project &Entity, path ProjectPath, toolchain Toolchain) Entity
	poll_activation(task &Entity) bool
	platform_os() string
	dispatch_action(action Action)
	log_error(message string)
}
