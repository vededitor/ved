// SPDX-License-Identifier: GPL-3.0-or-later
module editorsplit

import modules.text.multibuffer
import sync.arc

// Every kind denotes an external Editor, MultiBuffer, GPUI, Workspace or
// settings operation. Source-local routing, merging and lifecycle decisions
// are implemented in this module before a typed request reaches this boundary.
pub enum HostCallKind {
	create_editor create_multibuffer create_split_state
	subscribe defer_init defer_cursor defer_width
	editor_info snapshot buffer_snapshot diff_snapshot buffer_for_id diff_for workspace_project base_text_buffer
	set_renderer set_delegate_expand set_show_deleted_hunks set_extended_diff_range
	set_companion clear_companion inlay_hint_visibility_changed
	share_scroll_anchor unshare_scroll_anchor normalize_scroll_anchor
	install_selection_callback remove_selection_callback
	set_soft_wrap toggle_soft_wrap focus request_autoscroll
	point_to_display clip_display_point display_to_point set_suppress_selection select_ranges
	update_excerpts update_path_excerpts expand_excerpts remove_excerpts add_diff add_inverted_diff
	added_to_workspace persist_diff_style open_minimum_split_width notify
	emit_editor_event emit_search_event open_buffers
	tab_content_text tab_tooltip_text tab_icon tab_content to_item_events project_items
	buffer_kind active_project_path is_dirty has_conflict has_deleted_file capability can_save can_save_as
	save save_as reload navigate deactivated breadcrumb_location breadcrumbs pixel_position focus_handle
	clear_matches update_matches query_suggestion activate_match select_matches replace find_matches active_match_index
	render_hunk_controls render_hunk_as_staged finish_task
}

pub enum ReplyKind {
	ack boolean text optional_text element resource optional_resource editor_info snapshot buffer_snapshot diff_snapshot
	point optional_point optional_index optional_icon path buffer_kind capability toolbar breadcrumbs item_events project_items
}

pub struct HostCall {
pub:
	kind HostCallKind
	boolean bool
	integer int
	point multibuffer.Point
	style DiffViewStyle
	soft_wrap ?SoftWrap
	rhs bool
	buffer_id u64
	path multibuffer.PathKey
	project_path ProjectPath
	ranges []multibuffer.PointRange
	excerpt_ranges []multibuffer.ExcerptRange
	anchors []multibuffer.Anchor
	matches []multibuffer.AnchorRange
	active_index ?int
	context_lines u32
	direction multibuffer.ExpandExcerptDirection
	search_direction SearchDirection
	seed_query ?SeedQuery
	search_token SearchToken
	query SearchQuery
	shared_query ?arc.Arc[SearchQuery]
	settings_path string
	save_options SaveOptions
	tab_params TabContentParams
	editor_configuration EditorConfiguration
	multibuffer_configuration MultiBufferConfiguration
	subscription SubscriptionKind
	owner ?WeakHandle
	related []NativeHandle
	init ?DeferredInit
	cursor ?DeferredCursor
	width ?DeferredWidth
	editor_event ?EditorEvent
	search_event ?SearchEvent
	selections []TranslatedSelections
	open_split ?SplitSide
	snapshot ?multibuffer.BufferSnapshot
	hunk_status multibuffer.DiffHunkStatus
	hunk_range multibuffer.AnchorRange
	is_created_file bool
	line_height f32
}

pub struct HostReply {
pub:
	kind ReplyKind
	boolean bool
	text string
	optional_text ?string
	icon ?Icon
	element UiElement
	// Resource replies contain exactly one owner; optional-resource replies
	// contain zero or one. Extraction uses an explicit pop from owned storage.
	resources []NativeHandle
	editor_info EditorInfo
	snapshot multibuffer.MultiBufferSnapshot
	buffer_snapshot multibuffer.BufferSnapshot
	diff_snapshot multibuffer.BufferDiffSnapshot
	point multibuffer.Point
	pixel_point ?PixelPoint
	index ?int
	path ?ProjectPath
	buffer_kind ItemBufferKind
	capability multibuffer.Capability
	toolbar ToolbarLocation
	breadcrumbs ?Breadcrumbs
	item_events []ItemEvent
	project_items []ProjectItem
}

pub struct Host {
pub:
	context_id u64
	call fn (u64, &NativeHandle, HostCall) !HostReply = missing_host
	report_error fn (u64, string) = report_host_error
	diff DiffAdapters
}

fn missing_host(_ u64, _ &NativeHandle, request HostCall) !HostReply {
	return error('editorsplit: missing native adapter for ${request.kind}')
}

fn report_host_error(_ u64, message string) { eprintln(message) }

fn (host &Host) request(target &NativeHandle, request HostCall, expected ReplyKind) !HostReply {
	reply := host.call(host.context_id, target, request)!
	if reply.kind != expected { return error('editorsplit: native reply ${reply.kind}, expected ${expected}') }
	return reply
}

fn (host &Host) command(target &NativeHandle, request HostCall) ! {
	host.request(target, request, .ack)!
}

fn (host &Host) command_weak(target &WeakHandle, request HostCall) ! {
	mut owner := target.upgrade() or { return error('split entity has been released') }
	defer { owner.drop() }
	host.command(&owner, request)!
}

fn (host &Host) handle_weak(target &WeakHandle, request HostCall) !NativeHandle {
	mut owner := target.upgrade() or { return error('split entity has been released') }
	defer { owner.drop() }
	return host.handle(&owner, request)
}

fn (host &Host) handle(target &NativeHandle, request HostCall) !NativeHandle {
	mut reply := host.request(target, request, .resource)!
	if reply.resources.len != 1 { return error('editorsplit: expected exactly one native resource') }
	return reply.resources.pop()
}

fn (host &Host) lookup(target &NativeHandle, request HostCall) !Lookup {
	mut reply := host.request(target, request, .optional_resource)!
	if reply.resources.len > 1 { return error('editorsplit: optional native resource has multiple owners') }
	if reply.resources.len == 1 { return Lookup{resources: [reply.resources.pop()]} }
	return Lookup{}
}

// A lookup's owner is transferred by pop, never by copying an optional field.
struct Lookup { mut: resources []NativeHandle }

fn (mut lookup Lookup) take() ?NativeHandle {
	if lookup.resources.len == 0 { return none }
	return lookup.resources.pop()
}

fn (lookup &Lookup) contains_id(id u64) bool {
	return lookup.resources.len > 0 && lookup.resources[0].id == id
}

fn (host &Host) snapshot(target &NativeHandle) !multibuffer.MultiBufferSnapshot {
	return host.request(target, HostCall{kind: .snapshot}, .snapshot)!.snapshot
}

fn (host &Host) diff_snapshot(target &NativeHandle) !multibuffer.BufferDiffSnapshot {
	return host.request(target, HostCall{kind: .diff_snapshot}, .diff_snapshot)!.diff_snapshot
}

fn (host &Host) buffer_snapshot(target &NativeHandle) !multibuffer.BufferSnapshot {
	return host.request(target, HostCall{kind: .buffer_snapshot}, .buffer_snapshot)!.buffer_snapshot
}

fn (host &Host) editor_info(target &NativeHandle) !EditorInfo {
	return host.request(target, HostCall{kind: .editor_info}, .editor_info)!.editor_info
}

pub fn (host &Host) invoke_editor(target &NativeHandle, request HostCall) !HostReply {
	return host.call(host.context_id, target, request)
}

pub struct SplitLhsDiffHunkRenderer {
pub:
	splittable WeakHandle
	rhs_editor WeakHandle
}

pub fn (renderer &SplitLhsDiffHunkRenderer) render_hunk_controls(row u32, status multibuffer.DiffHunkStatus, range multibuffer.AnchorRange, created bool, line_height f32, editor &NativeHandle, host &Host) !UiElement {
	mut owner := renderer.splittable.upgrade() or { return UiElement{kind: .empty} }
	defer { owner.drop() }
	mut rhs := renderer.rhs_editor.upgrade() or { return error('live splittable editor lost its rhs entity') }
	defer { rhs.drop() }
	return host.request(&rhs, HostCall{ kind: .render_hunk_controls, integer: int(row), hunk_status: status, hunk_range: range, is_created_file: created, line_height: line_height, related: [editor.clone()] }, .element)!.element
}

pub fn (renderer &SplitLhsDiffHunkRenderer) render_hunk_as_staged(status multibuffer.DiffHunkStatus, host &Host) !bool {
	mut owner := renderer.splittable.upgrade() or { return false }
	defer { owner.drop() }
	mut rhs := renderer.rhs_editor.upgrade() or { return error('live splittable editor lost its rhs entity') }
	defer { rhs.drop() }
	return host.request(&rhs, HostCall{kind: .render_hunk_as_staged, hunk_status: status}, .boolean)!.boolean
}
