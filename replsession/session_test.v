module replsession

import sync.arc
import json2

struct LaunchRecord {
	kind          LaunchKind
	spec          KernelSpecificationKind
	editor        u64
	directory     string
	fs_count      int
	project_count int
}

struct BlockRecord {
	id       u64
	below    Anchor
	height   ?int
	sticky   bool
	priority int
}

struct InlayChange {
	removed  []u64
	inserted []Inlay
}

struct AnchorRecord {
	after    bool
	point    Point
	snapshot u64
}

struct ViewEvent {
	view u64
	kind string
	text string
}

struct StoredStart {
	id   u64
	task KernelStartTask
}

struct MockState {
mut:
	next_id             u64 = 100
	message_counter     int
	snapshots           u64
	max_point           Point = Point{ row: 0, column: 4 }
	points              map[u64]Point
	offsets             map[u64]u64
	invalid             map[u64]bool
	edits               []TextEdit
	anchors             []AnchorRecord
	blocks              []BlockRecord
	renderers           map[u64]OutputRenderer
	removed_blocks      [][]u64
	inlays              []InlayChange
	highlights          []AnchorRange
	removed_highlights  [][]AnchorRange
	cleared_highlights  int
	selections          []Anchor
	views               map[u64]ExecutionStatus
	view_events         []ViewEvent
	subscription_events []ExecutionSubscription
	launches            []LaunchRecord
	launch_ready        bool
	launch_error        string
	launch_values       []RunningKernel
	start_tasks         []StoredStart
	queued_tasks        []QueuedExecutionTask
	lifecycle_tasks     []LifecycleTask
	updates             []SessionUpdate
	requests            []Message
	stdin_messages      []Message
	fail_request        bool
	fail_stdin          bool
	forced_ready        bool
	forced_error        string
	forced_polls        int
	timers              []u64
	timer_ready         bool
	telemetry           []string
	notifications       int
	shutdown_events     int
	setup_count         int
	subscribe_count     int
	errors              []string
	debug               []string
	no_workspace        bool
	no_project          bool
	working_directory   ?string = '/work'
	project_root        ?string = '/root/project'
}

struct MockShared {
mut:
	state shared MockState
}

struct Mock implements IClone {
	state    arc.Arc[MockShared] @[required]
	released arc.Atomic[int]     @[required]
}

fn new_mock() Mock { return Mock{ state: arc.new(MockShared{}), released: arc.new_atomic(0) } }

fn (mock &Mock) clone() Mock {
	return Mock{ state: mock.state.clone(), released: mock.released.clone() }
}

fn (mock &Mock) handle() Entity {
	state := mock.state.get()
	mut id := u64(0)
	lock state.state {
		state.state.next_id++
		id = state.state.next_id
	}
	released := mock.released.clone()
	return entity(id, fn [released] (_ u64) { released.add(1) })
}

fn (mock &Mock) running() RunningKernel {
	return RunningKernel{ native: mock.handle(), request_tx: mock.handle(), stdin_tx: mock.handle(), state: .idle }
}

fn kernel_status_value(kernel &Kernel) string {
	return match kernel.kind {
		.starting { 'Starting' }
		.errored { 'Error' }
		.shutdown { 'Shutdown' }
		.shutting_down { 'Shutting Down' }
		.restarting { 'Restarting' }
		.running {
			match kernel.running[0].state {
				.idle { 'Idle' }
				.busy { 'Busy' }
				.starting { 'Starting' }
				.restarting, .auto_restarting { 'Restarting' }
				.terminating { 'Shutting Down' }
				else { 'Error' }
			}
		}
	}
}

fn content_message(mock &Mock, content MessageContent) Message {
	state := mock.state.get()
	mut id := ''
	lock state.state {
		state.state.message_counter++
		id = 'm${state.state.message_counter}'
	}
	return Message{ id: id, content: content }
}

fn record_launch(mock &Mock, request LaunchRequest) {
	record := LaunchRecord{ kind: request.kind, spec: request.specification.kind, editor: request.editor_id, directory: request.working_directory.clone(), fs_count: request.fs.len, project_count: request.project.len }
	state := mock.state.get()
	lock state.state {
		state.state.launches << record
	}
}

fn record_request(mock &Mock, message Message) {
	state := mock.state.get()
	lock state.state {
		state.state.requests << message
	}
}

fn record_stdin(mock &Mock, message Message) {
	state := mock.state.get()
	lock state.state {
		state.state.stdin_messages << message
	}
}

fn store_update(mock &Mock, update SessionUpdate) {
	state := mock.state.get()
	lock state.state {
		state.state.updates << update
	}
}

fn discard_update(update SessionUpdate) {
	assert int(update.kind) >= 0
}

fn cancel_start(mock &Mock, id u64) {
	state := mock.state.get()
	lock state.state {
		mut index := 0
		for index < state.state.start_tasks.len {
			if state.state.start_tasks[index].id == id {
				state.state.start_tasks[index].task.cancel()
				state.state.start_tasks.delete(index)
				break
			}
			index++
		}
	}
}

fn spawn_start_mock(mock &Mock, task KernelStartTask) Entity {
	state := mock.state.get()
	mut id := u64(0)
	lock state.state {
		state.state.next_id++
		id = state.state.next_id
		state.state.start_tasks << StoredStart{ id: id, task: task }
	}
	owner := mock.clone()
	return entity(id, fn [owner] (id u64) {
		cancel_start(&owner, id)
		owner.released.add(1)
	})
}

fn take_start(mock &Mock) KernelStartTask {
	state := mock.state.get()
	lock state.state {
		return state.state.start_tasks.pop().task
	}
}

fn take_queued(mock &Mock) QueuedExecutionTask {
	state := mock.state.get()
	lock state.state {
		return state.state.queued_tasks.pop()
	}
}

fn take_lifecycle(mock &Mock) LifecycleTask {
	state := mock.state.get()
	lock state.state {
		return state.state.lifecycle_tasks.pop()
	}
}

fn apply_updates(mut session Session, mock &Mock) {
	state := mock.state.get()
	for {
		mut updates := []SessionUpdate{}
		lock state.state {
			if state.state.updates.len > 0 { updates << state.state.updates.pop_left() }
		}
		if updates.len == 0 { break }
		updates.pop().apply(mut session)
	}
}

fn empty_session(mock &Mock, editor &Entity, owner &Entity, kind KernelKind) Session {
	return Session{ api: mock_api(mock), fs: mock.handle(), editor: editor.downgrade(), identity: owner.downgrade(), kernel_state: Kernel{ kind: kind }, kernel_specification: KernelSpecification{ kind: .jupyter, name: 'Python', language: 'python' } }
}

fn range_of(a u64, b u64) AnchorRange {
	return AnchorRange{ start: Anchor{ id: a }, end: Anchor{ id: b } }
}

fn add_block(mut session Session, mock &Mock, id string, block_id u64, start u64, end u64, invalid u64) arc.Weak[NativeLease] {
	view := mock.handle()
	weak := view.owner.downgrade()
	session.blocks[id] = EditorBlock{ code_range: range_of(start, end), invalidation_anchor: Anchor{ id: invalid }, block_id: block_id, execution_view: view }
	return weak
}

fn consume_entity(value Entity) {
	assert value.id() > 0
}

fn mock_api(mock &Mock) NativeApi {
	binding_0 := mock.clone()
	binding_1 := mock.clone()
	binding_2 := mock.clone()
	binding_3 := mock.clone()
	binding_4 := mock.clone()
	binding_5 := mock.clone()
	binding_6 := mock.clone()
	binding_7 := mock.clone()
	binding_8 := mock.clone()
	binding_9 := mock.clone()
	binding_10 := mock.clone()
	binding_13 := mock.clone()
	binding_14 := mock.clone()
	binding_15 := mock.clone()
	binding_16 := mock.clone()
	binding_17 := mock.clone()
	binding_18 := mock.clone()
	binding_19 := mock.clone()
	binding_20 := mock.clone()
	binding_21 := mock.clone()
	binding_22 := mock.clone()
	binding_23 := mock.clone()
	binding_24 := mock.clone()
	binding_25 := mock.clone()
	binding_26 := mock.clone()
	binding_27 := mock.clone()
	binding_28 := mock.clone()
	binding_29 := mock.clone()
	binding_30 := mock.clone()
	binding_31 := mock.clone()
	binding_34 := mock.clone()
	binding_35 := mock.clone()
	binding_36 := mock.clone()
	binding_37 := mock.clone()
	binding_38 := mock.clone()
	binding_39 := mock.clone()
	binding_40 := mock.clone()
	binding_41 := mock.clone()
	binding_42 := mock.clone()
	binding_43 := mock.clone()
	binding_44 := mock.clone()
	binding_45 := mock.clone()
	binding_46 := mock.clone()
	binding_53 := mock.clone()
	binding_54 := mock.clone()
	binding_55 := mock.clone()
	binding_56 := mock.clone()
	binding_57 := mock.clone()
	return NativeApi{
		empty_subscription:         fn [binding_0] () Entity { return binding_0.handle() }
		subscribe_buffer:           fn [binding_1] (buffer &Entity, owner &WeakEntity, _ BufferEventHandler) Entity {
			assert buffer.id() > 0 && owner.id > 0
			state := binding_1.state.get()
			lock state.state {
				state.state.subscribe_count++
			}
			return binding_1.handle()
		}
		setup_editor_actions:       fn [binding_2] (editor &Entity, handle WeakEntity) {
			assert editor.id() == handle.id
			state := binding_2.state.get()
			lock state.state {
				state.state.setup_count++
			}
		}
		editor_workspace:           fn [binding_3] (_ &Entity) ?Entity {
			state := binding_3.state.get()
			rlock state.state {
				if state.state.no_workspace { return none }
			}
			return binding_3.handle()
		}
		editor_buffer:              fn [binding_4] (_ &Entity) Entity { return binding_4.handle() }
		buffer_snapshot:            fn [binding_5] (_ &Entity) BufferSnapshot {
			native := binding_5.handle()
			state := binding_5.state.get()
			mut maximum := Point{}
			lock state.state {
				state.state.snapshots++
				maximum = state.state.max_point
			}
			return BufferSnapshot{ native: native, max_point: maximum }
		}
		anchor_to_point:            fn [binding_6] (anchor Anchor, _ &BufferSnapshot) Point {
			state := binding_6.state.get()
			rlock state.state {
				return state.state.points[anchor.id] or { Point{ row: 0, column: u32(anchor.id) } }
			}
		}
		anchor_to_offset:           fn [binding_7] (anchor Anchor, _ &BufferSnapshot) u64 {
			state := binding_7.state.get()
			rlock state.state {
				return state.state.offsets[anchor.id] or { anchor.id }
			}
		}
		anchor_valid:               fn [binding_8] (anchor Anchor, _ &BufferSnapshot) bool {
			state := binding_8.state.get()
			rlock state.state {
				return !(state.state.invalid[anchor.id] or { false })
			}
		}
		anchor_before:              fn [binding_9] (_ &BufferSnapshot, point Point) Anchor {
			state := binding_9.state.get()
			lock state.state {
				state.state.anchors << AnchorRecord{ point: point, snapshot: state.state.snapshots }
			}
			return Anchor{ id: u64(point.row) * 1000 + u64(point.column) + 1 }
		}
		anchor_after:               fn [binding_10] (_ &BufferSnapshot, point Point) Anchor {
			state := binding_10.state.get()
			lock state.state {
				state.state.anchors << AnchorRecord{ after: true, point: point, snapshot: state.state.snapshots }
			}
			return Anchor{ id: 500000 + u64(point.row) * 1000 + u64(point.column) }
		}
		range_overlaps:             fn (first AnchorRange, second AnchorRange, _ &BufferSnapshot) bool {
			return first.start.id < second.end.id && second.start.id < first.end.id
		}
		range_includes:             fn (range AnchorRange, position Anchor, _ &BufferSnapshot) bool {
			return range.start.id <= position.id && range.end.id >= position.id
		}
		edit_buffer:                fn [binding_13] (_ &Entity, edit TextEdit) {
			state := binding_13.state.get()
			lock state.state {
				state.state.edits << edit
				state.state.max_point = Point{ row: state.state.max_point.row + 1, column: 0 }
			}
		}
		insert_block:               fn [binding_14] (_ &Entity, block BlockProperties) u64 {
			state := binding_14.state.get()
			mut id := u64(0)
			lock state.state {
				state.state.next_id++
				id = state.state.next_id
				state.state.blocks << BlockRecord{ id: id, below: block.below, height: block.height, sticky: block.sticky, priority: block.priority }
				state.state.renderers[id] = block.renderer
			}
			return id
		}
		remove_blocks:              fn [binding_15] (_ &Entity, ids []u64) {
			state := binding_15.state.get()
			lock state.state {
				for id in ids { state.state.renderers.delete(id) }
				state.state.removed_blocks << ids
			}
		}
		splice_inlays:              fn [binding_16] (_ &Entity, remove []u64, insert []Inlay) {
			state := binding_16.state.get()
			lock state.state {
				state.state.inlays << InlayChange{ removed: remove, inserted: insert }
			}
		}
		insert_gutter_highlight:    fn [binding_17] (_ &Entity, range AnchorRange) {
			state := binding_17.state.get()
			lock state.state {
				state.state.highlights << range
			}
		}
		remove_gutter_highlights:   fn [binding_18] (_ &Entity, ranges []AnchorRange) {
			state := binding_18.state.get()
			lock state.state {
				state.state.removed_highlights << ranges
			}
		}
		clear_gutter_highlights:    fn [binding_19] (_ &Entity) {
			state := binding_19.state.get()
			lock state.state {
				state.state.cleared_highlights++
			}
		}
		move_selection:             fn [binding_20] (_ &Entity, position Anchor, relative f32) {
			assert relative == 8.0
			state := binding_20.state.get()
			lock state.state {
				state.state.selections << position
			}
		}
		new_execution_view:         fn [binding_21] (status ExecutionStatus, workspace WeakEntity) Entity {
			assert workspace.id > 0
			view := binding_21.handle()
			state := binding_21.state.get()
			lock state.state {
				state.state.views[view.id()] = status
			}
			return view
		}
		execution_status:           fn [binding_22] (view &Entity) ExecutionStatus {
			state := binding_22.state.get()
			rlock state.state {
				return state.state.views[view.id()] or { ExecutionStatus{ kind: .queued } }
			}
		}
		set_execution_status:       fn [binding_23] (view &Entity, status ExecutionStatus) {
			state := binding_23.state.get()
			lock state.state {
				state.state.views[view.id()] = status
			}
		}
		notify_execution:           fn [binding_24] (view &Entity) {
			state := binding_24.state.get()
			lock state.state {
				state.state.view_events << ViewEvent{ view: view.id(), kind: 'notify' }
			}
		}
		handle_input_request:       fn [binding_25] (view &Entity, message &Message) {
			state := binding_25.state.get()
			lock state.state {
				state.state.view_events << ViewEvent{ view: view.id(), kind: 'input', text: message.id.clone() }
			}
		}
		push_message:               fn [binding_26] (view &Entity, content &MessageContent) {
			state := binding_26.state.get()
			lock state.state {
				state.state.view_events << ViewEvent{ view: view.id(), kind: 'push', text: int(content.kind).str() }
			}
		}
		update_display_data:        fn [binding_27] (view &Entity, _ &map[string]json2.Any, id string) {
			state := binding_27.state.get()
			lock state.state {
				state.state.view_events << ViewEvent{ view: view.id(), kind: 'display', text: id }
			}
		}
		subscribe_execution:        fn [binding_28] (_ &Entity, _ &WeakEntity, handler ExecutionSubscription) Entity {
			state := binding_28.state.get()
			lock state.state {
				state.state.subscription_events << handler
			}
			return binding_28.handle()
		}
		editor_project:             fn [binding_29] (_ &Entity) ?Entity {
			state := binding_29.state.get()
			rlock state.state {
				if state.state.no_project { return none }
			}
			return binding_29.handle()
		}
		project_first_root:         fn [binding_30] (_ &Entity) ?string {
			state := binding_30.state.get()
			rlock state.state {
				return state.state.project_root
			}
		}
		editor_working_directory:   fn [binding_31] (_ &Entity) ?string {
			state := binding_31.state.get()
			rlock state.state {
				return state.state.working_directory
			}
		}
		temporary_directory:        fn () string { return '/temporary' }
		python_env_local_spec:      fn (specification &KernelSpecification) KernelSpecification {
			return KernelSpecification{ kind: .jupyter, name: specification.name.clone(), language: specification.language.clone() }
		}
		begin_kernel_launch:        fn [binding_34] (request LaunchRequest) !Entity {
			record_launch(&binding_34, request)
			return binding_34.handle()
		}
		poll_kernel_launch:         fn [binding_35] (_ &Entity) !KernelPoll {
			state := binding_35.state.get()
			lock state.state {
				if state.state.launch_error.len > 0 { return error(state.state.launch_error) }
				if !state.state.launch_ready { return KernelPoll{} }
				return KernelPoll{ ready: true, values: [state.state.launch_values.pop()] }
			}
		}
		spawn_start:                fn [binding_36] (task KernelStartTask) Entity {
			return spawn_start_mock(&binding_36, task)
		}
		detach_execution:           fn [binding_37] (task QueuedExecutionTask) {
			state := binding_37.state.get()
			lock state.state {
				state.state.queued_tasks << task
			}
		}
		force_shutdown:             fn [binding_38] (mut _ RunningKernel) Entity {
			return binding_38.handle()
		}
		poll_forced_shutdown:       fn [binding_39] (_ &Entity) !bool {
			state := binding_39.state.get()
			lock state.state {
				state.state.forced_polls++
				if state.state.forced_error.len > 0 { return error(state.state.forced_error) }
				return state.state.forced_ready
			}
		}
		begin_timer:                fn [binding_40] (milliseconds u64) Entity {
			state := binding_40.state.get()
			lock state.state {
				state.state.timers << milliseconds
			}
			return binding_40.handle()
		}
		poll_timer:                 fn [binding_41] (_ &Entity) bool {
			state := binding_41.state.get()
			rlock state.state {
				return state.state.timer_ready
			}
		}
		detach_lifecycle:           fn [binding_42] (task LifecycleTask) {
			state := binding_42.state.get()
			lock state.state {
				state.state.lifecycle_tasks << task
			}
		}
		update_session:             fn [binding_43] (owner &WeakEntity, update SessionUpdate) bool {
			mut live := owner.upgrade() or {
				discard_update(update)
				return false
			}
			defer { live.release() }
			store_update(&binding_43, update)
			return true
		}
		send_request:               fn [binding_44] (_ &Entity, message Message) ! {
			record_request(&binding_44, message)
			state := binding_44.state.get()
			rlock state.state {
				if state.state.fail_request { return error('request full') }
			}
		}
		send_stdin:                 fn [binding_45] (_ &Entity, message Message) ! {
			record_stdin(&binding_45, message)
			state := binding_45.state.get()
			rlock state.state {
				if state.state.fail_stdin { return error('stdin full') }
			}
		}
		new_message:                fn [binding_46] (content MessageContent) Message {
			return content_message(&binding_46, content)
		}
		new_child_message:          fn (content MessageContent, parent &Message) Message {
			return Message{ id: 'child', parent_id: parent.id.clone(), content: content }
		}
		kernel_info:                fn (kernel &RunningKernel) ?KernelInfo {
			if kernel.info.len == 0 { return none }
			return kernel.info[0].clone()
		}
		kernel_execution_state:     fn (kernel &RunningKernel) ExecutionState {
			return kernel.state
		}
		set_kernel_execution_state: fn (mut kernel RunningKernel, value ExecutionState) {
			kernel.state = value
		}
		set_kernel_info:            fn (mut kernel RunningKernel, info &KernelInfo) {
			kernel.info = [info.clone()]
		}
		kernel_status:              fn (kernel &Kernel) string {
			return kernel_status_value(kernel)
		}
		telemetry:                  fn [binding_53] (language string, status string, id string) {
			state := binding_53.state.get()
			lock state.state {
				state.state.telemetry << language + ':' + status + ':' + id
			}
		}
		emit_shutdown:              fn [binding_54] (_ &WeakEntity, editor WeakEntity) {
			assert editor.id > 0
			state := binding_54.state.get()
			lock state.state {
				state.state.shutdown_events++
			}
		}
		notify:                     fn [binding_55] (_ &WeakEntity) {
			state := binding_55.state.get()
			lock state.state {
				state.state.notifications++
			}
		}
		log_error:                  fn [binding_56] (message string) {
			state := binding_56.state.get()
			lock state.state {
				state.state.errors << message
			}
		}
		log_debug:                  fn [binding_57] (message string) {
			state := binding_57.state.get()
			lock state.state {
				state.state.debug << message
			}
		}
	}
}

fn block_closer(mock &Mock, editor &Entity, owner &Entity, id string, range AnchorRange) arc.Arc[CloseBlockAction] {
	return arc.new(CloseBlockAction{ api: mock_api(mock), session: owner.downgrade(), editor: editor.downgrade(), message_id: id, code_range: range })
}

fn test_editor_block_reanchors_after_appended_newline_and_reports_missing_entities() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	api := mock_api(&mock)
	block := new_editor_block(editor.downgrade(), range_of(0, 4), ExecutionStatus{ kind: .queued }, block_closer(&mock, &editor, &owner, 'm', range_of(0, 4)), &api) or { panic(err) }
	assert block.invalidation_anchor.id == 1001
	assert mock.released.load() == 4
	state := mock.state.get()
	rlock state.state {
		assert state.state.edits.len == 1 && state.state.edits[0].text == '\n'
		assert state.state.edits[0].start == Point{ row: 0, column: 4 } && state.state.edits[0].end == state.state.edits[0].start
		assert state.state.anchors.len == 2 && state.state.anchors[0].snapshot == 2 && state.state.anchors[1].snapshot == 2
		assert state.state.blocks[0].below.id == 5 && state.state.blocks[0].height or { 0 } == 1 && state.state.blocks[0].sticky && state.state.blocks[0].priority == 0
	}
	lock state.state {
		state.state.no_workspace = true
	}
	_ := new_editor_block(editor.downgrade(), range_of(0, 4), ExecutionStatus{}, block_closer(&mock, &editor, &owner, 'bad', range_of(0, 4)), &api) or {
		assert err.msg() == 'workspace dropped'
		return
	}
	assert false
}

fn test_output_renderer_geometry_scroll_limit_and_custom_close_button() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .shutdown)
	add_block(mut session, &mock, 'm', 42, 0, 4, 8)
	renderer := create_output_area_renderer(mock.handle(), block_closer(&mock, &editor, &owner, 'm', range_of(0, 4)))
	context := BlockContext{ block_id: BlockId{ custom: true, id: 42 }, text_line_height: 20, gutter_width: 60, right_margin: 7, output_max_height_lines: 4, border_color: 'border', background_color: 'background' }
	element := renderer.render(&context)
	assert element.block_mouse_except_scroll && element.flex && element.items_start && element.full_width
	assert element.min_height == 20 && element.border_y == 1 && element.gutter_width == 60 && element.gutter_height == 40
	assert element.padding_y == 10 && element.margin_right == 7 && element.padding_right_units == 2 && element.max_height or { 0 } == 80 && element.overflow_y_scroll
	assert element.close_button.top == 10 && element.close_button.right == 18 && element.close_button.width == 20 && element.close_button.height == 20
	assert element.close_button.tooltip == 'Close output area' && element.close_button.shape == 'Square' && element.close_button.icon_color == 'Muted'
	element.close_button.click()
	apply_updates(mut session, &mock)
	assert 'm' !in session.blocks
	unlimited := renderer.render(&BlockContext{ block_id: BlockId{ custom: false, id: 1 }, text_line_height: 18, output_max_height_lines: 0 })
	assert unlimited.max_height == none && !unlimited.overflow_y_scroll
	unlimited.close_button.click()
	state := mock.state.get()
	rlock state.state {
		assert state.state.removed_blocks == [[u64(42)]] && state.state.removed_highlights == [[range_of(0, 4)]]
	}
}

fn create_and_drop_for_spec(mock &Mock, editor &Entity, owner &Entity, kind KernelSpecificationKind) {
	session := new_session(editor.downgrade(), mock.handle(), KernelSpecification{ kind: kind, name: 'kernel', language: 'lang' }, owner, mock_api(mock))
	assert session.kernel_state.kind == .starting && session.subscriptions.len == 1
}

fn test_new_session_starts_all_kernel_kinds_with_correct_directory_and_resources() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	for kind in [KernelSpecificationKind.jupyter, .python_env, .jupyter_server, .ssh_remote,
		.wsl_remote] {
		create_and_drop_for_spec(&mock, &editor, &owner, kind)
	}
	state := mock.state.get()
	rlock state.state {
		assert state.state.setup_count == 5 && state.state.subscribe_count == 5 && state.state.launches.len == 5
		assert state.state.launches[0].kind == .native && state.state.launches[0].directory == '/work' && state.state.launches[0].fs_count == 1
		assert state.state.launches[1].spec == .jupyter
		assert state.state.launches[2].kind == .remote && state.state.launches[2].fs_count == 0
		assert state.state.launches[3].kind == .ssh && state.state.launches[3].directory == '/root/project' && state.state.launches[3].project_count == 1
		assert state.state.launches[4].kind == .wsl && state.state.launches[4].directory == '/root/project' && state.state.launches[4].fs_count == 1
		assert state.state.telemetry.len == 10
		assert state.state.start_tasks.len == 0
	}
}

fn test_successful_editor_upgrades_release_when_calls_finish() {
	mock := new_mock()
	editor := mock.handle()
	weak := editor.downgrade()
	owner := mock.handle()
	mut session := new_session(editor.downgrade(), mock.handle(), KernelSpecification{}, &owner, mock_api(&mock))
	session.execute('', range_of(0, 4), none, false)
	session.clear_outputs()
	session.clear_output_at_position(Anchor{})
	consume_entity(editor)
	assert weak.upgrade() == none
	session.execute('ignored', range_of(0, 4), none, false)
	assert session.blocks.len == 0
}

fn test_ssh_missing_project_is_an_async_launch_failure_with_temp_fallback() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	state := mock.state.get()
	lock state.state {
		state.state.no_project = true
	}
	mut session := new_session(editor.downgrade(), mock.handle(), KernelSpecification{ kind: .ssh_remote }, &owner, mock_api(&mock))
	assert session.kernel_state.kind == .starting
	mut start := take_start(&mock)
	assert start.poll()
	apply_updates(mut session, &mock)
	assert session.kernel_state.kind == .errored && session.kernel_state.error == 'No project associated with editor'
	rlock state.state {
		assert state.state.launches.len == 0
	}
	lock state.state {
		state.state.no_project = false
		state.state.project_root = none
	}
	session.start_kernel()
	rlock state.state {
		assert state.state.launches[0].directory == '/temporary'
	}
}

fn test_startup_waits_then_runs_queued_execution_after_kernel_info_request() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := new_session(editor.downgrade(), mock.handle(), KernelSpecification{ language: 'python' }, &owner, mock_api(&mock))
	session.execute('1+1', range_of(0, 4), Anchor{ id: 999 }, true)
	state := mock.state.get()
	rlock state.state {
		assert state.state.requests.len == 0 && state.state.selections == [Anchor{ id: 999 }] && state.state.subscription_events.len == 3
	}
	mut queued := take_queued(&mock)
	assert !queued.poll()
	mut start := take_start(&mock)
	request_weak := start.request[0].downgrade()
	assert !start.poll()
	running := mock.running()
	lock state.state {
		state.state.launch_values << running
		state.state.launch_ready = true
	}
	assert start.poll()
	assert request_weak.upgrade() == none
	apply_updates(mut session, &mock)
	assert session.kernel_state.kind == .running
	assert queued.poll()
	apply_updates(mut session, &mock)
	rlock state.state {
		assert state.state.requests.len == 2
		assert state.state.requests[0].content.kind == .kernel_info_request
		assert state.state.requests[1].content.kind == .execute_request && state.state.requests[1].content.code == '1+1' && state.state.requests[1].content.allow_stdin
	}
}

fn test_start_cancel_and_failed_launch_release_native_requests() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := new_session(editor.downgrade(), mock.handle(), KernelSpecification{}, &owner, mock_api(&mock))
	mut canceled := take_start(&mock)
	weak := canceled.request[0].downgrade()
	canceled.cancel()
	assert weak.upgrade() == none
	session.start_kernel()
	mut failed := take_start(&mock)
	failed_weak := failed.request[0].downgrade()
	state := mock.state.get()
	lock state.state {
		state.state.launch_error = 'cannot launch'
	}
	assert failed.poll()
	assert failed_weak.upgrade() == none
	apply_updates(mut session, &mock)
	assert session.kernel_state.kind == .errored && session.kernel_state.error == 'cannot launch'
}

fn test_kernel_error_preserves_finished_views_and_notifies_all_views() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .starting)
	add_block(mut session, &mock, 'good', 1, 0, 4, 8)
	add_block(mut session, &mock, 'pending', 2, 5, 9, 10)
	good := session.blocks['good'].execution_view.id()
	pending := session.blocks['pending'].execution_view.id()
	state := mock.state.get()
	lock state.state {
		state.state.views[good] = ExecutionStatus{ kind: .finished }
		state.state.views[pending] = ExecutionStatus{ kind: .queued }
	}
	session.route_kernel_error('lost kernel')
	rlock state.state {
		assert state.state.views[good].kind == .finished
		assert state.state.views[pending].kind == .kernel_errored && state.state.views[pending].message == 'lost kernel'
		assert state.state.view_events.len == 2
	}
}

fn test_buffer_edit_invalidates_only_bad_block_anchors_and_changed_inlay_lengths() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .shutdown)
	invalid_weak := add_block(mut session, &mock, 'bad', 1, 0, 4, 8)
	add_block(mut session, &mock, 'good', 2, 5, 9, 10)
	session.result_inlays['changed'] = ResultInlay{ id: 3, code_range: range_of(20, 25), original_len: 6 }
	session.result_inlays['same'] = ResultInlay{ id: 4, code_range: range_of(30, 35), original_len: 5 }
	session.result_inlays['saturated'] = ResultInlay{ id: 5, code_range: range_of(50, 40), original_len: 0 }
	state := mock.state.get()
	lock state.state {
		state.state.invalid[8] = true
	}
	session.on_buffer_event(mock.handle(), .other)
	assert session.blocks.len == 2
	session.on_buffer_event(mock.handle(), .edited)
	assert session.blocks.len == 1 && 'good' in session.blocks && session.result_inlays.len == 2 && 'same' in session.result_inlays && 'saturated' in session.result_inlays
	assert invalid_weak.upgrade() == none
	rlock state.state {
		assert state.state.removed_blocks == [[u64(1)]] && state.state.inlays[0].removed == [u64(3)] && state.state.removed_highlights[0].len == 2 && state.state.notifications == 1
	}
}

fn test_execute_removes_overlaps_and_preserves_nonoverlapping_output() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .running)
	session.kernel_state.running = [mock.running()]
	overlap := add_block(mut session, &mock, 'old', 4, 2, 5, 8)
	add_block(mut session, &mock, 'keep', 5, 8, 10, 12)
	session.result_inlays['old-inlay'] = ResultInlay{ id: 6, code_range: range_of(1, 4), original_len: 3 }
	session.execute('x', range_of(0, 6), none, true)
	assert 'old' !in session.blocks && 'keep' in session.blocks && 'm1' in session.blocks && session.result_inlays.len == 0
	assert overlap.upgrade() == none
	state := mock.state.get()
	rlock state.state {
		assert state.state.removed_blocks[0] == [u64(4)] && state.state.inlays[0].removed == [u64(6)]
		assert state.state.removed_highlights[0] == [range_of(1, 4)]
		assert state.state.selections == [session.blocks['m1'].invalidation_anchor]
		assert state.state.requests.len == 1 && state.state.requests[0].content.code == 'x'
	}
}

fn test_execution_finished_events_replace_block_with_inlay_and_do_not_repeat() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .shutdown)
	weak := add_block(mut session, &mock, 'm', 9, 0, 4, 8)
	handler := ExecutionSubscription{ kind: .finished_empty, message_id: 'm' }
	handler.handle(mut session, &ExecutionEvent{ kind: .finished_empty })
	assert session.blocks.len == 0 && session.result_inlays['m'].id == 0 && session.result_inlays['m'].original_len == 4 && session.next_inlay_id == 1
	assert weak.upgrade() == none
	handler.handle(mut session, &ExecutionEvent{ kind: .finished_empty })
	assert session.next_inlay_id == 1
	add_block(mut session, &mock, 'small', 10, 5, 9, 10)
	ExecutionSubscription{ kind: .finished_small, message_id: 'small' }.handle(mut session, &ExecutionEvent{ kind: .finished_small, text: '42' })
	state := mock.state.get()
	rlock state.state {
		assert state.state.inlays[0].inserted[0].text == '    ✓' && state.state.inlays[1].inserted[0].text == '    42'
		assert state.state.anchors[0].after
	}
}

fn test_clear_at_position_and_clear_all_preserve_source_inlay_search_behavior() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .shutdown)
	weak := add_block(mut session, &mock, 'm', 1, 0, 4, 8)
	session.result_inlays['m'] = ResultInlay{ id: 7, code_range: range_of(0, 4), original_len: 4 }
	session.result_inlays['only-inlay'] = ResultInlay{ id: 8, code_range: range_of(10, 14), original_len: 4 }
	session.clear_output_at_position(Anchor{ id: 12 })
	assert session.result_inlays.len == 2
	session.clear_output_at_position(Anchor{ id: 2 })
	assert session.blocks.len == 0 && session.result_inlays.len == 1 && weak.upgrade() == none
	session.clear_outputs()
	assert session.result_inlays.len == 0
	state := mock.state.get()
	rlock state.state {
		assert state.state.inlays[0].removed == [u64(7)] && state.state.inlays[1].removed == [u64(8)] && state.state.cleared_highlights == 1
	}
}

fn test_send_and_stdin_have_distinct_error_handling_and_parent_headers() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .running)
	session.kernel_state.running = [mock.running()]
	state := mock.state.get()
	lock state.state {
		state.state.fail_request = true
		state.state.fail_stdin = true
	}
	session.send(Message{ id: 'request', content: MessageContent{ kind: .other } }) or { panic(err) }
	parent := Message{ id: 'input-parent' }
	ExecutionSubscription{ kind: .input_reply }.handle(mut session, &ExecutionEvent{ kind: .input_reply, text: 'answer', parent: [parent] })
	rlock state.state {
		assert state.state.requests.len == 1 && state.state.stdin_messages[0].parent_id or { '' } == 'input-parent'
		assert state.state.stdin_messages[0].content.input_value == 'answer' && state.state.stdin_messages[0].content.reply_ok
		assert state.state.errors == ['stdin full']
	}
	session.kernel_state = Kernel{ kind: .shutdown }
	session.send(Message{ id: 'discarded' }) or { panic(err) }
	session.send_stdin_reply('none', &Message{})
	rlock state.state {
		assert state.state.requests.len == 1 && state.state.stdin_messages.len == 1
	}
}

fn test_running_shutdown_awaits_forced_shutdown_then_three_second_timer() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .running)
	session.kernel_state.running = [mock.running()]
	add_block(mut session, &mock, 'm', 1, 0, 4, 8)
	session.shutdown()
	assert session.kernel_state.kind == .shutting_down
	mut task := take_lifecycle(&mock)
	forced := task.forced[0].downgrade()
	assert !task.poll()
	state := mock.state.get()
	rlock state.state {
		assert state.state.requests.len == 1 && state.state.requests[0].content.kind == .shutdown_request && !state.state.requests[0].content.restart && state.state.timers.len == 0
	}
	lock state.state {
		state.state.forced_ready = true
	}
	assert !task.poll()
	assert forced.upgrade() == none
	rlock state.state {
		assert state.state.timers == [u64(3000)]
	}
	timer := task.timer[0].downgrade()
	lock state.state {
		state.state.timer_ready = true
	}
	assert task.poll()
	assert timer.upgrade() == none
	apply_updates(mut session, &mock)
	assert session.kernel_state.kind == .shutdown && session.blocks.len == 0
	rlock state.state {
		assert state.state.shutdown_events == 1 && state.state.cleared_highlights == 1
	}
}

fn test_restart_waits_one_second_before_forced_task_and_starts_fresh_kernel() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .running)
	session.kernel_state.running = [mock.running()]
	session.restart()
	assert session.kernel_state.kind == .restarting
	session.restart()
	mut task := take_lifecycle(&mock)
	assert !task.poll()
	state := mock.state.get()
	rlock state.state {
		assert state.state.lifecycle_tasks.len == 0 && state.state.timers == [u64(1000)] && state.state.forced_polls == 0
		assert state.state.requests[0].content.restart && state.state.debug == ['restarting kernel']
	}
	lock state.state {
		state.state.timer_ready = true
	}
	assert !task.poll()
	rlock state.state {
		assert state.state.forced_polls == 1
	}
	lock state.state {
		state.state.forced_error = 'force failed'
	}
	assert task.poll()
	apply_updates(mut session, &mock)
	assert session.kernel_state.kind == .starting
	rlock state.state {
		assert state.state.errors == ['force failed'] && state.state.launches.len == 1 && state.state.cleared_highlights == 1
	}
}

fn test_nonrunning_shutdown_is_immediate_and_restart_clears_outputs() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .errored)
	add_block(mut session, &mock, 'm', 1, 0, 4, 8)
	session.shutdown()
	assert session.kernel_state.kind == .shutdown && session.blocks.len == 1
	session.restart()
	assert session.kernel_state.kind == .starting && session.blocks.len == 0
	state := mock.state.get()
	rlock state.state {
		assert state.state.shutdown_events == 1 && state.state.lifecycle_tasks.len == 0 && state.state.launches.len == 1
	}
}

fn test_lifecycle_cancellation_releases_pending_forced_and_timer_owners() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .running)
	session.kernel_state.running = [mock.running()]
	session.restart()
	mut task := take_lifecycle(&mock)
	assert !task.poll()
	forced := task.forced[0].downgrade()
	timer := task.timer[0].downgrade()
	task.cancel()
	assert forced.upgrade() == none && timer.upgrade() == none && task.poll()
	state := mock.state.get()
	rlock state.state {
		assert state.state.updates.len == 0
	}
}

fn test_routes_require_parent_and_update_display_data_across_all_blocks() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .running)
	session.kernel_state.running = [mock.running()]
	add_block(mut session, &mock, 'a', 1, 0, 4, 8)
	add_block(mut session, &mock, 'b', 2, 5, 9, 10)
	session.route(&Message{ content: MessageContent{ kind: .status, execution_state: .busy } })
	assert session.kernel_state.running[0].state == .idle
	session.route(&Message{ parent_id: 'a', content: MessageContent{ kind: .status, execution_state: .busy } })
	assert session.kernel_state.running[0].state == .busy
	session.route(&Message{ parent_id: 'a', content: MessageContent{ kind: .kernel_info_reply, kernel_info: [KernelInfo{ language_name: 'Julia' }] } })
	assert session.kernel_state.running[0].info[0].language_name == 'Julia'
	session.route(&Message{ id: 'input', parent_id: 'a', content: MessageContent{ kind: .input_request } })
	session.route(&Message{ parent_id: 'a', content: MessageContent{ kind: .update_display_data } })
	session.route(&Message{
		parent_id: 'a'
		content:   MessageContent{
			kind:       .update_display_data
			display_id: 'display-1'
			data:       {
				'x': json2.Any('v')
			}
		}
	})
	state := mock.state.get()
	rlock state.state {
		assert state.state.view_events.len == 5 && state.state.view_events[0].kind == 'push' && state.state.view_events[1].kind == 'push' && state.state.view_events[2].kind == 'input'
		assert state.state.view_events[3].kind == 'display' && state.state.view_events[4].kind == 'display'
		assert state.state.notifications == 2 && state.state.telemetry.len == 1
	}
}

fn test_render_statuses_colors_and_buttons_match_kernel_state() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .running)
	session.kernel_state.running = [mock.running()]
	no_info := session.render()
	assert no_info.status_text == none && no_info.status_color == .success && no_info.interrupt.len == 1
	session.kernel_state.running[0].info = [KernelInfo{ language_name: 'Python' }]
	for execution in [ExecutionState.idle, .busy, .unknown, .starting, .restarting, .terminating,
		.auto_restarting, .dead, .other] {
		session.kernel_state.running[0].state = execution
		element := session.render()
		assert element.status_text or { '' } == '(Python)' && element.name == 'Python'
		expected := if execution == .idle {
			StatusColor.success
		} else if execution in [.terminating, .dead] {
			StatusColor.disabled
		} else {
			StatusColor.modified
		}
		assert element.status_color == expected
	}
	session.kernel_state = Kernel{ kind: .starting }
	assert session.render().status_text or { '' } == '(Starting)'
	session.interrupt()
	session.kernel_state = Kernel{ kind: .errored, error: 'bad' }
	assert session.render().status_text or { '' } == '(Error: bad)' && session.render().status_color == .error
	session.kernel_state = Kernel{ kind: .restarting }
	assert session.render().shutdown.disabled
	session.kernel_state = Kernel{ kind: .shutting_down }
	assert session.render().shutdown.disabled && session.render().status_text or { '' } == '(Shutting Down)'
	session.kernel_state = Kernel{ kind: .shutdown }
	assert !session.render().shutdown.disabled && session.render().status_color == .disabled
	session.kernel_state = Kernel{ kind: .running, running: [mock.running()] }
	button := session.render()
	button.interrupt[0].click()
	apply_updates(mut session, &mock)
	state := mock.state.get()
	rlock state.state {
		assert state.state.requests.len == 1 && state.state.requests[0].content.kind == .interrupt_request
	}
}

fn test_close_handler_still_cleans_editor_after_session_owner_is_dropped() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	action := block_closer(&mock, &editor, &owner, 'm', range_of(0, 4))
	consume_entity(owner)
	action.get().run(43)
	state := mock.state.get()
	rlock state.state {
		assert state.state.updates.len == 0 && state.state.removed_blocks == [[u64(43)]] && state.state.removed_highlights == [[range_of(0, 4)]]
	}
}

fn test_replacing_block_after_editor_drop_releases_removed_view_without_inlay() {
	mock := new_mock()
	editor := mock.handle()
	owner := mock.handle()
	mut session := empty_session(&mock, &editor, &owner, .shutdown)
	view := add_block(mut session, &mock, 'gone', 1, 0, 4, 8)
	consume_entity(editor)
	session.replace_block_with_inlay('gone', 'result')
	assert session.blocks.len == 0 && session.result_inlays.len == 0 && view.upgrade() == none
	state := mock.state.get()
	rlock state.state {
		assert state.state.removed_blocks.len == 0 && state.state.inlays.len == 0
	}
}
