// SPDX-License-Identifier: GPL-3.0-or-later
module editoritems

import sync.arc

pub enum EntityKind {
	editor
	project
	multibuffer
	buffer
	workspace
	navigation_history
	breakpoint_store
	responder
}

pub enum CommandKind {
	notify
	remove_active_selections
	set_active_selections
	set_remote_selections
	autoscroll_newest
	autoscroll_focused
	autoscroll_fit
	autoscroll_center
	scroll_remote
	scroll_local
	select_ranges
	select_search_ranges
	unfold_ranges
	update_path_excerpts
	remove_buffer_excerpts
	materialize_editor_text
	report_closed
	report_saved
	push_navigation
	hide_hovered_link
	push_transaction
	set_text
	forget_last_transaction
	did_reload
	enable_language_detection
	set_language_registry
	read_metadata
	load_folds
	subscribe_workspace_modal
	close_mouse_menu
	hide_blame_popover
	set_active_debug_pane
	emit_search_matches_invalidated
	set_search_highlights
	clear_search_highlights
	set_search_ranges
	clear_search_ranges
	transact_edits
	fold_ranges
	set_restoration_data
	activate_project_panel
	go_to_point
	open_url
	respond_show_document
	log_error
}

pub struct Command implements IClone, Drop {
pub mut:
	kind          CommandKind
	target        u64
	secondary     u64
	flag          bool
	other_flag    bool
	number        u64
	text          string
	strings       []string
	ids           []u64
	selections    []Selection
	pending       []Selection
	anchors       []Anchor
	anchor_ranges []AnchorRange
	point_ranges  []PointRange
	scroll        ScrollAnchor
	path          PathExcerpts
	edits         []TextEdit
	restoration   RestorationData
}

pub enum OperationKind {
	open_buffer_ids
	wait_text_anchors
	wait_editor_anchors
	create_multibuffer
	create_editor
	format
	save_buffers
	save_as
	reload
	cleanup
	query_serialized
	lookup_language
	create_buffer
	find_worktree
	open_path
	open_local_buffer
	save_serialized
	open_paths
	open_abs_path
	search
}

pub struct Request implements IClone {
pub:
	kind           OperationKind
	target         u64
	secondary      u64
	ids            []u64
	text           string
	other_text     Text
	flag           bool
	other_flag     bool
	anchors        []TextAnchor
	editor_anchors []Anchor
	paths          []PathExcerpts
	format         FormatTarget
	trigger        FormatTrigger
	serialized     SerializedEditor
	item_id        u64
	workspace_id   u64
	search_buffer  BufferSnapshot
	search_query   []SharedQuery
	search_range   OffsetRange
}

pub struct OpenedItem implements IClone {
pub:
	present     bool
	id          u64
	entity_kind EntityKind = .editor
	is_editor   bool
	error_text  Text
}

pub struct Reply implements IClone {
pub:
	// Returned entity IDs transfer already-retained native references to V.
	ids         []u64
	items       []OpenedItem
	text        Text
	serialized  []SerializedEditor
	flag        bool
	transaction []u64
	ranges      []OffsetRange
}

// All callbacks are capture-free sibling/native functions. Host context owns
// their state. They must not retain borrowed arguments. Suspended native work
// retains its own request data; V Task also owns the source closure captures.
pub struct NativeApi {
pub:
	release_host              fn (u64)                                                = missing_release_host
	retain_entity             fn (u64, EntityKind, u64) !                             = missing_retain
	release_entity            fn (u64, EntityKind, u64)                               = missing_release_entity
	downgrade_entity          fn (u64, EntityKind, u64) !u64                          = missing_downgrade
	upgrade_entity            fn (u64, EntityKind, u64) ?u64                          = missing_upgrade
	release_weak              fn (u64, u64)                                           = missing_release
	snapshot                  fn (u64, u64) !Snapshot                                 = missing_snapshot
	settings                  fn (u64) !Settings                                      = missing_settings
	command                   fn (u64, &Command) !                                    = missing_command
	start_task                fn (u64, &Request) !u64                                 = missing_start
	wait_task                 fn (u64, u64) !Reply                                    = missing_wait
	cancel_task               fn (u64, u64)                                           = missing_release
	release_task              fn (u64, u64)                                           = missing_release
	resolve_anchor            fn (u64, &Snapshot, TextAnchor) ?Anchor                 = missing_resolve
	anchor_at                 fn (u64, &Snapshot, int, Bias) !Anchor                  = missing_anchor_at
	anchor_offset             fn (u64, &Snapshot, Anchor) ?int                        = missing_anchor_offset
	text_anchor_at            fn (u64, &BufferSnapshot, int, Bias) !TextAnchor        = missing_text_anchor
	visible_text_anchors      fn (u64, &Snapshot, &[]TextAnchor) ![]ProtoEditorAnchor = missing_visible
	search_segments           fn (u64, &Snapshot, AnchorRange) ![]SearchSegment       = missing_segments
	map_buffer_range          fn (u64, &Snapshot, TextAnchorRange) ?AnchorRange       = missing_map_range
	replacement_for           fn (u64, &SearchQuery, &string, OffsetRange) !Text      = missing_replacement
	surrounding_word          fn (u64, &Snapshot, int, CharScopeContext) !WordRange   = missing_word
	icon_path                 fn (u64, &string) !Text               = missing_icon
	compact_path              fn (u64, &string) !string             = missing_string
	truncate                  fn (u64, &string, int) !string        = missing_truncate
	breadcrumbs               fn (u64, u64) ![]string               = missing_breadcrumbs
	uri_to_file_path          fn (u64, &string) !string             = missing_string
	external_point            fn (u64, u64, Point) !Point           = missing_point
	utf16_point               fn (u64, &Snapshot, Point, Bias) !int = missing_utf16
	num_cpus                  fn (u64) int                            = missing_cpus
	clone_editor              fn (u64, u64) ![]u64                    = missing_clone_editor
	relative_path             fn (u64, &string) ?string               = missing_relative_path
	adjusted_selections       fn (u64, u64) ![]OffsetRange            = missing_adjusted
	newest_adjusted_selection fn (u64, u64) !OffsetRange              = missing_newest_adjusted
	range_for_match           fn (u64, u64, AnchorRange) !AnchorRange = missing_match_range
	restoration_context       fn (u64, u64) !RestorationContext       = missing_restoration_context
	buffer_for_id             fn (u64, u64, u64) ?u64                 = missing_buffer_for_id
}

struct HostCore implements Drop {
	id u64
mut:
	api NativeApi
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore]
}

pub fn new_host(id u64, api NativeApi) Host {
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() {
	core.api.release_host(core.id)
	core.api = NativeApi{}
}

struct EntityCore implements Drop {
	host Host
	kind EntityKind
	id   u64
}

pub struct Entity implements Owned, IClone, Drop {
	core arc.Arc[EntityCore]
}

pub fn retain_entity(host &Host, kind EntityKind, id u64) !Entity {
	core := host.core.get()
	core.api.retain_entity(core.id, kind, id)!
	return adopt_entity(host, kind, id)
}

pub fn adopt_entity(host &Host, kind EntityKind, id u64) Entity {
	return Entity{ core: arc.new(EntityCore{ host: host.clone(), kind: kind, id: id }) }
}

pub fn (entity &Entity) clone() Entity { return Entity{ core: entity.core.clone() } }

pub fn (entity &Entity) id() u64 { return entity.core.get().id }

pub fn (entity &Entity) strong_count() u64 { return entity.core.strong_count() }

@[markused]
pub fn (mut entity Entity) drop() { entity.core.drop() }

@[markused]
fn (mut core EntityCore) drop() {
	host := core.host.core.get()
	host.api.release_entity(host.id, core.kind, core.id)
	core.host.drop()
}

struct WeakCore implements Drop {
	host  Host
	kind  EntityKind
	token u64
}

pub struct WeakEntity implements Owned, IClone, Drop {
	core arc.Arc[WeakCore]
}

pub fn (entity &Entity) downgrade() !WeakEntity {
	lease := entity.core.get()
	host := lease.host.core.get()
	token := host.api.downgrade_entity(host.id, lease.kind, lease.id)!
	return WeakEntity{ core: arc.new(WeakCore{ host: lease.host.clone(), kind: lease.kind, token: token }) }
}

pub fn (weak &WeakEntity) clone() WeakEntity { return WeakEntity{ core: weak.core.clone() } }

pub fn (weak &WeakEntity) upgrade() ?Entity {
	lease := weak.core.get()
	host := lease.host.core.get()
	id := host.api.upgrade_entity(host.id, lease.kind, lease.token) or { return none }
	return adopt_entity(&lease.host, lease.kind, id)
}

@[markused]
pub fn (mut weak WeakEntity) drop() { weak.core.drop() }

@[markused]
fn (mut core WeakCore) drop() {
	host := core.host.core.get()
	host.api.release_weak(host.id, core.token)
	core.host.drop()
}

// Native futures are unique, cancellable owners. Request data and all source
// captures remain alive until completion or cancellation, including on errors.
pub struct Task implements Owned, Drop {
	host   Host
	ticket u64
mut:
	request  Request
	captures []Entity
	complete bool
	released bool
}

pub fn start_task(host &Host, request Request, captures []Entity) !Task {
	core := host.core.get()
	ticket := core.api.start_task(core.id, &request)!
	return Task{ host: host.clone(), ticket: ticket, request: request, captures: captures }
}

pub fn (mut task Task) wait() !Reply {
	if task.complete || task.released { return error('editor item task already consumed') }
	core := task.host.core.get()
	reply := core.api.wait_task(core.id, task.ticket) or {
		task.complete = true
		task.captures = []Entity{}
		return err
	}
	task.complete = true
	task.captures = []Entity{}
	return reply
}

@[markused]
pub fn (mut task Task) drop() {
	if task.released { return }
	core := task.host.core.get()
	if !task.complete { core.api.cancel_task(core.id, task.ticket) }
	core.api.release_task(core.id, task.ticket)
	task.released = true
	task.request = Request{}
	task.captures = []Entity{}
	task.host.drop()
}

fn (host &Host) command(command Command) ! {
	mut payload := command
	defer { payload.drop() }
	core := host.core.get()
	core.api.command(core.id, &payload)!
}

fn (host &Host) snapshot(id u64) !Snapshot {
	core := host.core.get()
	return core.api.snapshot(core.id, id)
}

fn (host &Host) settings() !Settings {
	core := host.core.get()
	return core.api.settings(core.id)
}

fn await_request(host &Host, request Request, captures []Entity) !Reply {
	mut task := start_task(host, request, captures)!
	defer { task.drop() }
	return task.wait()
}

fn missing_release_host(id u64) { if id != 0 { panic('editoritems: release_host not installed') } }

fn missing_retain(_ u64, _ EntityKind, _ u64) ! {
	return error('editoritems: retain_entity not installed')
}

fn missing_release_entity(_ u64, _ EntityKind, _ u64) {
	panic('editoritems: release_entity not installed')
}

fn missing_downgrade(_ u64, _ EntityKind, _ u64) !u64 {
	return error('editoritems: downgrade_entity not installed')
}

fn missing_upgrade(_ u64, _ EntityKind, _ u64) ?u64 { return none }

fn missing_release(_ u64, _ u64) { panic('editoritems: native release not installed') }

fn missing_snapshot(_ u64, _ u64) !Snapshot { return error('editoritems: snapshot not installed') }

fn missing_settings(_ u64) !Settings { return error('editoritems: settings not installed') }

fn missing_command(_ u64, _ &Command) ! { return error('editoritems: command not installed') }

fn missing_start(_ u64, _ &Request) !u64 { return error('editoritems: start_task not installed') }

fn missing_wait(_ u64, _ u64) !Reply { return error('editoritems: wait_task not installed') }

fn missing_resolve(_ u64, _ &Snapshot, _ TextAnchor) ?Anchor { return none }

fn missing_anchor_at(_ u64, _ &Snapshot, _ int, _ Bias) !Anchor {
	return error('editoritems: anchor_at not installed')
}

fn missing_anchor_offset(_ u64, _ &Snapshot, _ Anchor) ?int { return none }

fn missing_text_anchor(_ u64, _ &BufferSnapshot, _ int, _ Bias) !TextAnchor {
	return error('editoritems: text_anchor_at not installed')
}

fn missing_visible(_ u64, _ &Snapshot, _ &[]TextAnchor) ![]ProtoEditorAnchor {
	return error('editoritems: visible_text_anchors not installed')
}

fn missing_segments(_ u64, _ &Snapshot, _ AnchorRange) ![]SearchSegment {
	return error('editoritems: search_segments not installed')
}

fn missing_map_range(_ u64, _ &Snapshot, _ TextAnchorRange) ?AnchorRange { return none }

fn missing_replacement(_ u64, _ &SearchQuery, _ &string, _ OffsetRange) !Text {
	return error('editoritems: replacement_for not installed')
}

fn missing_word(_ u64, _ &Snapshot, _ int, _ CharScopeContext) !WordRange {
	return error('editoritems: surrounding_word not installed')
}

fn missing_icon(_ u64, _ &string) !Text { return error('editoritems: icon_path not installed') }

fn missing_string(_ u64, _ &string) !string {
	return error('editoritems: path primitive not installed')
}

fn missing_truncate(_ u64, _ &string, _ int) !string {
	return error('editoritems: truncate not installed')
}

fn missing_breadcrumbs(_ u64, _ u64) ![]string {
	return error('editoritems: breadcrumbs not installed')
}

fn missing_point(_ u64, _ u64, _ Point) !Point {
	return error('editoritems: external_point not installed')
}

fn missing_utf16(_ u64, _ &Snapshot, _ Point, _ Bias) !int {
	return error('editoritems: utf16_point not installed')
}

fn missing_cpus(_ u64) int { panic('editoritems: num_cpus not installed') }

fn missing_clone_editor(_ u64, _ u64) ![]u64 {
	return error('editoritems: clone_editor not installed')
}

fn missing_relative_path(_ u64, _ &string) ?string {
	panic('editoritems: relative_path not installed')
}

fn missing_adjusted(_ u64, _ u64) ![]OffsetRange {
	return error('editoritems: adjusted_selections not installed')
}

fn missing_newest_adjusted(_ u64, _ u64) !OffsetRange {
	return error('editoritems: newest_adjusted_selection not installed')
}

fn missing_match_range(_ u64, _ u64, _ AnchorRange) !AnchorRange {
	return error('editoritems: range_for_match not installed')
}

fn missing_restoration_context(_ u64, _ u64) !RestorationContext {
	return error('editoritems: restoration_context not installed')
}

fn missing_buffer_for_id(_ u64, _ u64, _ u64) ?u64 {
	panic('editoritems: buffer_for_id not installed')
}

@[markused]
pub fn (mut command Command) drop() {
	command.text = ''
	command.strings = []string{}
	command.ids = []u64{}
	command.selections = []Selection{}
	command.pending = []Selection{}
	command.anchors = []Anchor{}
	command.anchor_ranges = []AnchorRange{}
	command.point_ranges = []PointRange{}
	command.path = PathExcerpts{}
	command.edits = []TextEdit{}
	command.restoration = RestorationData{}
}
