// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

import sync.arc

pub enum NativeOperation {
	edit
	edit_before
	edit_non_coalesce
	autoindent_ranges
	set_active_selections
	remove_active_selections
	set_group_interval
	wait_for_anchors
	refresh_preview
	record_changes
}

pub enum HandleKind {
	buffer
	diff
	multibuffer
}

// Native entities are shared owners, not copyable numeric leases. Moving a handle
// transfers its Arc; clone() acquires another owner and scope exit releases it.
pub struct StrongHandle implements Owned, IClone, Drop {
pub:
	id         u64
	generation u64
	kind       HandleKind
mut:
	resource arc.Arc[NativeResource]
}

pub struct WeakHandle implements IClone {
pub:
	id         u64
	generation u64
	kind       HandleKind
mut:
	resource   ?arc.Weak[NativeResource]
}

// The adapter owns exactly one native retain per live Arc allocation. The final
// V owner invokes its release callback even on an error return or scope exit.
struct NativeResource implements Drop {
	id         u64
	kind       HandleKind
	on_release ?fn (u64, HandleKind)
}

// Reached through generic Arc payload destruction. Keep the adapter callback
// reachable when the pinned compiler prunes otherwise private functions.
@[markused]
fn (mut resource NativeResource) drop() {
	if release := resource.on_release { release(resource.id, resource.kind) }
}

pub fn (handle &StrongHandle) clone() StrongHandle {
	return StrongHandle{ id: handle.id, generation: handle.generation, kind: handle.kind, resource: handle.resource.clone() }
}

pub fn (mut handle StrongHandle) drop() { handle.resource.drop() }

pub fn (handle &StrongHandle) strong_count() u64 { return handle.resource.strong_count() }

pub fn (handle &WeakHandle) clone() WeakHandle {
	if resource := handle.resource {
		return WeakHandle{ id: handle.id, generation: handle.generation, kind: handle.kind, resource: resource.clone() }
	}
	return WeakHandle{}
}

pub fn (handle &WeakHandle) upgrade() ?StrongHandle {
	weak := handle.resource or { return none }
	resource := weak.upgrade()?
	return StrongHandle{ id: handle.id, generation: handle.generation, kind: handle.kind, resource: resource }
}

// Checking liveness is a scoped borrow of a temporary strong owner. Release it
// explicitly so no optional-return temporary can extend the native lifetime.
pub fn (handle &WeakHandle) is_alive() bool {
	mut strong := handle.upgrade() or { return false }
	defer { strong.drop() }
	return true
}

pub struct AnchoredEdit implements IClone {
pub:
	range TextAnchorRange
	text  string
}

pub struct ActiveSelection {
pub:
	id       u64
	start    Anchor
	end      Anchor
	reversed bool
	goal     int
}

pub struct BufferSelection {
pub:
	id       u64
	start    TextAnchor
	end      TextAnchor
	reversed bool
	goal     SelectionGoal
}

pub struct NativeRequest implements IClone {
pub:
	id                u64
	operation         NativeOperation
	buffer_id         u64
	owner             WeakHandle
	edits             []AnchoredEdit
	autoindent_mode   AutoindentMode
	ranges            []OffsetRange
	selections        []BufferSelection
	anchors           []TextAnchor
	line_mode         bool
	cursor_shape      CursorShape
	group_interval_ns i64
}

pub struct NativeReply implements IClone {
pub:
	snapshot  ?BufferSnapshot
	completed bool
}

pub type NativeAdapter = fn (NativeRequest) !NativeReply

pub struct Observer implements IClone {
pub:
	id          u64
	owner       WeakHandle
	target      WeakHandle
	diff        bool
	inverted    bool
	main_buffer ?WeakHandle
}

pub struct Subscription implements IClone {
pub:
	id    u64
	owner WeakHandle
mut:
	pending []TextEdit
}

pub struct History implements IClone {
pub mut:
	group_interval_ns i64
	undo_stack        []u64
	redo_stack        []u64
}

pub struct BufferState implements Owned {
pub:
	buffer        StrongHandle
	subscriptions [2]u64
}

pub struct DiffState implements Owned {
pub:
	diff         StrongHandle
	main_buffer  ?StrongHandle
	subscription u64
}

// Membership-checked references borrow map entries without cloning native owners.
fn borrow_buffer_state[^a](states &^a map[u64]BufferState, id u64) ?&^a BufferState {
	if id !in states { return none }
	return unsafe { &states[id] }
}

fn borrow_diff_state[^a](states &^a map[u64]DiffState, id u64) ?&^a DiffState {
	if id !in states { return none }
	return unsafe { &states[id] }
}

pub struct Runtime implements Owned {
pub mut:
	native                   ?NativeAdapter
	buffer_snapshots         map[u64]BufferSnapshot
	diff_snapshots           map[u64]BufferDiffSnapshot
	events                   []Event
	notifications            []u64
	requests                 []NativeRequest
	observers                map[u64]Observer
	topics                   map[u64]Subscription
	native_retain            ?fn (u64, HandleKind)
	native_release           ?fn (u64, HandleKind)
	cancel_native_wait       ?fn (u64)
	weak_handles             map[string]WeakHandle
	completed_requests       map[u64]bool
	next_id                  u64 = 1
	excerpt_context_provider ?fn (&Runtime) int
}

pub struct MultiBuffer implements Owned {
mut:
	id               u64
	owner_handle     StrongHandle
	snapshot_state   MultiBufferSnapshot
	buffers          map[u64]BufferState
	diffs            map[u64]DiffState
	singleton        bool
	history          History
	title_value      ?string
	capability_value Capability
	changed_buffers  map[u64]bool
	released         bool
}

fn handle_key(id u64, kind HandleKind) string { return '${int(kind)}:${id}' }

fn (mut cx Runtime) alloc_id() u64 {
	cx.prune_expired()
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (mut cx Runtime) retain(id u64, kind HandleKind) StrongHandle {
	key := handle_key(id, kind)
	if key in cx.weak_handles {
		weak := unsafe { &cx.weak_handles[key] }
		if handle := weak.upgrade() { return handle }
	}
	generation := cx.alloc_id()
	if retain := cx.native_retain { retain(id, kind) }
	handle := StrongHandle{
		id: id
		generation: generation
		kind: kind
		resource: arc.new(NativeResource{ id: id, kind: kind, on_release: cx.native_release })
	}
	cx.weak_handles[key] = handle.downgrade()
	return handle
}

pub fn (handle &StrongHandle) downgrade() WeakHandle {
	return WeakHandle{ id: handle.id, generation: handle.generation, kind: handle.kind, resource: handle.resource.downgrade() }
}

pub fn (mut cx Runtime) upgrade(handle &WeakHandle) ?StrongHandle {
	return handle.upgrade()
}

// An eager release consumes the handle. A second release is a use-after-move
// error in V; ordinary scope destruction needs no explicit Runtime call.
pub fn (mut cx Runtime) release(handle StrongHandle) {
	mut owned := handle
	owned.drop()
}

pub fn (cx &Runtime) owner_alive(handle &WeakHandle) bool {
	return handle.kind == .multibuffer && handle.is_alive()
}

// Observer bookkeeping owns only weak references. Pruning never decides when a
// native resource dies: Arc destruction already did that at the owner's scope.
fn (cx &Runtime) observer_alive(id u64) bool {
	if id !in cx.observers { return false }
	observer := unsafe { &cx.observers[id] }
	return observer.owner.is_alive() && observer.target.is_alive()
}

fn (cx &Runtime) topic_alive(id u64) bool {
	if id !in cx.topics { return false }
	topic := unsafe { &cx.topics[id] }
	return topic.owner.is_alive()
}

pub fn (mut cx Runtime) prune_expired() {
	for id in cx.observers.keys() {
		if !cx.observer_alive(id) { cx.observers.delete(id) }
	}
	for id in cx.topics.keys() {
		if !cx.topic_alive(id) { cx.topics.delete(id) }
	}
	for key in cx.weak_handles.keys() {
		if !cx.weak_handles[key].is_alive() { cx.weak_handles.delete(key) }
	}
}

pub fn (cx &^a Runtime) buffer_snapshot[^a](id u64) ?&^a BufferSnapshot {
	if id !in cx.buffer_snapshots { return none }
	return unsafe { &cx.buffer_snapshots[id] }
}

pub fn (cx &^a Runtime) diff_snapshot[^a](id u64) ?&^a BufferDiffSnapshot {
	if id !in cx.diff_snapshots { return none }
	return unsafe { &cx.diff_snapshots[id] }
}

pub fn (mut cx Runtime) supply_buffer_snapshot(snapshot BufferSnapshot) ! {
	validate_buffer_snapshot(&snapshot)!
	cx.buffer_snapshots[snapshot.id] = snapshot.clone()
}

pub fn (mut cx Runtime) supply_diff_snapshot(snapshot BufferDiffSnapshot) {
	cx.diff_snapshots[snapshot.id] = snapshot.clone()
}

fn (mut cx Runtime) invoke(request NativeRequest) !NativeReply {
	adapter := cx.native or { return error('native Buffer adapter is not installed for ${request.operation}') }
	cx.requests << request.clone()
	reply := adapter(request.clone())!
	if snapshot := reply.snapshot { cx.supply_buffer_snapshot(snapshot.clone())! }
	if reply.completed { cx.completed_requests[request.id] = true }
	return reply
}

fn (mut cx Runtime) notify(id u64) { cx.notifications << id }

fn (mut cx Runtime) emit(event Event) { cx.events << event.clone() }

pub fn excerpt_context_lines(cx &Runtime) int {
	if provider := cx.excerpt_context_provider { return provider(cx) }
	return 2
}

fn (buffer &MultiBuffer) weak(_ &Runtime) WeakHandle {
	return buffer.owner_handle.downgrade()
}

fn (mut cx Runtime) observe(owner &WeakHandle, target &StrongHandle, is_diff bool, inverted bool, main_buffer ?WeakHandle) u64 {
	id := cx.alloc_id()
	cx.observers[id] = Observer{ id: id, owner: owner.clone(), target: target.downgrade(), diff: is_diff, inverted: inverted, main_buffer: main_buffer }
	return id
}

pub fn new_multibuffer(capability Capability, mut cx Runtime) MultiBuffer {
	return new_multibuffer_with_snapshot(capability, MultiBufferSnapshot{ show_headers: true, show_deleted_hunks: true }, mut cx)
}

pub fn multibuffer_without_headers(capability Capability, mut cx Runtime) MultiBuffer {
	return new_multibuffer_with_snapshot(capability, MultiBufferSnapshot{ show_deleted_hunks: true }, mut cx)
}

pub fn new_multibuffer_with_snapshot(capability Capability, snapshot MultiBufferSnapshot, mut cx Runtime) MultiBuffer {
	$if !ownership ? {
		$compile_error('Build multibuffer with V -ownership')
	}
	id := cx.alloc_id()
	owner_handle := cx.retain(id, .multibuffer)
	return MultiBuffer{ id: id, owner_handle: owner_handle, capability_value: capability, snapshot_state: snapshot.clone() }
}

pub fn singleton_multibuffer(id u64, mut cx Runtime) !MultiBuffer {
	snapshot := cx.buffer_snapshot(id) or { return error('buffer snapshot is missing') }
	capability := snapshot.capability
	mut result := new_multibuffer_with_snapshot(capability, MultiBufferSnapshot{ singleton: true, show_deleted_hunks: true }, mut cx)
	result.singleton = true
	buffer := cx.buffer_snapshot(id) or { return error('buffer snapshot is missing') }
	range := PointRange{ end: buffer.max_point() }
	result.set_excerpts_for_path(path_key_sorted(0), id, [range], 0, mut cx) or {
		result.release(mut cx)
		return err
	}
	return result
}

// The excerpt-management sibling is represented by a concrete input contract.
// This helper projects supplied Buffer snapshots; it never fabricates native state.
pub fn (mut buffer MultiBuffer) set_excerpts_for_path(path PathKey, id u64, ranges []PointRange, context_lines int, mut cx Runtime) ! {
	current := cx.buffer_snapshot(id) or { return error('buffer snapshot is missing') }
	mut path_index := -1
	for i, key in buffer.snapshot_state.path_keys {
		if key == path {
			path_index = i
			break
		}
	}
	if path_index < 0 {
		path_index = buffer.snapshot_state.path_keys.len
		buffer.snapshot_state.path_keys << path.clone()
	}
	buffer.snapshot_state.buffers.insert(id, BufferStateSnapshot{ path_key: path.clone(), path_key_index: u64(path_index), buffer_snapshot: current.clone(), status: current.status })
	mut excerpts := []Excerpt{}
	for excerpt in buffer.snapshot_state.excerpts {
		if excerpt.path_key != path { excerpts << excerpt.clone() }
	}
	for range in merge_excerpt_ranges(build_excerpt_ranges(ranges, context_lines, current)) {
		anchors := ExcerptRange{ context: TextAnchorRange{ start: current.anchor_before(current.point_to_offset(range.context.start)), end: current.anchor_after(current.point_to_offset(range.context.end)) }, primary: TextAnchorRange{ start: current.anchor_before(current.point_to_offset(range.primary.start)), end: current.anchor_after(current.point_to_offset(range.primary.end)) } }
		excerpts << new_excerpt(path.clone(), u64(path_index), current, anchors, false)
	}
	excerpts.sort_with_compare(fn (a &Excerpt, b &Excerpt) int {
		comparison := a.path_key.cmp(b.path_key)
		return if comparison != 0 {
			comparison
		} else {
			compare_int(a.range.context.start.offset, b.range.context.start.offset)
		}
	})
	mut finalized := []Excerpt{}
	for i, excerpt in excerpts {
		finalized << Excerpt{ ...excerpt, path_key: excerpt.path_key.clone(), has_trailing_newline: i + 1 < excerpts.len }
	}
	old_len := buffer.snapshot_state.excerpt_prefix(buffer.snapshot_state.excerpts.len).len
	buffer.snapshot_state.excerpts = finalized
	new_len := buffer.snapshot_state.excerpt_prefix(buffer.snapshot_state.excerpts.len).len
	if id !in buffer.buffers {
		handle := cx.retain(id, .buffer)
		owner := buffer.weak(&cx)
		observe := cx.observe(&owner, &handle, false, false, none)
		subscribe := cx.observe(&owner, &handle, false, false, none)
		buffer.buffers[id] = BufferState{ buffer: handle, subscriptions: [observe, subscribe]! }
		request := NativeRequest{ id: cx.alloc_id(), operation: .record_changes, buffer_id: id, owner: owner.clone() }
		cx.invoke(request)!
	}
	edits := sync_diff_transforms(mut buffer.snapshot_state, [TextEdit{ old: OffsetRange{ end: old_len }, new: OffsetRange{ end: new_len } }], DiffChangeKind{})
	buffer.publish(edits, mut cx)
	cx.emit(Event{ kind: .buffer_ranges_updated, buffer_id: id, path_key: path.clone(), ranges: buffer.snapshot_state.excerpts_for_buffer(id) })
}

pub fn (buffer &MultiBuffer) clone_buffer(mut cx Runtime) !MultiBuffer {
	mut result := new_multibuffer_with_snapshot(buffer.capability_value, buffer.snapshot_state.clone(), mut cx)
	buffer.populate_clone(mut result, mut cx) or {
		drop_owned(result)
		return err
	}
	return result
}

fn (buffer &MultiBuffer) populate_clone(mut result MultiBuffer, mut cx Runtime) ! {
	result.singleton = buffer.singleton
	result.history = buffer.history.clone()
	result.changed_buffers = buffer.changed_buffers.clone()
	if title := buffer.title_value { result.title_value = title.clone() }
	for id in buffer.buffers.keys() {
		state := borrow_buffer_state(&buffer.buffers, id) or { continue }
		handle := cx.retain(state.buffer.id, .buffer)
		owner := result.weak(&cx)
		request := NativeRequest{ id: cx.alloc_id(), operation: .record_changes, buffer_id: id, owner: owner.clone() }
		cx.invoke(request) or {
			cx.release(handle)
			return err
		}
		observe := cx.observe(&owner, &handle, false, false, none)
		subscribe := cx.observe(&owner, &handle, false, false, none)
		result.buffers[id] = BufferState{ buffer: handle, subscriptions: [observe, subscribe]! }
	}
	for id in buffer.diffs.keys() {
		state := borrow_diff_state(&buffer.diffs, id) or { continue }
		result.diffs[id] = new_diff_state(state.diff.id, result.weak(&cx), none, mut cx)
	}
}

pub fn (mut buffer MultiBuffer) release(mut cx Runtime) {
	if buffer.released { return }
	for id in buffer.buffers.keys() {
		state := borrow_buffer_state(&buffer.buffers, id) or { continue }
		for subscription in state.subscriptions { cx.observers.delete(subscription) }
	}
	for id in buffer.diffs.keys() {
		state := borrow_diff_state(&buffer.diffs, id) or { continue }
		cx.observers.delete(state.subscription)
	}
	for id in cx.topics.keys() { if cx.topics[id].owner.id == buffer.id { cx.topics.delete(id) } }
	buffer.released = true
	buffer.buffers.clear()
	buffer.diffs.clear()
	buffer.owner_handle.drop()
	cx.prune_expired()
}

pub fn (mut buffer MultiBuffer) set_group_interval(interval_ns i64, mut cx Runtime) ! {
	buffer.history.group_interval_ns = interval_ns
	if buffer.singleton {
		for id, _ in buffer.buffers {
			cx.invoke(NativeRequest{ id: cx.alloc_id(), operation: .set_group_interval, buffer_id: id, group_interval_ns: interval_ns })!
		}
	}
}

pub fn (mut buffer MultiBuffer) with_title(title string) { buffer.title_value = title.clone() }

pub fn (buffer &MultiBuffer) read_only() bool { return buffer.capability_value != .read_write }

pub fn (buffer &MultiBuffer) capability() Capability { return buffer.capability_value }

pub fn (mut buffer MultiBuffer) snapshot(mut cx Runtime) MultiBufferSnapshot {
	buffer.sync(mut cx)
	return buffer.snapshot_state.clone()
}

pub fn (buffer &^a MultiBuffer) read[^a]() &^a MultiBufferSnapshot { return &buffer.snapshot_state }

pub fn (mut buffer MultiBuffer) read_synced(mut cx Runtime) &MultiBufferSnapshot {
	buffer.sync(mut cx)
	return &buffer.snapshot_state
}

fn (buffer &MultiBuffer) singleton_buffer_id() ?u64 {
	if !buffer.singleton { return none }
	for id, _ in buffer.buffers { return id }
	return none
}

pub fn (buffer &MultiBuffer) as_singleton(mut cx Runtime) ?StrongHandle {
	id := buffer.singleton_buffer_id()?
	return cx.retain(id, .buffer)
}

pub fn (buffer &MultiBuffer) is_singleton() bool { return buffer.singleton }

pub fn (mut buffer MultiBuffer) subscribe(mut cx Runtime) u64 {
	id := cx.alloc_id()
	cx.topics[id] = Subscription{ id: id, owner: buffer.weak(&cx) }
	return id
}

pub fn (mut cx Runtime) consume_edits(id u64) []TextEdit {
	if id !in cx.topics { return []TextEdit{} }
	saved := cx.topics[id].clone()
	out := saved.pending.clone()
	cx.topics[id] = Subscription{ id: saved.id, owner: saved.owner.clone() }
	return out
}

fn (buffer &MultiBuffer) publish(edits []TextEdit, mut cx Runtime) {
	if edits.len == 0 { return }
	ids := cx.topics.keys()
	for id in ids {
		if id !in cx.topics { continue }
		saved := cx.topics[id].clone()
		if saved.owner.id != buffer.id { continue }
		mut pending := saved.pending.clone()
		pending << edits
		cx.topics[id] = Subscription{ id: id, owner: saved.owner.clone(), pending: pending }
	}
}

pub fn (buffer &MultiBuffer) is_dirty() bool { return buffer.snapshot_state.is_dirty() }

pub fn (buffer &MultiBuffer) has_deleted_file() bool {
	return buffer.snapshot_state.has_deleted_file()
}

pub fn (buffer &MultiBuffer) has_conflict() bool { return buffer.snapshot_state.has_conflict() }

pub fn (buffer &MultiBuffer) len() int { return buffer.snapshot_state.len() }

pub fn (buffer &MultiBuffer) is_empty() bool { return buffer.buffers.len == 0 }

pub fn (buffer &MultiBuffer) all_buffers_iter(mut cx Runtime) []StrongHandle {
	mut ids := buffer.buffers.keys()
	ids.sort()
	mut out := []StrongHandle{}
	for id in ids {
		state := borrow_buffer_state(&buffer.buffers, id) or { continue }
		out << cx.retain(state.buffer.id, .buffer)
	}
	return out
}

pub fn (buffer &MultiBuffer) all_buffers(mut cx Runtime) []StrongHandle {
	return buffer.all_buffers_iter(mut cx)
}

pub fn (buffer &MultiBuffer) buffer(id u64, mut cx Runtime) ?StrongHandle {
	state := borrow_buffer_state(&buffer.buffers, id) or { return none }
	return cx.retain(state.buffer.id, .buffer)
}

// Excerpt::buffer returns a retained native entity, matching Entity::clone.
pub fn (excerpt &Excerpt) buffer(multi &MultiBuffer, mut cx Runtime) StrongHandle {
	state := borrow_buffer_state(&multi.buffers, excerpt.buffer_id) or { panic('buffer entity not found for excerpt') }
	return cx.retain(state.buffer.id, .buffer)
}

pub fn (buffer &MultiBuffer) for_each_buffer(callback fn (&StrongHandle)) {
	mut ids := buffer.buffers.keys()
	ids.sort()
	for id in ids {
		state := borrow_buffer_state(&buffer.buffers, id) or { continue }
		callback(&state.buffer)
	}
}

pub fn (buffer &MultiBuffer) explicit_title() ?string {
	if title := buffer.title_value { return title.clone() }
	return none
}

pub const default_title = 'untitled'

pub fn (buffer &MultiBuffer) title(cx &Runtime) string {
	if title := buffer.title_value { return title.clone() }
	if id := buffer.singleton_buffer_id() {
		if snapshot := cx.buffer_snapshot(id) {
			if file := snapshot.file { return file.file_name.clone() }
			if title := buffer_content_title(snapshot) { return title.clone() }
		}
	}
	return default_title
}

pub fn (mut buffer MultiBuffer) set_title(title string, mut cx Runtime) {
	buffer.title_value = title.clone()
	cx.notify(buffer.id)
}

pub fn (buffer &MultiBuffer) refresh_preview(mut cx Runtime) ! {
	for id, _ in buffer.buffers {
		cx.invoke(NativeRequest{ id: cx.alloc_id(), operation: .refresh_preview, buffer_id: id })!
	}
}

pub fn (buffer &MultiBuffer) preserve_preview(cx &Runtime) bool {
	for id, _ in buffer.buffers {
		snapshot := cx.buffer_snapshot(id) or { return false }
		if !snapshot.preserve_preview { return false }
	}
	return true
}

pub fn (mut buffer MultiBuffer) on_buffer_event(id u64, event BufferEvent, mut cx Runtime) {
	mut kind := EventKind.edited
	match event.kind {
		.edited { kind = .edited }
		.dirty_changed { kind = .dirty_changed }
		.saved { kind = .saved }
		.file_handle_changed { kind = .file_handle_changed }
		.reloaded { kind = .reloaded }
		.language_changed { kind = .language_changed }
		.settings_changed { kind = .settings_changed }
		.reparsed { kind = .reparsed }
		.diagnostics_updated { kind = .diagnostics_updated }
		.capability_changed {
			if snapshot := cx.buffer_snapshot(id) { buffer.capability_value = snapshot.capability }
			kind = .capability_changed
		}
		.operation, .reload_needed { return }
	}
	cx.emit(Event{
		kind:          kind
		buffer_id:     id
		has_language:  event.has_language
		source:        event.source
		edited_buffer: if kind == .edited {
			?u64(id)
		} else {
			?u64(none)
		}
	})
}

pub fn (mut buffer MultiBuffer) record_buffer_change(id u64) {
	if id in buffer.buffers { buffer.changed_buffers[id] = true }
}

pub fn (mut buffer MultiBuffer) observe_buffer_change(subscription_id u64, event ?BufferEvent, mut cx Runtime) {
	if subscription_id !in cx.observers { return }
	observer := cx.observers[subscription_id].clone()
	if observer.owner.id != buffer.id || !cx.owner_alive(&observer.owner) { return }
	buffer.record_buffer_change(observer.target.id)
	cx.notify(buffer.id)
	if value := event { buffer.on_buffer_event(observer.target.id, value, mut cx) }
}

pub fn (buffer &MultiBuffer) point_to_buffer_offset(offset int) ?OwnedBufferPosition {
	value := buffer.snapshot_state.point_to_buffer_offset(offset)?
	state := borrow_buffer_state(&buffer.buffers, value.buffer_id)?
	return OwnedBufferPosition{ buffer: state.buffer.clone(), buffer_id: value.buffer_id, offset: value.offset }
}

pub fn (buffer &MultiBuffer) point_to_buffer_point(point Point) ?OwnedBufferPoint {
	value := buffer.snapshot_state.point_to_buffer_point(point)?
	state := borrow_buffer_state(&buffer.buffers, value.buffer_id)?
	return OwnedBufferPoint{ buffer: state.buffer.clone(), buffer_id: value.buffer_id, point: value.point }
}

pub fn (buffer &MultiBuffer) buffer_point_to_anchor(id u64, point Point, cx &Runtime) ?Anchor {
	snapshot := cx.buffer_snapshot(id)?
	anchor := snapshot.anchor_after(snapshot.point_to_offset(point))
	path := buffer.snapshot_state.path_key_index_for_buffer(id)?
	mut found := ?Anchor(none)
	for excerpt in buffer.snapshot_state.excerpts_for_buffer(id) {
		if excerpt.context.start.cmp(anchor, snapshot) > 0 {
			return anchor_in_buffer(path, excerpt.context.start)
		}
		if excerpt.context.end.cmp(anchor, snapshot) >= 0 { return anchor_in_buffer(path, anchor) }
		found = anchor_in_buffer(path, excerpt.context.end)
	}
	return found
}

pub fn (buffer &MultiBuffer) text_anchor_for_position(offset int) ?OwnedBufferAnchor {
	anchor := buffer.snapshot_state.anchor_before(offset)
	if anchor.kind != .normal { return none }
	state := borrow_buffer_state(&buffer.buffers, anchor.text_anchor.buffer_id)?
	return OwnedBufferAnchor{ buffer: state.buffer.clone(), buffer_id: anchor.text_anchor.buffer_id, anchor: anchor.text_anchor }
}

pub struct AnchorWait implements Owned {
pub mut:
	requests   []u64
	error_text ?string
mut:
	retained []NativeAnchorWait
	finished bool
}

pub fn (buffer &MultiBuffer) wait_for_anchors(anchors []Anchor, mut cx Runtime) !AnchorWait {
	mut requests := []u64{}
	mut retained := []NativeAnchorWait{}
	mut failure := ?string(none)
	for anchor in anchors {
		if anchor.kind != .normal { continue }
		id := anchor.text_anchor.buffer_id
		if id !in buffer.buffers {
			failure = 'buffer ${id} is not part of this multi-buffer'
			break
		}
		request_id := cx.alloc_id()
		retained << NativeAnchorWait{ id: request_id, buffer: cx.retain(id, .buffer), cancel_native: cx.cancel_native_wait }
		requests << request_id
		cx.invoke(NativeRequest{ id: request_id, operation: .wait_for_anchors, buffer_id: id, anchors: [anchor.text_anchor] }) or {
			// Construction has not transferred these owners to AnchorWait yet.
			// Destroy the partial request list on this error edge as well.
			drop_owned(retained)
			drop_owned(requests)
			drop_owned(failure)
			return err
		}
	}
	return AnchorWait{ requests: requests, retained: retained, error_text: failure }
}

// Each async request owns its captured entity and cancellation callback. The
// enclosing aggregate and its array receive V's ordinary recursive destruction.
struct NativeAnchorWait implements Drop {
	id            u64
	cancel_native ?fn (u64)
mut:
	buffer    StrongHandle
	completed bool
}

// Array cleanup in dependent modules calls this destructor through generated C.
@[markused]
fn (mut request NativeAnchorWait) drop() {
	if !request.completed {
		request.completed = true
		if cancel := request.cancel_native { cancel(request.id) }
	}
	request.buffer.drop()
}

fn (wait &AnchorWait) failure() ?string {
	if message := wait.error_text { return message.clone() }
	return none
}

pub fn (mut wait AnchorWait) poll(mut cx Runtime) !bool {
	if message := wait.failure() {
		wait.cancel(mut cx)
		return error(message)
	}
	// Cancellation drops captures, but cannot make an unfinished native request
	// complete. Keep checking the request IDs even after the guards are gone.
	for id in wait.requests {
		if !(cx.completed_requests[id] or { false }) { return false }
	}
	for mut request in wait.retained { request.completed = true }
	wait.finished = true
	wait.retained.clear()
	return true
}

pub fn (mut wait AnchorWait) cancel(mut cx Runtime) {
	if wait.finished { return }
	wait.finished = true
	for mut request in wait.retained {
		request.completed = cx.completed_requests[request.id] or { false }
	}
	wait.retained.clear()
}
