// SPDX-License-Identifier: GPL-3.0-or-later
// FileDiffView provides a UI for displaying differences between two buffers.
module filediffview

import sync.arc

pub const recalculate_diff_debounce_ms = 250
pub const file_diff_type_id = u64(1)
pub const default_title = 'untitled'

// Native leaf owners keep V aggregate cleanup responsible for outer fields.
pub struct NativeLease implements Drop {
pub:
	id      u64
	release fn (u64) = missing_release
mut:
	active bool = true
}

fn missing_release(_ u64) {}

pub fn (mut lease NativeLease) drop() {
	if lease.active {
		lease.active = false
		lease.release(lease.id)
	}
}

pub struct Resource {
pub:
	native NativeLease
}

pub struct Handle implements Owned, IClone, Drop {
mut:
	owner arc.Arc[Resource]
}

pub struct WeakHandle {
	owner arc.Weak[Resource]
}

pub fn handle(id u64, release fn (u64)) Handle {
	return Handle{ owner: arc.new(Resource{ native: NativeLease{ id: id, release: release } }) }
}

pub fn (value &Handle) id() u64 { return value.owner.get().native.id }

pub fn (value &Handle) clone() Handle { return Handle{ owner: value.owner.clone() } }

pub fn (mut value Handle) drop() { value.owner.drop() }

pub fn (value &Handle) downgrade() WeakHandle {
	return WeakHandle{ owner: value.owner.downgrade() }
}

pub fn (value &WeakHandle) upgrade() ?Handle {
	return Handle{ owner: value.owner.upgrade() or { return none } }
}

pub fn (value &Handle) strong_count() u64 { return value.owner.strong_count() }

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub enum BufferEvent {
	edited
	language_changed
	reparsed
	other
}

pub enum DebounceEvent {
	timer
	change
}

pub enum ToolbarItemLocation {
	primary_left
	hidden
}

pub enum IconName {
	diff
}

pub enum Color {
	muted
}

pub struct Icon implements Copy {
pub:
	name  IconName
	color Color
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct HighlightRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct HighlightSpan implements IClone {
pub:
	range HighlightRange
	style Handle
}

pub struct HighlightedText implements IClone {
pub:
	text       string
	highlights []HighlightSpan
}

// The native font retains family, features, fallbacks, weight, and style.
pub struct Font implements IClone {
pub:
	native Handle
}

pub struct Breadcrumbs {
pub:
	items []HighlightedText
	font  ?Font
}

pub struct EditorEvent implements Copy {
pub:
	kind u64
}

pub struct ItemEvent implements Copy {
pub:
	kind u64
}

pub struct SaveOptions implements Copy {
pub:
	format       bool = true
	force_format bool
	autosave     bool
}

pub struct DiffViewStyle implements Copy {
pub:
	native_value u64
}

pub struct Snapshot {
pub:
	native    NativeLease
	text      arc.Arc[string]
	languages []Handle
}

pub struct WatchChannel {
pub:
	sender   Handle
	receiver Handle
}

pub struct ViewData {
pub:
	editor            Handle
	old_buffer        Handle
	new_buffer        Handle
	buffer_changes_tx Handle
}

pub struct FileDiffView {
pub:
	data                  arc.Arc[ViewData]
	recalculate_diff_task NativeLease
}

pub struct FileDiffEntity {
pub:
	view arc.Arc[FileDiffView]
}

pub struct OtherEntity {
pub:
	handle Handle
}

pub type AnyEntity = FileDiffEntity | OtherEntity

pub struct EditorElement {
pub:
	editor Handle
}

pub struct ToolbarElement {
pub:
	empty            bool
	horizontal       bool
	padding_left_rem f32
	gap_rem          f32
	controls         []Handle
}

pub interface ItemEventSink {
mut:
	emit(event ItemEvent)
}

pub interface ProjectItemVisitor {
mut:
	visit(id u64, item &Handle)
}

// Missing GPUI/editor/project/watch services are explicit integration contracts.
// Await methods settle the native asynchronous operation before returning;
// spawn_recalculate and subscribe_* retain their owned jobs/callbacks.
pub interface Host {
mut:
	start_span(name &string) NativeLease
	workspace_project(workspace &Handle) !Handle
	open_local_buffer(project &Handle, path &string) !Handle
	snapshot(buffer &Handle) !Snapshot
	language_registry(buffer &Handle) Handle
	new_buffer_diff(text &arc.Arc[string], language ?Handle, registry Handle) Handle
	set_restore_operations(diff &Handle)
	set_base_text(diff &Handle, old_text ?string, new_text arc.Arc[string])
	new_singleton_multibuffer(buffer Handle) Handle
	add_diff(multibuffer &Handle, diff Handle)
	global_diff_view_style() DiffViewStyle
	new_splittable_editor(style DiffViewStyle, multibuffer Handle, project Handle, workspace Handle) Handle
	set_hidden_unstaged_hunk_renderer(editor &Handle)
	visible_worktree_count(project &Handle) int
	resolve_file_path(buffer &Handle, include_root bool) ?string
	rhs_editor(editor &Handle) Handle
	set_breadcrumb_header(editor &Handle, text string)
	watch_channel() WatchChannel
	base_text_buffer(diff &Handle) Handle
	subscribe_language(buffer &Handle, callback LanguageCallback) NativeLease
	subscribe_changes(buffer &Handle, callback ChangeCallback) NativeLease
	detach_subscription(subscription &NativeLease)
	buffer_language(buffer &Handle) ?Handle
	set_language_async(buffer &Handle, language ?Handle)
	send_change(sender &Handle) bool
	spawn_recalculate(job RecalculateJob) NativeLease
	receive_change(receiver &Handle) bool
	new_timer(milliseconds int) NativeLease
	select_timer_or_change(timer &NativeLease, receiver &Handle, timer_first bool) DebounceEvent
	trace(message &string)
	add_to_active_pane(workspace &Handle, view arc.Arc[FileDiffView], activate bool, focus bool) !
	point_from_external_input(buffer &Handle, point Point) Point
	go_to_singleton_buffer_point(editor &Handle, point Point)
	focus_handle(editor &Handle) Handle
	full_path(buffer &Handle) ?string
	file_name(path &string) ?string
	compact_path(path &string) string
	to_item_events(event &EditorEvent, mut sink ItemEventSink)
	deactivated(editor &Handle)
	act_as_type(editor &Handle, type_id u64) ?AnyEntity
	for_each_project_item(editor &Handle, mut visitor ProjectItemVisitor)
	active_project_path(editor &Handle) ?ProjectPath
	set_nav_history(editor &Handle, history Handle)
	navigate(editor &Handle, data Handle) bool
	breadcrumbs(editor &Handle) ?Breadcrumbs
	added_to_workspace(editor &Handle, workspace &Handle)
	can_save(editor &Handle) bool
	save(editor &Handle, options SaveOptions, project Handle) Handle
	act_as_file_diff(item &Handle) ?arc.Arc[FileDiffView]
}
