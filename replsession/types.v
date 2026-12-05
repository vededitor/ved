// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/repl/src/session.rs.
module replsession

import sync.arc
import json2

pub struct NativeLease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct Entity implements IClone {
mut:
	owner arc.Arc[NativeLease] @[required]
}

pub fn entity(id u64, release fn (u64)) Entity {
	return Entity{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (value &Entity) clone() Entity { return Entity{ owner: value.owner.clone() } }

pub fn (value &Entity) id() u64 { return value.owner.get().id }

pub fn (mut value Entity) release() { value.owner.drop() }

pub fn (value &Entity) downgrade() WeakEntity {
	return WeakEntity{ id: value.id(), owner: value.owner.downgrade() }
}

pub struct WeakEntity implements IClone {
pub:
	id u64
mut:
	owner arc.Weak[NativeLease] @[required]
}

pub fn (value &WeakEntity) clone() WeakEntity {
	return WeakEntity{ id: value.id, owner: value.owner.clone() }
}

pub fn (value &WeakEntity) upgrade() ?Entity {
	return Entity{ owner: value.owner.upgrade() or { return none } }
}

/// Marker types
pub struct ReplExecutedRange {}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct Anchor implements Copy {
pub:
	id u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct BufferSnapshot {
pub:
	native    Entity @[required]
	max_point Point
}

pub struct TextEdit {
pub:
	start Point
	end   Point
	text  string
}

pub enum BufferEvent {
	edited
	other
}

pub struct BufferEventHandler {}

pub fn (_ BufferEventHandler) handle(mut session Session, buffer Entity, event BufferEvent) {
	session.on_buffer_event(buffer, event)
}

pub struct Inlay {
pub:
	id       u64
	position Anchor
	text     string
}

pub struct ResultInlay implements Copy {
pub:
	id           u64
	code_range   AnchorRange
	original_len u64
}

pub enum KernelSpecificationKind {
	jupyter
	python_env
	jupyter_server
	ssh_remote
	wsl_remote
}

pub struct KernelSpecification implements IClone {
pub:
	kind     KernelSpecificationKind
	name     string
	language string
	native   []Entity
}

pub enum LaunchKind {
	native
	remote
	ssh
	wsl
}

pub struct LaunchRequest {
pub:
	kind              LaunchKind
	specification     KernelSpecification
	editor_id         u64
	working_directory string
	fs                []Entity
	project           []Entity
	session           Entity @[required]
}

pub enum ExecutionState {
	idle
	busy
	unknown
	starting
	restarting
	terminating
	auto_restarting
	dead
	other
}

pub struct KernelInfo implements IClone {
pub:
	language_name string
	data          map[string]json2.Any
}

pub struct RunningKernel {
pub:
	native     Entity @[required]
	request_tx Entity @[required]
	stdin_tx   Entity @[required]
pub mut:
	state ExecutionState
	info  []KernelInfo
}

pub enum KernelKind {
	starting
	running
	errored
	shutting_down
	shutdown
	restarting
}

pub struct Kernel {
pub mut:
	kind     KernelKind
	running  []RunningKernel
	starting []SharedStart
	error    string
}

pub struct KernelPoll {
pub:
	ready bool
pub mut:
	values []RunningKernel
}

pub enum ExecutionStatusKind {
	finished
	restarting
	queued
	connecting
	kernel_errored
	shutting_down
	shutdown
	executing
}

pub struct ExecutionStatus implements IClone {
pub:
	kind    ExecutionStatusKind
	message string
}

pub enum MessageKind {
	execute_request
	input_reply
	interrupt_request
	shutdown_request
	kernel_info_request
	status
	kernel_info_reply
	update_display_data
	input_request
	other
}

pub struct MessageContent implements IClone {
pub:
	kind            MessageKind
	code            string
	allow_stdin     bool
	restart         bool
	input_value     string
	reply_ok        bool
	execution_state ExecutionState
	kernel_info     []KernelInfo
	display_id      ?string
	data            map[string]json2.Any
}

pub struct Message implements IClone {
pub:
	id        string
	parent_id ?string
	content   MessageContent
}

pub enum ExecutionEventKind {
	finished_empty
	finished_small
	input_reply
}

pub struct ExecutionEvent {
pub:
	kind   ExecutionEventKind
	text   string
	parent []Message
}

pub struct ExecutionSubscription {
pub:
	kind       ExecutionEventKind
	message_id string
}

pub fn (handler &ExecutionSubscription) handle(mut session Session, event &ExecutionEvent) {
	if handler.kind != event.kind { return }
	match event.kind {
		.finished_empty { session.replace_block_with_inlay(handler.message_id, '✓') }
		.finished_small { session.replace_block_with_inlay(handler.message_id, event.text) }
		.input_reply {
			if event.parent.len > 0 {
				session.send_stdin_reply(event.text.clone(), &event.parent[0])
			}
		}
	}
}

pub struct EditorBlock implements IClone {
pub:
	code_range          AnchorRange
	invalidation_anchor Anchor
	block_id            u64
	execution_view      Entity @[required]
}

pub struct BlockId implements Copy {
pub:
	custom bool
	id     u64
}

pub struct CloseBlockAction {
	api        NativeApi
	session    WeakEntity @[required]
	editor     WeakEntity @[required]
	message_id string
	code_range AnchorRange
}

pub struct OutputRenderer implements IClone {
	state arc.Arc[OutputRendererState] @[required]
}

struct OutputRendererState {
	execution_view Entity                    @[required]
	on_close       arc.Arc[CloseBlockAction] @[required]
}

pub struct BlockProperties implements IClone {
pub:
	below    Anchor
	height   ?int
	sticky   bool
	renderer OutputRenderer @[required]
	priority int
}

pub struct BlockContext {
pub:
	block_id                BlockId
	text_line_height        f32
	gutter_width            f32
	right_margin            f32
	output_max_height_lines int
	border_color            string
	background_color        string
}

pub struct CloseButton {
pub:
	id          string
	tooltip     string
	icon        string
	icon_size   string
	icon_color  string
	button_size string
	shape       string
	absolute    bool
	horizontal  bool
	centered    bool
	flex_none   bool
	top         f32
	right       f32
	width       f32
	height      f32
	block_id    BlockId
	action      arc.Arc[CloseBlockAction] @[required]
}

pub fn (button &CloseButton) click() {
	if button.block_id.custom { button.action.get().run(button.block_id.id) }
}

pub struct OutputElement {
pub:
	id                        BlockId
	block_mouse_except_scroll bool
	flex                      bool
	items_start               bool
	min_height                f32
	full_width                bool
	border_y                  int
	border_color              string
	background_color          string
	gutter_relative           bool
	gutter_width              f32
	gutter_height             f32
	close_button              CloseButton @[required]
	scroll_id                 string
	scroll_flex               int
	overflow_x_hidden         bool
	padding_y                 f32
	margin_right              f32
	padding_right_units       int
	max_height                ?f32
	overflow_y_scroll         bool
	execution_view            Entity @[required]
}

pub enum StatusColor {
	success
	modified
	disabled
	error
}

pub enum SessionButtonKind {
	interrupt
	shutdown
}

pub struct SessionButton {
pub:
	id       string
	label    string
	subtle   bool
	disabled bool
	kind     SessionButtonKind
	session  WeakEntity @[required]
	api      NativeApi
}

pub fn (button &SessionButton) click() {
	if button.disabled { return }
	button.api.update_session(&button.session, SessionUpdate{
		kind: if button.kind == .interrupt {
			.interrupt
		} else {
			.shutdown
		}
	})
}

pub struct SessionElement {
pub:
	specification KernelSpecification
	status_color  StatusColor
	name          string
	status_text   ?string
	shutdown      SessionButton @[required]
	interrupt     []SessionButton
}

pub struct Session {
	api      NativeApi
	fs       Entity     @[required]
	identity WeakEntity @[required]
	editor   WeakEntity @[required]
pub mut:
	kernel_state         Kernel
	kernel_specification KernelSpecification
	blocks               map[string]EditorBlock
	result_inlays        map[string]ResultInlay
	next_inlay_id        u64
	subscriptions        []Entity
}

pub enum SessionUpdateKind {
	started
	launch_failed
	send_message
	close_block
	finish_shutdown
	restart_after_shutdown
	interrupt
	shutdown
}

pub struct SessionUpdate {
pub mut:
	kind       SessionUpdateKind
	kernels    []RunningKernel
	message    []Message
	error      string
	message_id string
}

struct StartValue {
mut:
	complete bool
}

pub struct StartState {
mut:
	value shared StartValue
}

pub struct SharedStart implements IClone {
pub:
	state arc.Arc[StartState] @[required]
	task  Entity              @[required]
}

pub fn (value &SharedStart) clone() SharedStart {
	return SharedStart{ state: value.state.clone(), task: value.task.clone() }
}

pub fn (value &SharedStart) ready() bool {
	state := value.state.get()
	rlock state.value {
		return state.value.complete
	}
}

pub struct KernelStartTask {
	api     NativeApi
	session WeakEntity          @[required]
	state   arc.Arc[StartState] @[required]
mut:
	request       []Entity
	initial_error []string
	complete      bool
}

pub struct QueuedExecutionTask {
	api      NativeApi
	session  WeakEntity  @[required]
	starting SharedStart @[required]
mut:
	messages []Message
	complete bool
}

pub enum LifecyclePhase {
	send_request
	wait_initial_timer
	wait_forced
	wait_final_timer
	complete
}

pub struct LifecycleTask {
	api        NativeApi
	session    WeakEntity @[required]
	request_tx Entity     @[required]
	restart    bool
mut:
	forced []Entity
	timer  []Entity
	phase  LifecyclePhase
}

pub fn (renderer &OutputRenderer) clone() OutputRenderer {
	return OutputRenderer{ state: renderer.state.clone() }
}

pub struct NativeBorrow['a] implements Owned, Drop {
	source &'a Entity
mut:
	slots []&'a NativeLease
}

pub fn (owner &'a Entity) native['a]() NativeBorrow['a] {
	return NativeBorrow{ source: owner, slots: [owner.owner.get()] }
}

pub fn (view &NativeBorrow['a]) value['a]() &'a NativeLease { return view.slots[0] }

fn (mut view NativeBorrow['a]) drop['a]() { view.slots = []&'a NativeLease{} }
