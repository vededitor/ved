// SPDX-License-Identifier: GPL-3.0-or-later
module hoverlinks

import sync.arc

// Exact external CRDT, GPUI, linkify, URL, LSP and project operations. Each
// returned entity/task ID transfers one native lease. Async native operations
// must retain their own arguments before returning; callback borrows last only
// for that call. An unimplemented operational adapter fails explicitly.
pub struct NativeApi {
pub:
	snapshot                  fn (u64, &Entity) Snapshot                                           = missing_snapshot
	buffer_snapshot           fn (u64, &Entity) BufferSnapshot                                     = missing_buffer_snapshot
	facts                     fn (u64, &Entity) EditorFacts                                        = missing_facts
	project                   fn (u64, &Entity) ?Entity                                            = missing_project
	provider                  fn (u64, &Entity) ?Entity                                            = missing_provider
	workspace                 fn (u64, &Entity) ?Entity                                            = missing_workspace
	resolve_anchor            fn (u64, &Snapshot, Anchor) ?ResolvedAnchor                          = missing_resolve_anchor
	display_anchor            fn (u64, &Snapshot, DisplayPoint) Anchor                             = missing_display_anchor
	can_resolve               fn (u64, &Snapshot, Anchor) bool                                     = missing_can_resolve
	snapshot_bias             fn (u64, &Snapshot, Anchor, Bias) Anchor                             = missing_snapshot_bias
	compare                   fn (u64, &Snapshot, Anchor, Anchor) int                              = missing_compare
	bias                      fn (u64, &BufferSnapshot, Anchor, Bias) Anchor                       = missing_bias
	anchor_at                 fn (u64, &BufferSnapshot, int, Bias) Anchor                          = missing_anchor_at
	offset                    fn (u64, &BufferSnapshot, Anchor) int                                = missing_offset
	map_range                 fn (u64, &Snapshot, AnchorRange) ?AnchorRange                        = missing_map_range
	surrounding_word          fn (u64, &Snapshot, Anchor) AnchorRange                              = missing_surrounding_word
	navigation_entry          fn (u64, &Entity, Anchor) ?NavigationEntry                           = missing_navigation_entry
	cmd_or_ctrl               fn (u64, Modifiers) bool                                             = missing_cmd_or_ctrl
	alt_pressed               fn (u64, Modifiers) bool                                             = missing_alt_pressed
	update_inlay              fn (u64, &Entity, &Snapshot, ?DisplayPoint, ?MousePoint, bool, bool) = missing_update_inlay
	clear_highlights          fn (u64, &Entity)                          = missing_clear_highlights
	highlight                 fn (u64, &Entity, RangeInEditor, f32)      = missing_highlight
	select_begin              fn (u64, &Entity, DisplayPoint, bool, u32) = missing_select_begin
	select_end                fn (u64, &Entity) = missing_select_end
	document_links            fn (u64, &Entity, &Entity, Anchor) ?NativeTask                     = missing_document_links
	poll_document_links       fn (u64, u64) DocumentPoll                                         = missing_poll_document_links
	definitions               fn (u64, &Entity, &Entity, Anchor, GotoDefinitionKind) ?NativeTask = missing_definitions
	poll_definitions          fn (u64, u64) DefinitionPoll                   = missing_poll_definitions
	resolve_path              fn (u64, &Entity, &Entity, &string) NativeTask = missing_resolve_path
	poll_path                 fn (u64, u64) ResolvePoll                      = missing_poll_path
	parse_path_position       fn (u64, &string) ParsedFilePosition           = missing_parse_path_position
	find_url_ranges           fn (u64, &string) []OffsetRange                = missing_find_url_ranges
	parse_uri                 fn (u64, &string) ?UriFacts                    = missing_parse_uri
	source_position           fn (u64, &string) ?LspPosition                 = missing_source_position
	navigate                  fn (u64, &Entity, GotoDefinitionKind, []HoverLink, ?NavigationEntry, bool) NativeTask = missing_navigate
	poll_navigation           fn (u64, u64) NavigationPoll                     = missing_poll_navigation
	find_references           fn (u64, &Entity)                                = missing_find_references
	action_available          fn (u64, &Entity, &OpenDefinitionLocations) bool = missing_action_available
	focus_handle              fn (u64, &Entity) Entity                         = missing_focus_handle
	dispatch_action           fn (u64, &Entity, OpenDefinitionLocations)       = missing_dispatch_action
	propagate                 fn (u64, &Entity)                          = missing_propagate
	popovers                  fn (u64, &Entity) []PopoverRange           = missing_popovers
	scroll_popover            fn (u64, &Entity, u64, ScrollAmount)       = missing_scroll_popover
	scroll_context_menu       fn (u64, &Entity, ScrollAmount)            = missing_scroll_context_menu
	item_editor               fn (u64, &Entity) ?Entity                  = missing_item_editor
	singleton_buffer          fn (u64, &Entity) ?Entity                  = missing_singleton_buffer
	point_from_external_input fn (u64, &BufferSnapshot, u32, u32) Anchor = missing_point_from_external_input
	go_to_point_silently      fn (u64, &Entity, Anchor)                  = missing_go_to_point_silently
	release_task              fn (u64, u64, bool)                        = missing_release_task
	release_entity            fn (u64, u64) = missing_release_entity
	release                   fn (u64)      = no_host_release
}

pub fn new_host(id u64, api NativeApi) Host {
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (h &Host) clone() Host { return Host{ core: h.core.clone() } }

pub fn (h &Host) strong_count() u64 { return h.core.strong_count() }

@[markused]
pub fn (mut h Host) drop() { h.core.drop() }

@[markused]
fn (mut h HostCore) drop() { h.api.release(h.id) }

// Adopt an already-retained native entity lease; native IDs are stable and
// unique for the host lifetime. Ordinary copying uses clone(), not adoption.
pub fn (h &Host) adopt_entity(id u64) Entity {
	assert id != 0
	return Entity{ core: arc.new(EntityCore{ host: h.clone(), id: id }) }
}

pub fn (e &Entity) id() u64 { return e.core.get().id }

pub fn (e &Entity) clone() Entity { return Entity{ core: e.core.clone() } }

pub fn (e &Entity) downgrade() WeakEntity {
	return WeakEntity{ core: e.core.downgrade(), id: e.id() }
}

pub fn (e &Entity) same_allocation(other &Entity) bool { return arc.ptr_eq(&e.core, &other.core) }

@[markused]
pub fn (mut e Entity) drop() { e.core.drop() }

@[markused]
fn (mut e EntityCore) drop() {
	c := e.host.core.get()
	c.api.release_entity(c.id, e.id)
	e.host.drop()
}

pub fn (w &WeakEntity) clone() WeakEntity { return WeakEntity{ core: w.core.clone(), id: w.id } }

pub fn (w &WeakEntity) upgrade() ?Entity {
	c := w.core.upgrade() or { return none }
	return Entity{ core: c }
}

@[markused]
pub fn (mut w WeakEntity) drop() { w.core.drop() }

pub fn new_definition_action(data DefinitionLocations) OpenDefinitionLocations {
	return OpenDefinitionLocations{ data: arc.new(data) }
}

pub fn (a &OpenDefinitionLocations) clone() OpenDefinitionLocations {
	return OpenDefinitionLocations{ data: a.data.clone() }
}

pub fn (a &OpenDefinitionLocations) eq(b &OpenDefinitionLocations) bool {
	return arc.ptr_eq(&a.data, &b.data)
}

pub fn (a &OpenDefinitionLocations) location_count() int { return a.data.get().locations.len }

@[markused]
pub fn (mut a OpenDefinitionLocations) drop() { a.data.drop() }

pub fn (h &Host) adopt_task(task NativeTask) TaskLease {
	assert task.id != 0
	return TaskLease{ host: h.clone(), id: task.id }
}

@[markused]
pub fn (mut t TaskLease) drop() {
	if t.closed { return }
	t.closed = true
	c := t.host.core.get()
	c.api.release_task(c.id, t.id, !t.complete)
	t.host.drop()
}

fn (mut t TaskLease) finish() {
	t.complete = true
	t.drop()
}

pub fn new_editor(entity Entity, host Host) Editor { return Editor{ entity: entity, host: host } }

pub fn new_executor(host Host) ForegroundExecutor { return ForegroundExecutor{ host: host } }

pub fn (e &Editor) entity_id() u64 { return e.entity.id() }

pub fn (e &Editor) downgrade() WeakEntity { return e.entity.downgrade() }

pub fn (e &Editor) snapshot() Snapshot {
	c := e.host.core.get()
	return c.api.snapshot(c.id, &e.entity)
}

fn (e &Editor) facts() EditorFacts {
	c := e.host.core.get()
	return c.api.facts(c.id, &e.entity)
}

fn (h &Host) buffer_snapshot(buffer &Entity) BufferSnapshot {
	c := h.core.get()
	return c.api.buffer_snapshot(c.id, buffer)
}

fn (h &Host) anchor_at(s &BufferSnapshot, offset int, bias Bias) Anchor {
	c := h.core.get()
	return c.api.anchor_at(c.id, s, offset, bias)
}

fn (h &Host) offset(s &BufferSnapshot, anchor Anchor) int {
	c := h.core.get()
	return c.api.offset(c.id, s, anchor)
}

fn (h &Host) map_range(s &Snapshot, r AnchorRange) ?AnchorRange {
	c := h.core.get()
	return c.api.map_range(c.id, s, r)
}

fn no_host_release(_ u64) {}

fn missing_focus_handle(_ u64, _ &Entity) Entity {
	panic('missing hoverlinks native adapter: focus_handle')
}

fn missing_snapshot_bias(_ u64, _ &Snapshot, _ Anchor, _ Bias) Anchor {
	panic('missing hoverlinks native adapter: snapshot_bias')
}

fn missing_snapshot(_ u64, _ &Entity) Snapshot {
	panic('missing hoverlinks native adapter: snapshot')
}

fn missing_buffer_snapshot(_ u64, _ &Entity) BufferSnapshot {
	panic('missing hoverlinks native adapter: buffer_snapshot')
}

fn missing_facts(_ u64, _ &Entity) EditorFacts { panic('missing hoverlinks native adapter: facts') }

fn missing_project(_ u64, _ &Entity) ?Entity { panic('missing hoverlinks native adapter: project') }

fn missing_provider(_ u64, _ &Entity) ?Entity {
	panic('missing hoverlinks native adapter: provider')
}

fn missing_workspace(_ u64, _ &Entity) ?Entity {
	panic('missing hoverlinks native adapter: workspace')
}

fn missing_resolve_anchor(_ u64, _ &Snapshot, _ Anchor) ?ResolvedAnchor {
	panic('missing hoverlinks native adapter: resolve_anchor')
}

fn missing_can_resolve(_ u64, _ &Snapshot, _ Anchor) bool {
	panic('missing hoverlinks native adapter: can_resolve')
}

fn missing_compare(_ u64, _ &Snapshot, _ Anchor, _ Anchor) int {
	panic('missing hoverlinks native adapter: compare')
}

fn missing_bias(_ u64, _ &BufferSnapshot, _ Anchor, _ Bias) Anchor {
	panic('missing hoverlinks native adapter: bias')
}

fn missing_anchor_at(_ u64, _ &BufferSnapshot, _ int, _ Bias) Anchor {
	panic('missing hoverlinks native adapter: anchor_at')
}

fn missing_offset(_ u64, _ &BufferSnapshot, _ Anchor) int {
	panic('missing hoverlinks native adapter: offset')
}

fn missing_map_range(_ u64, _ &Snapshot, _ AnchorRange) ?AnchorRange {
	panic('missing hoverlinks native adapter: map_range')
}

fn missing_surrounding_word(_ u64, _ &Snapshot, _ Anchor) AnchorRange {
	panic('missing hoverlinks native adapter: surrounding_word')
}

fn missing_navigation_entry(_ u64, _ &Entity, _ Anchor) ?NavigationEntry {
	panic('missing hoverlinks native adapter: navigation_entry')
}

fn missing_cmd_or_ctrl(_ u64, _ Modifiers) bool {
	panic('missing hoverlinks native adapter: cmd_or_ctrl')
}

fn missing_alt_pressed(_ u64, _ Modifiers) bool {
	panic('missing hoverlinks native adapter: alt_pressed')
}

fn missing_update_inlay(_ u64, _ &Entity, _ &Snapshot, _ ?DisplayPoint, _ ?MousePoint, _ bool, _ bool) {
	panic('missing hoverlinks native adapter: update_inlay')
}

fn missing_clear_highlights(_ u64, _ &Entity) {
	panic('missing hoverlinks native adapter: clear_highlights')
}

fn missing_highlight(_ u64, _ &Entity, _ RangeInEditor, _ f32) {
	panic('missing hoverlinks native adapter: highlight')
}

fn missing_select_begin(_ u64, _ &Entity, _ DisplayPoint, _ bool, _ u32) {
	panic('missing hoverlinks native adapter: select_begin')
}

fn missing_display_anchor(_ u64, _ &Snapshot, _ DisplayPoint) Anchor {
	panic('missing hoverlinks native adapter: display_anchor')
}

fn missing_select_end(_ u64, _ &Entity) { panic('missing hoverlinks native adapter: select_end') }

fn missing_document_links(_ u64, _ &Entity, _ &Entity, _ Anchor) ?NativeTask {
	panic('missing hoverlinks native adapter: document_links')
}

fn missing_poll_document_links(_ u64, _ u64) DocumentPoll {
	panic('missing hoverlinks native adapter: poll_document_links')
}

fn missing_definitions(_ u64, _ &Entity, _ &Entity, _ Anchor, _ GotoDefinitionKind) ?NativeTask {
	panic('missing hoverlinks native adapter: definitions')
}

fn missing_poll_definitions(_ u64, _ u64) DefinitionPoll {
	panic('missing hoverlinks native adapter: poll_definitions')
}

fn missing_resolve_path(_ u64, _ &Entity, _ &Entity, _ &string) NativeTask {
	panic('missing hoverlinks native adapter: resolve_path')
}

fn missing_poll_path(_ u64, _ u64) ResolvePoll {
	panic('missing hoverlinks native adapter: poll_path')
}

fn missing_parse_path_position(_ u64, _ &string) ParsedFilePosition {
	panic('missing hoverlinks native adapter: parse_path_position')
}

fn missing_find_url_ranges(_ u64, _ &string) []OffsetRange {
	panic('missing hoverlinks native adapter: find_url_ranges')
}

fn missing_parse_uri(_ u64, _ &string) ?UriFacts {
	panic('missing hoverlinks native adapter: parse_uri')
}

fn missing_source_position(_ u64, _ &string) ?LspPosition {
	panic('missing hoverlinks native adapter: source_position')
}

fn missing_navigate(_ u64, _ &Entity, _ GotoDefinitionKind, _ []HoverLink, _ ?NavigationEntry, _ bool) NativeTask {
	panic('missing hoverlinks native adapter: navigate')
}

fn missing_poll_navigation(_ u64, _ u64) NavigationPoll {
	panic('missing hoverlinks native adapter: poll_navigation')
}

fn missing_find_references(_ u64, _ &Entity) {
	panic('missing hoverlinks native adapter: find_references')
}

fn missing_action_available(_ u64, _ &Entity, _ &OpenDefinitionLocations) bool {
	panic('missing hoverlinks native adapter: action_available')
}

fn missing_dispatch_action(_ u64, _ &Entity, _ OpenDefinitionLocations) {
	panic('missing hoverlinks native adapter: dispatch_action')
}

fn missing_propagate(_ u64, _ &Entity) { panic('missing hoverlinks native adapter: propagate') }

fn missing_popovers(_ u64, _ &Entity) []PopoverRange {
	panic('missing hoverlinks native adapter: popovers')
}

fn missing_scroll_popover(_ u64, _ &Entity, _ u64, _ ScrollAmount) {
	panic('missing hoverlinks native adapter: scroll_popover')
}

fn missing_scroll_context_menu(_ u64, _ &Entity, _ ScrollAmount) {
	panic('missing hoverlinks native adapter: scroll_context_menu')
}

fn missing_item_editor(_ u64, _ &Entity) ?Entity {
	panic('missing hoverlinks native adapter: item_editor')
}

fn missing_singleton_buffer(_ u64, _ &Entity) ?Entity {
	panic('missing hoverlinks native adapter: singleton_buffer')
}

fn missing_point_from_external_input(_ u64, _ &BufferSnapshot, _ u32, _ u32) Anchor {
	panic('missing hoverlinks native adapter: point_from_external_input')
}

fn missing_go_to_point_silently(_ u64, _ &Entity, _ Anchor) {
	panic('missing hoverlinks native adapter: go_to_point_silently')
}

fn missing_release_task(_ u64, _ u64, _ bool) {
	panic('missing hoverlinks native adapter: release_task')
}

fn missing_release_entity(_ u64, _ u64) {
	panic('missing hoverlinks native adapter: release_entity')
}

pub fn (t &TaskLease) task_id() u64 { return t.id }
