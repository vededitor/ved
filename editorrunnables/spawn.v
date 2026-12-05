// SPDX-License-Identifier: GPL-3.0-or-later
module editorrunnables

import sync.arc

pub struct SpawnTask implements Owned {
	services  arc.Arc[ServiceBox] @[required]
	editor    WeakCell[Editor]
	workspace WeakNativeHandle @[required]
	key       TaskKey
	tasks     arc.Arc[RunnableTasks] @[required]
	reveal    RevealStrategy
mut:
	pending []ContextFuture
	done    bool
}

pub fn spawn_nearest_task(owner &SharedCell[Editor], reveal RevealStrategy) {
	mut guard := read_recover(owner)
	editor := guard.get()
	if editor.workspace.len == 0 || editor.project.len == 0 {
		guard.drop()
		return
	}
	// Try to find a closest, enclosing node using tree-sitter that has a task
	found := editor.find_enclosing_node_task() or {
		// Or find the task that's closest in row-distance.
		editor.find_closest_task() or {
			guard.drop()
			return
		}
	}
	pending := editor.services.get().api.build_tasks_context(&editor.project[0], &found.buffer, found.row, found.tasks.get())
	services := editor.services.clone()
	job := SpawnTask{ services: services.clone(), editor: owner.downgrade(), workspace: editor.workspace[0].clone(), key: TaskKey{found.buffer.id, found.row}, tasks: found.tasks.clone(), reveal: reveal, pending: [pending] }
	guard.drop()
	services.get().api.detach_spawn(job)
}

pub fn (mut task SpawnTask) poll() bool {
	if task.done { return true }
	context := task.pending[0].poll()
	if context.pending { return false }
	task.pending.clear()
	task.done = true
	if context.failed || context.contexts.len == 0 { return true }
	mut resolutions := task.tasks.get().resolve(&context.contexts[0], task.services.get())
	mut resolved := resolutions.next() or { return true }
	resolved.task.reveal = task.reveal
	if mut owner := task.editor.upgrade() {
		defer { owner.drop() }
		mut guard := write_recover(&owner)
		mut editor := unsafe { guard.get() }
		editor.set_runnable_task_status(task.key.buffer_id, task.key.row, .running)
		guard.drop()
	}
	mut workspace := task.workspace.upgrade() or { return true }
	defer { workspace.drop() }
	task.services.get().api.schedule_resolved_task(&workspace, resolved.kind.clone(), resolved.task.clone(), false, CompletionCallback{ editor: task.editor.clone(), key: task.key })
	return true
}

pub struct CompletionCallback implements Owned {
	editor WeakCell[Editor]
	key    TaskKey
}

pub fn (callback &CompletionCallback) complete(result ScheduledTaskResult) {
	mut owner := callback.editor.upgrade() or { return }
	defer { owner.drop() }
	mut guard := write_recover(&owner)
	mut editor := unsafe { guard.get() }
	editor.set_runnable_task_status(callback.key.buffer_id, callback.key.row, status_from_result(result))
	guard.drop()
}

pub enum IndicatorIcon {
	play_outlined
	check
	x_circle
}

pub enum IndicatorColor {
	accent
	success
	error
	muted
}

pub enum ClickKind {
	keyboard
	mouse
	touch
}

pub enum MouseButton {
	left
	right
	middle
	other
}

pub struct ScreenPoint implements Copy {
pub:
	x f32
	y f32
}

pub struct ClickEvent implements Copy {
pub:
	kind     ClickKind
	button   MouseButton
	position ScreenPoint
}

pub struct RunIndicator implements Owned {
	editor WeakCell[Editor]
pub:
	id                string = 'run_indicator'
	row               u32
	icon              IndicatorIcon
	color             IndicatorColor
	square            bool = true
	extra_small       bool = true
	active            bool
	active_breakpoint ?Anchor
}

pub fn render_run_indicator(owner &SharedCell[Editor], is_active bool, active_breakpoint ?Anchor, status ?RunnableTaskStatus, row u32) RunIndicator {
	mut icon := IndicatorIcon.play_outlined
	mut color := IndicatorColor.muted
	if value := status {
		match value {
			.running { color = .accent }
			.passed {
				icon = .check
				color = .success
			}
			.failed {
				icon = .x_circle
				color = .error
			}
		}
	}
	return RunIndicator{ editor: owner.downgrade(), row: row, icon: icon, color: color, active: is_active, active_breakpoint: active_breakpoint }
}

pub fn (indicator &RunIndicator) click(event ClickEvent) {
	mut owner := indicator.editor.upgrade() or { return }
	defer { owner.drop() }
	mut guard := read_recover(&owner)
	services := guard.get().services.clone()
	guard.drop()
	quick_launch := match event.kind {
		.keyboard, .touch { true }
		.mouse { event.button == .left }
	}
	services.get().api.focus_editor()
	services.get().api.toggle_code_actions(indicator.row, quick_launch)
}

pub fn (indicator &RunIndicator) right_click(event ClickEvent) {
	mut owner := indicator.editor.upgrade() or { return }
	defer { owner.drop() }
	mut guard := read_recover(&owner)
	services := guard.get().services.clone()
	guard.drop()
	services.get().api.gutter_context_menu(indicator.row, indicator.active_breakpoint, event.position)
}
