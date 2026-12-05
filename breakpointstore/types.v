// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/project/src/debugger/breakpoint_store.rs.
module breakpointstore

import sync.arc

//! Module for managing breakpoints in a project.
//!
//! Breakpoints are separate from a session because they're not associated with any particular debug session. They can also be set up without a session running.
pub struct NativeLease implements Drop {
pub:
 id u64
 release fn (u64) @[required]
}
fn (mut value NativeLease) drop() {value.release(value.id)}
pub struct Entity implements IClone {owner arc.Arc[NativeLease] @[required]}
pub fn entity(id u64, release fn (u64)) Entity {return Entity{owner:arc.new(NativeLease{id:id,release:release})}}
pub fn (value &Entity) clone() Entity {return Entity{owner:value.owner.clone()}}
pub fn (value &Entity) id() u64 {return value.owner.get().id}
pub fn (value &'a Entity) lease['a]() &'a NativeLease {return value.owner.get()}
pub struct WeakEntity {owner arc.Weak[NativeLease] @[required]}
pub fn (value &Entity) downgrade() WeakEntity {return WeakEntity{owner:value.owner.downgrade()}}
pub fn (value &WeakEntity) upgrade() ?Entity {owner:=value.owner.upgrade() or {return none}; return Entity{owner:owner}}

// Arc<Path> and Arc<str> retain their shared immutable storage in the port.
pub struct SharedText implements IClone {owner arc.Arc[string] @[required]}
pub fn shared_text(value string) SharedText {return SharedText{owner:arc.new(value)}}
pub fn (value &SharedText) clone() SharedText {return SharedText{owner:value.owner.clone()}}
pub fn (value &SharedText) str() string {return value.owner.get().clone()}
pub fn (value &'a SharedText) text['a]() &'a string {return value.owner.get()}
pub fn (value &SharedText) equals(other &SharedText) bool {return *value.owner.get() == *other.owner.get()}
fn text_option(values &[]SharedText) ?string {if values.len>0{return values[0].str()};return none}
fn text_values(value ?string) []SharedText {if text:=value{return [shared_text(text.clone())]};return []SharedText{}}
fn text_values_equal(a &[]SharedText,b &[]SharedText) bool {if a.len != b.len{return false};return a.len==0 || a[0].str()==b[0].str()}

pub struct Anchor {
pub:
 buffer_id u64
 offset u64
 timestamp u64
 bias int
 valid bool = true
}
pub struct AnchorRange {
pub:
 start Anchor
 end Anchor
}
pub enum BreakpointState {enabled disabled}
pub fn (state BreakpointState) is_enabled() bool {return state==.enabled}
pub fn (state BreakpointState) is_disabled() bool {return state==.disabled}
pub fn (state BreakpointState) to_int() int {return if state==.enabled {0}else{1}}

pub struct Breakpoint implements IClone {
pub mut:
 message []SharedText
 /// How many times do we hit the breakpoint until we actually stop at it e.g. (2 = 2 times of the breakpoint action)
 hit_condition []SharedText
 condition []SharedText
 state BreakpointState
}
pub fn new_standard() Breakpoint {return Breakpoint{state:.enabled}}
pub fn new_log(message &string) Breakpoint {return Breakpoint{state:.enabled,message:[shared_text(message.clone())]}}
pub fn (bp &Breakpoint) is_enabled() bool {return bp.state.is_enabled()}
pub fn (bp &Breakpoint) is_disabled() bool {return bp.state.is_disabled()}
pub fn (bp &Breakpoint) equals(other &Breakpoint) bool {
 return bp.state==other.state && text_values_equal(&bp.message,&other.message) && text_values_equal(&bp.condition,&other.condition) && text_values_equal(&bp.hit_condition,&other.hit_condition)
}
pub struct BreakpointWithPosition implements IClone {
pub mut:
 position Anchor
 bp Breakpoint
}
pub fn (bp &BreakpointWithPosition) equals(other &BreakpointWithPosition) bool {return bp.position==other.position && bp.bp.equals(&other.bp)}
/// A breakpoint with per-session data about it's state (as seen by the Debug Adapter).
pub struct StatefulBreakpoint implements IClone {
pub mut:
 bp BreakpointWithPosition
 session_state map[u64]BreakpointSessionState
}
pub fn new_stateful_breakpoint(bp BreakpointWithPosition) StatefulBreakpoint {return StatefulBreakpoint{bp:bp}}
pub fn (bp &'a StatefulBreakpoint) position['a]() &'a Anchor {return &bp.bp.position}
pub struct BreakpointSessionState {
pub mut:
 /// Session-specific identifier for the breakpoint, as assigned by Debug Adapter.
 id u64
 verified bool
}
pub struct BreakpointsInFile implements IClone {
pub:
 path SharedText @[required]
 buffer Entity @[required]
 subscription Entity @[required]
pub mut:
 // TODO: This is.. less than ideal, as it's O(n) and does not return entries in order. We'll have to change TreeMap to support passing in the context for comparisons
 breakpoints []StatefulBreakpoint
}
pub struct RemoteBreakpointStore {
pub:
 client Entity @[required]
 project_id u64
}
pub struct ActiveStackFrame implements IClone {
pub:
 session_id u64
 thread_id u64
 stack_frame_id u64
 path SharedText @[required]
 position Anchor
}
pub fn (frame &ActiveStackFrame) equals(other &ActiveStackFrame) bool {
 return frame.session_id==other.session_id && frame.thread_id==other.thread_id && frame.stack_frame_id==other.stack_frame_id && frame.path.equals(&other.path) && frame.position==other.position
}
pub struct BreakpointStore {
pub:
 buffer_store Entity @[required]
 worktree_store Entity @[required]
mut:
 files []BreakpointsInFile
 downstream []RemoteBreakpointStore
 active_stack_frame []ActiveStackFrame
 active_pane ?u64
 // E.g ssh
 remote []RemoteBreakpointStore
}
pub enum EditKind {toggle invert_state edit_log_message edit_condition edit_hit_condition}
pub struct BreakpointEditAction {
pub:
 kind EditKind
 text string
}
pub enum BreakpointUpdatedReason {toggled file_saved}
pub enum EventKind {set_debug_line clear_debug_lines breakpoints_updated breakpoints_cleared}
pub struct Event {
pub:
 kind EventKind
 paths []SharedText
 reason BreakpointUpdatedReason
}
pub enum BufferEventKind {saved file_handle_changed other}
pub struct BufferHandler {
pub:
 buffer_id u64
}
pub struct ProtoBreakpoint implements IClone {
pub:
 position ?Anchor
 message ?string
 condition ?string
 hit_condition ?string
 state int
 session_state map[u64]BreakpointSessionState
}
pub struct BreakpointsForFile {
pub:
 project_id u64
 path string
 breakpoints []ProtoBreakpoint
}
pub struct ToggleBreakpoint {
pub:
 project_id u64
 path string
 breakpoint []ProtoBreakpoint
}
/// Breakpoint for location within source code.
pub struct SourceBreakpoint implements IClone {
pub:
 row u32
 path SharedText @[required]
 message []SharedText
 condition []SharedText
 hit_condition []SharedText
 state BreakpointState
}
pub struct DapSourceBreakpoint {
pub:
 line u64
 column ?u64
 condition ?string
 hit_condition ?string
 log_message ?string
 mode ?string
}
pub fn source_to_dap(bp SourceBreakpoint) DapSourceBreakpoint {
 return DapSourceBreakpoint{line:u64(bp.row)+1,condition:text_option(&bp.condition),hit_condition:text_option(&bp.hit_condition),log_message:text_option(&bp.message)}
}
pub struct PositionState {
pub:
 bp BreakpointWithPosition
 state BreakpointSessionState
}
pub struct BreakpointAtRow {
pub:
 buffer Entity @[required]
 bp BreakpointWithPosition
}
pub struct SourceFile implements IClone {
pub:
 path SharedText @[required]
 breakpoints []SourceBreakpoint
}
pub struct BreakpointFile {
pub:
 path SharedText @[required]
 breakpoints []BreakpointWithPosition
}
pub struct BorrowedBreakpoint['a] {
pub:
 bp &'a BreakpointWithPosition
 session_state ?BreakpointSessionState
}
pub struct ActiveBorrow['a] {pub: value &'a ActiveStackFrame}
pub enum RestorePhase {worktree buffer ready done}
pub struct WorktreeResult {
pub:
 worktree Entity @[required]
 relative_path string
}
pub struct RestoreTask {
mut:
 worktree_store WeakEntity @[required]
 buffer_store WeakEntity @[required]
 files []SourceFile
 next int
 phase RestorePhase
 request []Entity
 resolved []WorktreeResult
 result []BreakpointsInFile
 remote bool
}
pub struct ReceiveTask {
mut:
 request []Entity
 path string
 breakpoints []ProtoBreakpoint
 completed bool
}

// Missing sibling-module bindings. Snapshot operations receive a retained Buffer
// owner. Async requests are owned and cancelled when their handles are dropped.
pub interface Host {
mut:
 register_toggle_handler()
 register_breakpoints_handler()
 subscribe_buffer(buffer &Entity, handler BufferHandler) Entity
 buffer_path(buffer &Entity) ?string
 file_deleted(buffer_id u64) bool
 resolve_project_path(store &Entity,path &string) ?string
 existing_buffer(store &Entity,path &string) ?Entity
 begin_open_buffer(store &Entity,path string) Entity
 poll_buffer(request &Entity) ![]Entity
 begin_open_in_worktree(store &Entity,worktree &Entity,path string) Entity
 begin_worktree(store &Entity,path &string) Entity
 poll_worktree(request &Entity) ![]WorktreeResult
 can_resolve(buffer &Entity,anchor Anchor) bool
 compare_anchors(buffer &Entity,a Anchor,b Anchor) int
 row_for_anchor(buffer &Entity,anchor Anchor) u32
 anchor_for_row(buffer &Entity,row u32,clip bool) Anchor
 max_row(buffer &Entity) u32
 emit(event Event)
 notify()
 send_breakpoints(client &Entity,message BreakpointsForFile) !
 request_toggle(client &Entity,message ToggleBreakpoint)
 log_error(message string)
}
