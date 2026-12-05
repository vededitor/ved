// SPDX-License-Identifier: GPL-3.0-or-later
module editorrunnables

import sync.arc

// Imported native objects keep their complete foreign representation alive.
// Implementations must release that object when its last owning handle drops.
pub interface NativeResource {
	identity() u64
mut:
	drop()
}

struct NativeBox {
	value NativeResource
}

pub struct NativeHandle implements Owned, IClone, Drop {
	owner arc.Arc[NativeBox] @[required]
}

pub fn native_handle(resource NativeResource) NativeHandle {
	return NativeHandle{ owner: arc.new(NativeBox{ value: resource }) }
}

pub fn (value &NativeHandle) clone() NativeHandle {
	return NativeHandle{ owner: value.owner.clone() }
}

pub fn (value &NativeHandle) identity() u64 { return value.owner.get().value.identity() }

pub fn (value &NativeHandle) strong_count() u64 { return value.owner.strong_count() }

pub fn (mut value NativeHandle) drop() { value.owner.drop() }

pub fn (value &NativeHandle) downgrade() WeakNativeHandle {
	return WeakNativeHandle{ owner: value.owner.downgrade() }
}

pub struct WeakNativeHandle implements Owned, IClone, Drop {
	owner arc.Weak[NativeBox] @[required]
}

pub fn (value &WeakNativeHandle) clone() WeakNativeHandle {
	return WeakNativeHandle{ owner: value.owner.clone() }
}

pub fn (mut value WeakNativeHandle) drop() { value.owner.drop() }

pub fn (value &WeakNativeHandle) upgrade() ?NativeHandle {
	if owner := value.owner.upgrade() { return NativeHandle{ owner: owner } }
	return none
}

// clock::Global is a version vector, not a scalar revision number.
pub struct Global implements IClone {
pub:
	values []u32
}

pub fn (value &Global) changed_since(other &Global) bool {
	if value.values.len > other.values.len { return true }
	for i in 0 .. value.values.len { if value.values[i] > other.values[i] { return true } }
	return false
}

pub struct TaskKey implements Copy {
pub:
	buffer_id u64
	row       u32
}

pub struct OffsetRange implements Copy {
pub:
	start u64
	end   u64
}

pub fn (value OffsetRange) contains(offset u64) bool {
	return value.start <= offset && offset < value.end
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub enum AnchorKind {
	position
	minimum
	maximum
}

pub struct Anchor implements Copy {
pub:
	kind       AnchorKind
	buffer_id  u64
	offset     u64
	excerpt_id u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct BufferLine implements Copy {
pub:
	buffer_id u64
	start     Point
	end       Point
}

pub enum SourceClass {
	user_input
	worktree
	abs_path
	language
	lsp
}

pub struct TaskSourceKind implements Owned, IClone {
pub:
	kind        SourceClass
	id_base     string
	path        string
	language    string
	worktree_id u64
	server_id   u64
	native      []NativeHandle
}

pub struct TaskTemplate implements Owned, IClone {
pub:
	native NativeHandle @[required]
	tags   []string
}

pub struct TemplateBinding implements Owned, IClone {
pub:
	kind     TaskSourceKind
	template TaskTemplate @[required]
}

pub enum RevealStrategy {
	always
	never
	no_focus
}

pub struct ResolvedTask implements Owned, IClone {
pub:
	native NativeHandle @[required]
pub mut:
	reveal RevealStrategy
}

pub struct ResolvedBinding implements Owned, IClone {
pub:
	kind TaskSourceKind
pub mut:
	task ResolvedTask @[required]
}

@[heap]
pub struct TaskContext implements Owned, IClone {
pub:
	native    NativeHandle @[required]
	variables map[string]string
}

pub struct RunnableTasks implements Owned, IClone {
pub mut:
	templates []TemplateBinding
pub:
	offset Anchor
	// We need the column at which the task context evaluation should take place (when we're spawning it via gutter).
	column u32
	// Values of all named captures, including those starting with '_'
	extra_variables map[string]string
	// Full range of the tagged region. We use it to determine which `extra_variables` to grab for context resolution in e.g. a modal.
	context_range OffsetRange
}

pub struct ResolvedTasks implements Owned, IClone {
pub:
	templates []ResolvedBinding
	position  Anchor
}

pub enum RunnableTaskStatus {
	running
	passed
	failed
}

pub enum ScheduledTaskResult {
	success
	failure
	spawn_failed
	cancelled
}

pub fn status_from_result(result ScheduledTaskResult) RunnableTaskStatus {
	return if result == .success { .passed } else { .failed }
}

pub struct BufferInfo implements Owned, IClone {
pub:
	native       NativeHandle @[required]
	id           u64
	version      Global
	has_file     bool
	worktree_id  ?u64
	language     []NativeHandle
	lsp_source   ?string
	visible      bool
	lsp_relevant bool
}

pub struct BufferPosition implements Owned, IClone {
pub:
	buffer BufferInfo @[required]
	offset u64
}

pub struct Location implements Owned, IClone {
pub:
	buffer       BufferInfo @[required]
	range        OffsetRange
	start        Point
	end          Point
	start_anchor Anchor
	native       []NativeHandle
}

pub struct Snapshot implements Owned, IClone, Drop {
pub:
	native        NativeHandle @[required]
	buffers       []BufferInfo
	singleton     ?u64
	visible_range AnchorRange
	cursor        Anchor
	cursor_row    u32
	prefer_lsp    bool
}

pub fn (mut snapshot Snapshot) drop() {
	snapshot.native.drop()
	snapshot.buffers.clear()
	unsafe { snapshot.buffers.free() }
}

pub struct Runnable implements Owned, IClone {
pub:
	buffer_id u64
	language  NativeHandle @[required]
pub mut:
	tags []string
}

pub struct RunnableRange implements Owned, IClone {
pub:
	run_range      AnchorRange
	full_range     OffsetRange
	buffer_id      u64
	extra_captures map[string]string
pub mut:
	runnable Runnable @[required]
}

pub struct RunnableRow implements Owned, IClone {
pub:
	key TaskKey
pub mut:
	tasks RunnableTasks
}

pub struct LspTask implements Owned, IClone {
pub:
	kind     TaskSourceKind
	location []Location
	template TaskTemplate @[required]
}

pub struct InventorySelection implements Owned {
pub:
	inventory   []NativeHandle
	buffer      []NativeHandle
	worktree_id ?u64
}

pub struct SyntaxNode implements Copy {
pub:
	range OffsetRange
}

pub struct Editor implements Owned {
	services  arc.Arc[ServiceBox] @[required]
	buffer    NativeHandle        @[required]
	project   []NativeHandle
	workspace []WeakNativeHandle
pub mut:
	full_mode        bool = true
	gutter_runnables bool = true
	enable_runnables bool = true
	lsp_data_enabled bool = true
	lsp_enabled      map[string]bool
	runnables        RunnableData
}

@[heap]
pub struct ServiceBox {
	api Services
}

pub fn new_editor(api Services, buffer NativeHandle, project []NativeHandle, workspace []WeakNativeHandle) SharedCell[Editor] {
	return shared_cell(Editor{ services: arc.new(ServiceBox{ api: api }), buffer: buffer, project: project, workspace: workspace, runnables: new_runnable_data() })
}
