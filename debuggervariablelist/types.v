// SPDX-License-Identifier: GPL-3.0-or-later
// crates/debugger_ui/src/session/running/variable_list.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module debuggervariablelist

import sync.arc

pub const indent_step_size = f32(10)

pub enum NativeKind {
	view
	session
	stack_frames
	memory
	running
	focus
	subscription
	editor
	menu
}

// Each lease is a transferred native strong reference. Its adapter releases
// that reference exactly once when the final V Arc owner disappears.
pub struct Native implements Drop {
pub:
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

@[markused]
pub fn (mut native Native) drop() { native.release(native.kind, native.id) }

pub fn own_native(id u64, kind NativeKind, release fn (NativeKind, u64)) arc.Arc[Native] {
	return arc.new(Native{ id: id, kind: kind, release: release })
}

pub struct EntryState implements Copy {
pub mut:
	depth            int
	is_expanded      bool
	has_children     bool
	parent_reference i64
}

pub struct PathNames {
pub:
	names []string
}

pub struct EntryPath implements Drop {
pub mut:
	leaf_name []string
	indices   arc.Arc[PathNames] @[required]
}

@[markused]
pub fn (mut path EntryPath) drop() {
	path.leaf_name = []
	path.indices.drop()
}

pub fn for_watcher(expression string) EntryPath {
	return EntryPath{ leaf_name: [expression], indices: arc.new(PathNames{}) }
}

pub fn for_scope(name string) EntryPath {
	return EntryPath{ leaf_name: [name], indices: arc.new(PathNames{}) }
}

pub fn (path &EntryPath) clone() EntryPath {
	return EntryPath{ leaf_name: path.leaf_name.clone(), indices: path.indices.clone() }
}

pub fn (path &EntryPath) with_name(name string) EntryPath {
	return EntryPath{ leaf_name: [name], indices: path.indices.clone() }
}

/// Create a new child of this variable path
pub fn (path &EntryPath) with_child(name string) EntryPath {
	mut names := path.indices.get().names.clone()
	names << name
	return EntryPath{ indices: arc.new(PathNames{ names: names }) }
}

pub fn (path &EntryPath) key() string {
	mut result := if path.leaf_name.len == 0 {
		'N'.to_owned()
	} else {
		'S${path.leaf_name[0].len}:${path.leaf_name[0]}'
	}
	for name in path.indices.get().names { result += '${name.len}:${name}' }
	return result
}

pub fn (path &EntryPath) same(other &EntryPath) bool { return path.key() == other.key() }

pub enum PresentationKind {
	unknown
	class
	base_class
	inner_class
	most_derived_class
	data
	other
}

pub enum ScopeHint {
	absent
	locals
	other
}

pub struct Watcher implements IClone {
pub:
	expression          string
	value               string
	variables_reference i64
	presentation_hint   PresentationKind
}

pub struct Variable implements IClone {
pub:
	name                 string
	value                string
	variables_reference  i64
	presentation_hint    PresentationKind
	type_hint            string
	has_type_hint        bool
	evaluate_name        string
	has_evaluate_name    bool
	memory_reference     string
	has_memory_reference bool
}

pub struct Scope implements IClone {
pub:
	name                string
	variables_reference i64
	expensive           bool
	presentation_hint   ScopeHint
}

pub enum EntryKind {
	watcher
	variable
	scope
}

pub struct DapEntry implements IClone, Drop {
pub mut:
	kind     EntryKind
	watcher  Watcher
	variable Variable
	scope    Scope
}

@[markused]
pub fn (mut entry DapEntry) drop() {
	entry.watcher = Watcher{}
	entry.variable = Variable{}
	entry.scope = Scope{}
}

pub fn (entry &'a DapEntry) as_watcher['a]() ?&'a Watcher {
	if entry.kind == .watcher { return &entry.watcher }
	return none
}

pub fn (entry &'a DapEntry) as_variable['a]() ?&'a Variable {
	if entry.kind == .variable { return &entry.variable }
	return none
}

pub fn (entry &'a DapEntry) as_scope['a]() ?&'a Scope {
	if entry.kind == .scope { return &entry.scope }
	return none
}

pub struct ListEntry {
pub:
	entry DapEntry
	path  EntryPath @[required]
}

pub fn (entry &ListEntry) clone() ListEntry {
	return ListEntry{ entry: entry.entry.clone(), path: entry.path.clone() }
}

pub fn (entry &'a ListEntry) as_watcher['a]() ?&'a Watcher { return entry.entry.as_watcher() }

pub fn (entry &'a ListEntry) as_variable['a]() ?&'a Variable { return entry.entry.as_variable() }

pub fn (entry &'a ListEntry) as_scope['a]() ?&'a Scope { return entry.entry.as_scope() }

pub fn (entry &ListEntry) item_id() string {
	mut id := match entry.entry.kind {
		.watcher { 'watcher-${entry.entry.watcher.expression}' }
		.variable { 'variable-${entry.entry.variable.name}' }
		.scope { 'scope-${entry.entry.scope.name}' }
	}
	for name in entry.path.indices.get().names { id += '-${name}' }
	return id
}

pub fn (entry &ListEntry) item_value_id() string { return '${entry.item_id()}-value' }

/// Expands the selected variable entry to show its children.
/// Collapses the selected variable entry to hide its children.
/// Copies the variable name to the clipboard.
/// Copies the variable value to the clipboard.
/// Edits the value of the selected variable.
/// Adds the selected variable to the watch list.
/// Removes the selected variable from the watch list.
/// Jump to variable's memory location.
pub enum Action {
	first
	last
	previous
	next
	cancel
	confirm
	expand
	collapse
	copy_name
	copy_value
	edit
	add_watch
	remove_watch
	toggle_data
	go_memory
}

pub enum Access {
	read
	write
	read_write
}

pub struct DataContext {
pub:
	variables_reference i64
	name                string
}

pub struct DataInfo implements IClone {
pub:
	has_data_id      bool
	data_id          string
	has_access_types bool
	access_types     []Access
}

pub struct Capabilities implements Copy {
pub:
	set_variable     bool
	data_breakpoints bool
	read_memory      bool
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Color implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct Theme {
pub:
	panel         Color
	hover         Color
	marked_active Color
	disabled      Color
	muted         Color
	syntax        map[string]Color
}

pub struct VariableColor {
pub:
	name  ?Color
	value ?Color
}

pub struct EntryColors {
pub:
	default_color Color
	hover         Color
	marked_active Color
}

pub fn get_entry_color(theme &Theme) EntryColors {
	return EntryColors{ default_color: theme.panel, hover: theme.hover, marked_active: theme.marked_active }
}

pub enum Call {
	new_focus
	subscribe_frames
	subscribe_session
	subscribe_focus_out
	new_editor
	new_menu
	subscribe_menu
	focus
	write_clipboard
	set_variable
	refresh_watchers
	remove_watcher
	go_to_memory
	activate_memory
	data_info
	evaluate
	add_watcher
	create_data_breakpoint
}

pub struct Request implements Drop {
pub mut:
	call         Call
	entity       u64
	other_entity u64
	frame        ?i64
	reference    i64
	text         string
	other        string
	flag         bool
	font_size    string
	select_all   bool
	weak         []arc.Weak[Native]
	context      []arc.Arc[DataContext]
	access       []Access
	menu         []MenuItem
	retained     []arc.Arc[Native]
}

@[markused]
pub fn (mut request Request) drop() {
	request.text = ''
	request.other = ''
	request.font_size = ''
	request.weak = []
	request.context = []
	request.access = []
	request.menu = []
	request.retained = []
}

pub struct Reply {
pub mut:
	handles []arc.Arc[Native]
}

// A native future is owned until completion or cancellation. Its release
// callback releases the actual future and cancels it when still pending.
pub struct Operation implements Drop {
pub:
	id      u64
	release fn (u64, bool) @[required]
pub mut:
	completed bool
mut:
	released bool
}

@[markused]
pub fn (mut operation Operation) drop() {
	if operation.released { return }
	operation.released = true
	operation.release(operation.id, !operation.completed)
}

pub struct Poll {
pub:
	pending   bool
	text      string
	has_text  bool
	data_info []DataInfo
}

pub interface Host {
mut:
	invoke(request Request) !Reply
	start(session &arc.Arc[Native], request Request) !Operation
	poll(operation &Operation) !Poll
	scopes(session &arc.Arc[Native], frame i64) []Scope
	variables(session &arc.Arc[Native], reference i64) []Variable
	watchers(session &arc.Arc[Native]) []Watcher
	capabilities(session &arc.Arc[Native]) Capabilities
	editor_text(editor &arc.Arc[Native]) string
	is_alphabetic(character rune) bool
}

pub struct PlaceholderHost {}

pub fn (mut host PlaceholderHost) invoke(request Request) !Reply {
	return error('debuggervariablelist native ${request.call} is not connected')
}

pub fn (mut host PlaceholderHost) start(_ &arc.Arc[Native], request Request) !Operation {
	return error('debuggervariablelist native future ${request.call} is not connected')
}

pub fn (mut host PlaceholderHost) poll(_ &Operation) !Poll {
	return error('debuggervariablelist native future poll is not connected')
}

pub fn (mut host PlaceholderHost) scopes(_ &arc.Arc[Native], _ i64) []Scope {
	panic('Session.scopes is not connected')
}

pub fn (mut host PlaceholderHost) variables(_ &arc.Arc[Native], _ i64) []Variable {
	panic('Session.variables is not connected')
}

pub fn (mut host PlaceholderHost) watchers(_ &arc.Arc[Native]) []Watcher {
	panic('Session.watchers is not connected')
}

pub fn (mut host PlaceholderHost) capabilities(_ &arc.Arc[Native]) Capabilities {
	panic('Session.capabilities is not connected')
}

pub fn (mut host PlaceholderHost) editor_text(_ &arc.Arc[Native]) string {
	panic('Editor.text is not connected')
}

pub fn (mut host PlaceholderHost) is_alphabetic(_ rune) bool {
	panic('Rust Unicode Alphabetic property adapter is not connected')
}

fn allocate(request Request, mut host Host) !arc.Arc[Native] {
	mut reply := host.invoke(request)!
	if reply.handles.len == 0 { return error('native adapter returned no strong entity lease') }
	return reply.handles.pop()
}

pub struct UiContext {
pub mut:
	notifications        int
	propagations_stopped int
	focused              u64
	list_contains_focus  bool
	menu_contains_focus  bool
	text_pixels          f32 = 14
	content_width        f32 = 240
	logs                 []string
	detached             []Work
	updates              []UiUpdate
}

pub struct EditedPath implements Drop {
pub mut:
	path   EntryPath       @[required]
	editor arc.Arc[Native] @[required]
}

@[markused]
pub fn (mut edited EditedPath) drop() {
	edited.editor.drop()
	edited.path.drop()
}

pub struct OpenMenu {
pub:
	menu         arc.Arc[Native] @[required]
	position     Point
	subscription arc.Arc[Native] @[required]
	items        []MenuItem
}

pub struct MenuItem implements IClone {
pub:
	label     string
	action    Action
	access    []Access
	separator bool
}

pub struct VariableList {
pub mut:
	identity                arc.Arc[Native]  @[required]
	session                 arc.Arc[Native]  @[required]
	memory_view             arc.Arc[Native]  @[required]
	weak_running            arc.Weak[Native] @[required]
	focus                   arc.Arc[Native]  @[required]
	subscriptions           []arc.Arc[Native]
	entries                 []ListEntry
	entry_states            map[string]EntryState
	selected_stack_frame_id ?i64
	selection               []EntryPath
	edited_path             []EditedPath
	open_context_menu       []OpenMenu
	max_width_index         ?int
	is_disabled             bool
}

pub enum SessionEvent {
	historic_snapshot_selected
	stopped
	variables
	watchers
	other
}

pub enum FrameEvent {
	selected_changed
	built_entries
}
