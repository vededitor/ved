// SPDX-License-Identifier: GPL-3.0-or-later
// Explicit calls into sibling editor, project, buffer, workspace, and native APIs.
module editornavigation

import sync.arc

pub enum CallKind {
	snapshot
	settings
	text_layout
	take_rename
	inline_history
	menu_select_first
	menu_select_last
	propagate
	change_selections
	text_anchor_for_anchor
	text_anchor_for_offset
	point_for_anchor
	display_point_for_anchor
	offset_for_anchor
	anchor_at_offset
	anchor_in_excerpt
	anchor_in_buffer
	buffer_point_to_anchor
	point_range_for_location
	offset_range_for_anchors
	anchor_before_point
	anchor_after_point
	clip_point
	clip_utf16
	anchor_after_utf16
	anchor_before_utf16
	compare_anchors
	buffer_remote_id
	buffer_text
	range_fragments
	excerpt_info
	expand_excerpts
	emit_expand_excerpts
	set_scroll_position
	change_list_next
	unfold_buffer
	unfold_ranges
	highlight_rows
	request_autoscroll
	navigation_entry
	history_push
	history_push_tag
	emit_history_pushed
	definitions
	references
	find_url
	find_url_range
	parse_zed_link
	open_url
	dispatch_zed_url
	find_file
	open_resolved_path
	navigate_file_target
	buffer_outline_items
	open_local_buffer_via_lsp
	exclude_link
	workspace_project
	active_pane
	adjacent_pane
	pane_for_item
	active_pane_editors
	project_capability
	new_multibuffer
	buffer_range_anchors
	multibuffer_snapshot
	set_excerpts_for_path
	set_multibuffer_title
	new_editor_for_multibuffer
	highlight_background
	replace_preview_item
	refresh_preview
	unpreview_item
	add_item
	open_project_item
	pane_history
	disable_history
	enable_history
	window_available
	log_info
	log_error
}

pub enum MovementKind {
	left
	right
	up
	down
	up_by_rows
	down_by_rows
	previous_word_start
	previous_subword_start
	next_word_end
	next_subword_end
	indented_line_beginning
	line_end
	start_of_paragraph
	end_of_paragraph
	comment_paragraph
	start_of_excerpt
	end_of_excerpt
}

pub struct MovementRequest implements Owned, Drop {
pub mut:
	kind               MovementKind
	display            Native
	point              Point
	goal               SelectionGoal
	layout             []Native
	rows               u32
	count              u32 = 1
	direction          Direction
	stop_at_soft_wraps bool
	stop_at_indent     bool
	allow_block_rows   bool
	ignore_punctuation bool
}

pub struct MovementResult implements Copy {
pub:
	point Point
	goal  SelectionGoal
}

pub struct Call implements Owned, Drop {
pub mut:
	kind              CallKind
	objects           []Native
	window_id         u64
	editor_id         u64
	anchors           []Anchor
	anchor_ranges     []AnchorRange
	points            []Point
	point_ranges      []PointRange
	offsets           []u64
	selections        []Selection
	space             SelectionSpace
	effects           SelectionEffects
	direction         Direction
	expand_direction  ExpandDirection
	definition_kind   DefinitionKind
	rows              u32
	count             u64
	text              string
	type_key          string
	bias              Bias
	flag              bool
	secondary         bool
	activate          bool
	focus             bool
	split             bool
	keep_old_preview  bool
	allow_new_preview bool
	destination_index ?u64
	editors           []arc.Arc[Editor]
	navigation        []NavigationData
	links             []LocationLink
	origins           []Native
	targets           []Native
	color             []ColorCallback
	scroll            ScrollPosition
}

pub struct Reply implements Owned, Drop {
pub mut:
	present       bool
	flag          bool
	scalar        u64
	compare       int
	point         Point
	anchor        Anchor
	point_range   PointRange
	offset_range  OffsetRange
	points        []Point
	anchors       []Anchor
	anchor_ranges []AnchorRange
	fragments     []RangeFragment
	excerpt       ExcerptInfo
	native        []Native
	positions     []BufferPosition
	snapshots     []Snapshot
	editors       []arc.Arc[Editor]
	settings      Settings
	text          string
}

pub struct PollReply implements Owned, IClone, Drop {
pub mut:
	status        QueryStatus
	present       bool
	navigated     bool
	native        []Native
	links         []LocationLink
	locations     []Location
	outlines      []OutlineItem
	files         []FileTarget
	url           []string
	error_message string
}

pub struct Backend implements Owned, IClone, Drop {
pub mut:
	resource          Native = native(NativeResource{ kind: 'unavailable' })
	call              fn (&NativeResource, &Call) !Reply                     = missing_call
	movement          fn (&NativeResource, &MovementRequest) !MovementResult = missing_movement
	poll              fn (&NativeResource, &Native) !PollReply               = missing_poll
	schedule_deferred fn (&NativeResource, &DeferredNavigation) !            = missing_deferred
	detach            fn (&NativeResource, &NavigationTask) !                = missing_detach
}

fn missing_call(_ &NativeResource, request &Call) !Reply {
	return error('editor sibling adapter unavailable: ${request.kind}')
}

fn missing_movement(_ &NativeResource, request &MovementRequest) !MovementResult {
	return error('editor movement adapter unavailable: ${request.kind}')
}

fn missing_poll(_ &NativeResource, _ &Native) !PollReply {
	return error('native navigation task adapter unavailable')
}

fn missing_deferred(_ &NativeResource, _ &DeferredNavigation) ! {
	return error('native window defer adapter unavailable')
}

fn missing_detach(_ &NativeResource, _ &NavigationTask) ! {
	return error('native navigation scheduler unavailable')
}

pub fn backend(value Backend) arc.Arc[Backend] { return arc.new(value) }

pub fn (host &Backend) invoke(request Call) !Reply {
	mut owned := request
	defer { owned.drop() }
	return host.call(host.resource.resource(), &owned)!
}

pub fn (host &Backend) perform(request Call) ! {
	mut reply := host.invoke(request)!
	defer { reply.drop() }
}

pub fn (host &Backend) move_point(request MovementRequest) !MovementResult {
	mut owned := request
	defer { owned.drop() }
	return host.movement(host.resource.resource(), &owned)!
}

pub fn (host &Backend) get_settings() !Settings {
	mut reply := host.invoke(Call{ kind: .settings })!
	defer { reply.drop() }
	return reply.settings
}

pub fn (value &Editor) snapshot() !Snapshot {
	mut reply := value.host.get().invoke(Call{ kind: .snapshot, objects: [value.native.clone()], window_id: value.window_id })!
	defer { reply.drop() }
	if reply.snapshots.len != 1 { return error('snapshot adapter returned no editor snapshot') }
	return reply.snapshots[0].clone()
}

pub fn (host &Backend) one_native(request Call) !Native {
	mut reply := host.invoke(request)!
	defer { reply.drop() }
	if reply.native.len != 1 { return error('native adapter returned no unique resource') }
	return reply.native[0].clone()
}

pub fn (host &Backend) flag(request Call) !bool {
	mut reply := host.invoke(request)!
	defer { reply.drop() }
	return reply.flag
}

pub fn (host &Backend) point(request Call) !Point {
	mut reply := host.invoke(request)!
	defer { reply.drop() }
	return reply.point
}

pub fn (host &Backend) anchor(request Call) !Anchor {
	mut reply := host.invoke(request)!
	defer { reply.drop() }
	return reply.anchor
}

pub fn (host &Backend) compare(snapshot &Native, a Anchor, b Anchor) !int {
	mut reply := host.invoke(Call{
		kind:    .compare_anchors
		objects: [snapshot.clone()]
		anchors: [
			a,
			b,
		]
	})!
	defer { reply.drop() }
	return reply.compare
}

pub fn (host &Backend) scalar(request Call) !u64 {
	mut reply := host.invoke(request)!
	defer { reply.drop() }
	return reply.scalar
}

pub fn (host &Backend) text(request Call) !string {
	mut reply := host.invoke(request)!
	defer { reply.drop() }
	return reply.text.clone()
}

pub fn (task NavigationTask) detach() ! {
	mut owned := task
	defer { owned.drop() }
	owned.host.get().detach(owned.host.get().resource.resource(), &owned)!
}

pub fn (operation DeferredNavigation) schedule() ! {
	mut owned := operation
	defer { owned.drop() }
	owned.host.get().schedule_deferred(owned.host.get().resource.resource(), &owned)!
}
