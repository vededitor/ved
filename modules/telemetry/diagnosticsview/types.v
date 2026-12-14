// SPDX-License-Identifier: GPL-3.0-or-later
// crates/diagnostics/src/diagnostics.rs, 1ee5d079e0c70319134f3579db345be210b808bb.
module diagnosticsview

import modules.project.lsplogstore as native

pub const diagnostics_update_debounce = u64(50)
pub const diagnostics_summary_update_debounce = u64(30)
pub const diagnostic_expansion_row_limit = u32(32)

pub enum Action {
	/// Opens the project diagnostics view.
	deploy
	/// Toggles the display of warning-level diagnostics.
	toggle_warnings
	/// Toggles automatic refresh of diagnostics.
	toggle_diagnostics_refresh
}

pub enum Bias {
	left
	right
}

pub enum Severity {
	error
	warning
	information
	hint
}

pub enum RetainExcerpts {
	all
	dirty
}

pub enum PollState {
	pending
	ready
	ended
}

pub struct Point {
pub:
	row    u32
	column u32
}

pub fn (a Point) cmp(b Point) int {
	if a.row < b.row { return -1 }
	if a.row > b.row { return 1 }
	if a.column < b.column { return -1 }
	if a.column > b.column { return 1 }
	return 0
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct RowRange {
pub:
	start u32
	end   u32
}

pub struct Anchor {
pub:
	buffer_id u64
	token     u64
	bias      Bias
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct ExcerptRange {
pub:
	context AnchorRange
	primary AnchorRange
}

pub struct PointExcerptRange {
pub:
	context PointRange
	primary PointRange
}

pub struct MultiAnchor {
pub:
	excerpt_id u64
	anchor     Anchor
}

pub struct MultiRange {
pub:
	start MultiAnchor
	end   MultiAnchor
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub fn (path &ProjectPath) key() string { return '${path.worktree_id}:${path.path}' }

pub struct Summary {
pub:
	error_count   u64
	warning_count u64
}

pub struct Diagnostic implements IClone {
pub:
	severity   Severity
	is_primary bool
	group_id   u64
	message    string
}

pub struct DiagnosticEntry implements IClone {
pub:
	range      AnchorRange
	diagnostic Diagnostic
}

pub struct PointDiagnosticEntry implements IClone {
pub:
	range      PointRange
	diagnostic Diagnostic
}

pub struct BufferSnapshot implements IClone {
pub:
	owner       native.Entity @[required]
	buffer_id   u64
	max_point   Point
	diagnostics []DiagnosticEntry
}

pub struct SyntaxNode implements IClone {
pub:
	id           u64
	start        Point
	end          Point
	grammar_name string
	parent       ?u64
	children     []u64
}

pub struct LineIndent {
pub:
	blank  bool
	spaces u32
	tabs   u32
}

pub fn (indent LineIndent) len(tab_size u32) u32 { return indent.spaces + indent.tabs * tab_size }

pub struct DiagnosticBlock implements IClone {
pub:
	initial_range PointRange
	markdown      native.Entity @[required]
}

pub struct EditorBlock {
pub:
	placement MultiAnchor
	height    u32    = 1
	style     string = 'flex'
	priority  u32    = 1
	block     DiagnosticBlock
	editor    native.WeakEntity @[required]
}

pub struct Excerpt {
pub:
	buffer_id u64
	range     ExcerptRange
}

pub struct EditorState implements IClone {
pub:
	empty                   bool
	multibuffer_empty       bool
	focus_is_focused        bool
	editor_is_focused       bool
	focus_contains_focused  bool
	editor_contains_focused bool
	dirty                   bool
	deleted_file            bool
	conflict                bool
	selected_buffer_ids     []u64
	excerpts                []Excerpt
}

pub struct ProjectState implements IClone {
pub:
	summary                  Summary
	paths                    []ProjectPath
	disk_diagnostics_running bool
	capability               string
}

pub enum ProjectEventKind {
	disk_started
	disk_finished
	diagnostics_updated
	other
}

pub struct ProjectEvent implements IClone {
pub:
	kind               ProjectEventKind
	language_server_id u64
	paths              []ProjectPath
}

pub enum EditorEventKind {
	focused
	blurred
	saved
	selections_changed
	title_changed
	other
}

pub struct EditorEvent implements IClone {
pub:
	kind    EditorEventKind
	payload string
}

pub struct ItemEvent implements IClone {
pub:
	kind    string
	payload string
}

pub enum CreateKind {
	multibuffer
	editor
	focus
	view
}

pub struct CreateOptions implements IClone {
pub:
	capability             string
	vertical_scroll_margin int = 5
	inline_diagnostics     bool
	max_severity           Severity
	all_diagnostics_active bool = true
}

pub enum BindKind {
	project
	editor
	focus_in
	focus_out
	global_warnings
}

pub struct Binding {
pub:
	kind   BindKind
	target native.Entity     @[required]
	view   native.WeakEntity @[required]
}

pub enum CommandKind {
	focus
	set_max_severity
	remove_excerpts
	select_anchor_range
	deactivated
	navigate
	set_nav_history
	save
	reload
	added_to_workspace
}

pub struct EditorCommand {
pub:
	kind      CommandKind
	severity  Severity
	path      ProjectPath
	selection MultiRange
	options   string
	owners    []native.Entity
}

pub struct CommandResult {
pub:
	success bool
pub mut:
	owners []native.Entity
}

pub struct WorkspaceState {
pub:
	existing            []native.Entity
	active_id           ?u64
	project             native.Entity @[required]
	configured_warnings bool
}

pub struct RenderNode implements IClone {
pub:
	kind        string
	id          string
	text        string
	color       string
	icon        string
	key_context string
	size_full   bool
	gap         int
	center      bool
	background  string
	actions     []Action
	children    []RenderNode
	owners      []native.Entity
}

pub enum WorkKind {
	summary
	stale
	excerpts
}

pub enum WorkPhase {
	start
	debounce
	open_buffer
	update
	context
	apply
	done
}

pub struct Work {
pub:
	kind    WorkKind
	view    native.WeakEntity @[required]
	project native.Entity     @[required]
	retain  RetainExcerpts
pub mut:
	phase         WorkPhase
	requests      []native.Entity
	buffer        []native.Entity
	snapshot      []BufferSnapshot
	was_empty     bool
	max_severity  Severity
	blocks        []DiagnosticBlock
	ranges        []ExcerptRange
	result_blocks []BlockSlot
	context_tasks []ContextTask
	nested        []Work
	block_index   int
	context_lines u32
	done          bool
	error_message string
}

pub struct BlockSlot {
pub:
	blocks []DiagnosticBlock
}

pub struct NativePoll {
pub:
	state         PollState
	error_message string
pub mut:
	owners []native.Entity
}

pub struct DiagnosticsView {
pub:
	identity     native.WeakEntity @[required]
	project      native.Entity     @[required]
	workspace    native.WeakEntity @[required]
	focus        native.Entity     @[required]
	editor       native.Entity     @[required]
	multibuffer  native.Entity     @[required]
	subscription native.Entity     @[required]
pub mut:
	diagnostics               map[u64][]DiagnosticEntry
	blocks                    map[u64][]u64
	summary                   Summary
	paths_to_update           []ProjectPath
	include_warnings          bool
	update_excerpts_task      []native.Entity
	diagnostic_summary_update []native.Entity
}

pub struct Toolbar {
pub:
	view native.WeakEntity @[required]
}

pub enum EntityType {
	diagnostics
	editor
	other
}

// These are missing GPUI/editor/project/language/workspace primitives. The host
// executes and retains owned Work values; native task handles cancel on release.
// Anchor conversion is delegated because text::Anchor is stable across edits.
pub interface Host {
mut:
	install_renderer()
	observe_new(kind string)
	register_action(action Action)
	create(kind CreateKind, owners []native.Entity, options CreateOptions) native.Entity
	bind(binding Binding) native.Entity
	detach(token native.Entity)
	project_state(project &native.Entity) ProjectState
	editor_state(editor &native.Entity, multibuffer &native.Entity, focus &native.Entity) EditorState
	buffer_for_id(multibuffer &native.Entity, id u64) ?native.Entity
	buffer_dirty(buffer &native.Entity) bool
	buffer_snapshot(buffer &native.Entity) BufferSnapshot
	path_key(buffer &native.Entity) ProjectPath
	clip_point(snapshot &BufferSnapshot, point Point, bias Bias) Point
	outline_range(snapshot &BufferSnapshot, range PointRange) ?PointRange
	syntax_ancestor(snapshot &BufferSnapshot, range PointRange) ?u64
	syntax_node(snapshot &BufferSnapshot, id u64) SyntaxNode
	line_indent(snapshot &BufferSnapshot, row u32) LineIndent
	tab_size(snapshot &BufferSnapshot, point Point) u32
	row_count(snapshot &BufferSnapshot) u32
	anchor(snapshot &BufferSnapshot, point Point, bias Bias) Anchor
	point(snapshot &BufferSnapshot, anchor Anchor) Point
	offset(snapshot &BufferSnapshot, anchor Anchor) u64
	diagnostic_blocks(entries []PointDiagnosticEntry, snapshot &BufferSnapshot, toolbar Toolbar, project &native.Entity) []DiagnosticBlock
	context_lines() u32
	remove_blocks(editor &native.Entity, ids []u64)
	set_excerpt_ranges(multibuffer &native.Entity, path ProjectPath, buffer native.Entity, snapshot &BufferSnapshot, ranges []PointExcerptRange)
	anchor_in_multibuffer(multibuffer &native.Entity, anchor Anchor) ?MultiAnchor
	insert_blocks(editor &native.Entity, blocks []EditorBlock) []u64
	command(editor &native.Entity, command EditorCommand) CommandResult
	spawn(work Work) native.Entity
	timer(milliseconds u64) native.Entity
	open_buffer(project &native.Entity, path ProjectPath) native.Entity
	poll_native(request &native.Entity) NativePoll
	global_warnings() ?bool
	set_global_warnings(value bool)
	workspace_state(workspace &native.Entity) WorkspaceState
	activate_item(workspace &native.Entity, item native.Entity, focus bool, activate bool)
	add_view(workspace &native.Entity, identity native.Entity, view DiagnosticsView)
	item_events(event &EditorEvent) []ItemEvent
	project_items(editor &native.Entity) []native.Entity
	active_project_path(editor &native.Entity) ?ProjectPath
	emit(event EditorEvent)
	notify()
	log_error(message string)
	log_info(message string)
	log_debug(message string)
}
