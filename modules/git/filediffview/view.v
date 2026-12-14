// SPDX-License-Identifier: GPL-3.0-or-later
module filediffview

import sync.arc

pub struct OpenJob {
pub:
	old_path        string
	new_path        string
	target_position ?Point
	workspace       WeakHandle
}

pub fn open(old_path string, new_path string, target_position ?Point, workspace WeakHandle) OpenJob {
	return OpenJob{ old_path: old_path, new_path: new_path, target_position: target_position, workspace: workspace }
}

pub fn (value OpenJob) run(mut host Host) !arc.Arc[FileDiffView] {
	return run_open_job(value, mut host)
}

fn run_open_job(value OpenJob, mut host Host) !arc.Arc[FileDiffView] {
	mut job_owner := arc.new(value)
	defer { job_owner.drop() }
	span_name := 'FileDiffView::open'
	mut span := host.start_span(&span_name)
	defer { span.drop() }
	mut initial_workspace := arc.new(job_owner.get().workspace.upgrade() or { return error('workspace was dropped') })
	defer { initial_workspace.drop() }
	mut project := arc.new(host.workspace_project(initial_workspace.get())!)
	defer { project.drop() }
	initial_workspace.drop()
	mut old_buffer := arc.new(host.open_local_buffer(project.get(), &job_owner.get().old_path)!)
	defer { old_buffer.drop() }
	mut new_buffer := arc.new(host.open_local_buffer(project.get(), &job_owner.get().new_path)!)
	defer { new_buffer.drop() }
	mut diff := arc.new(build_buffer_diff(old_buffer.get(), new_buffer.get(), mut host)!)
	defer { diff.drop() }
	mut workspace := arc.new(job_owner.get().workspace.upgrade() or { return error('workspace was dropped') })
	defer { workspace.drop() }
	mut view := arc.new(new_view(old_buffer.get().clone(), new_buffer.get().clone(), diff.get().clone(), project.get().clone(), workspace.get().clone(), mut host))
	defer { view.drop() }
	host.add_to_active_pane(workspace.get(), view.clone(), true, true)!
	if target := job_owner.get().target_position {
		data := view.get().data.get()
		mut rhs := arc.new(host.rhs_editor(&data.editor))
		defer { rhs.drop() }
		point := host.point_from_external_input(&data.new_buffer, target)
		host.go_to_singleton_buffer_point(rhs.get(), point)
	}
	return view.clone()
}

struct NewViewInputs {
	old_buffer Handle
	new_buffer Handle
	diff       Handle
	project    Handle
	workspace  Handle
}

pub fn new_view(old_buffer Handle, new_buffer Handle, diff Handle, project Handle, workspace Handle, mut host Host) FileDiffView {
	mut inputs := arc.new(NewViewInputs{old_buffer, new_buffer, diff, project, workspace})
	defer { inputs.drop() }
	mut multibuffer := arc.new(host.new_singleton_multibuffer(inputs.get().new_buffer.clone()))
	defer { multibuffer.drop() }
	host.add_diff(multibuffer.get(), inputs.get().diff.clone())
	style := host.global_diff_view_style()
	mut editor := arc.new(host.new_splittable_editor(style, multibuffer.get().clone(), inputs.get().project.clone(), inputs.get().workspace.clone()))
	defer { editor.drop() }
	host.set_hidden_unstaged_hunk_renderer(editor.get())
	include_root := host.visible_worktree_count(&inputs.get().project) > 1
	mut old_path := arc.new(breadcrumb_path(&inputs.get().old_buffer, include_root, mut host))
	defer { old_path.drop() }
	mut new_path := arc.new(breadcrumb_path(&inputs.get().new_buffer, include_root, mut host))
	defer { new_path.drop() }
	mut rhs := arc.new(host.rhs_editor(editor.get()))
	defer { rhs.drop() }
	host.set_breadcrumb_header(rhs.get(), paired_title(old_path.get(), new_path.get()))
	mut channel := arc.new(host.watch_channel())
	defer { channel.drop() }
	data := arc.new(ViewData{ editor: editor.get().clone(), old_buffer: inputs.get().old_buffer.clone(), new_buffer: inputs.get().new_buffer.clone(), buffer_changes_tx: channel.get().sender.clone() })
	mut base := arc.new(host.base_text_buffer(&inputs.get().diff))
	defer { base.drop() }
	// The buffers' languages may load after the diff was built, e.g. when
	// opening the view on startup via `zed --diff`. Propagate them to the
	// base text buffer, which the split view's left-hand side displays.
	mut language_subscription := host.subscribe_language(&data.get().new_buffer, LanguageCallback{ view: data.downgrade(), base_text_buffer: base.get().downgrade() })
	host.detach_subscription(&language_subscription)
	language_subscription.drop()
	for buffer in [&data.get().old_buffer, &data.get().new_buffer] {
		mut subscription := host.subscribe_changes(buffer, ChangeCallback{ view: data.downgrade() })
		host.detach_subscription(&subscription)
		subscription.drop()
	}
	job := RecalculateJob{ view: data.downgrade(), diff: inputs.get().diff.clone(), receiver: channel.get().receiver.clone() }
	task := host.spawn_recalculate(job)
	return FileDiffView{ data: data, recalculate_diff_task: task }
}

fn breadcrumb_path(buffer &Handle, include_root bool, mut host Host) string {
	return host.resolve_file_path(buffer, include_root) or { default_title.to_owned() }
}

pub fn build_buffer_diff(old_buffer &Handle, new_buffer &Handle, mut host Host) !Handle {
	span_name := 'build_buffer_diff'
	mut span := host.start_span(&span_name)
	defer { span.drop() }
	mut old_snapshot := arc.new(host.snapshot(old_buffer)!)
	defer { old_snapshot.drop() }
	mut new_snapshot := arc.new(host.snapshot(new_buffer)!)
	defer { new_snapshot.drop() }
	registry := host.language_registry(new_buffer)
	mut diff := arc.new(host.new_buffer_diff(&new_snapshot.get().text, snapshot_language(new_snapshot.get()), registry))
	defer { diff.drop() }
	host.set_restore_operations(diff.get())
	host.set_base_text(diff.get(), old_snapshot.get().text.get().clone(), new_snapshot.get().text.clone())
	return diff.get().clone()
}

fn snapshot_language(snapshot &Snapshot) ?Handle {
	if snapshot.languages.len > 0 { return snapshot.languages[0].clone() }
	return none
}

pub struct LanguageCallback {
pub:
	view             arc.Weak[ViewData]
	base_text_buffer WeakHandle
}

struct LanguageOwner {
	values []Handle
}

fn optional_language(values &[]Handle) ?Handle {
	if values.len > 0 { return values[0].clone() }
	return none
}

pub fn (callback &LanguageCallback) dispatch(buffer &Handle, event BufferEvent, mut host Host) {
	if event != .language_changed { return }
	// GPUI's subscription context weakly upgrades this view before dispatch.
	mut view := callback.view.upgrade() or { return }
	defer { view.drop() }
	mut language := arc.new(LanguageOwner{
		values: if value := host.buffer_language(buffer) {
			[value]
		} else {
			[]Handle{}
		}
	})
	defer { language.drop() }
	if value := callback.base_text_buffer.upgrade() {
		mut base := arc.new(value)
		defer { base.drop() }
		host.set_language_async(base.get(), optional_language(&language.get().values))
	}
}

pub struct ChangeCallback {
pub:
	view arc.Weak[ViewData]
}

pub fn (callback &ChangeCallback) dispatch(event BufferEvent, mut host Host) {
	match event {
		.edited, .language_changed, .reparsed {
			mut view := callback.view.upgrade() or { return }
			defer { view.drop() }
			host.send_change(&view.get().buffer_changes_tx)
		}
		.other {}
	}
}

pub struct RecalculateJob {
pub:
	view     arc.Weak[ViewData]
	diff     Handle
	receiver Handle
}

pub fn (job &RecalculateJob) run(mut host Host) ! {
	for host.receive_change(&job.receiver) {
		for {
			mut timer := host.new_timer(recalculate_diff_debounce_ms)
			event := host.select_timer_or_change(&timer, &job.receiver, true)
			timer.drop()
			if event == .timer { break }
		}
		start := 'start recalculating'
		host.trace(&start)
		mut view := job.view.upgrade() or { return error('file diff view was dropped') }
		defer { view.drop() }
		mut old_snapshot := arc.new(host.snapshot(&view.get().old_buffer)!)
		defer { old_snapshot.drop() }
		mut new_snapshot := arc.new(host.snapshot(&view.get().new_buffer)!)
		defer { new_snapshot.drop() }
		view.drop()
		host.set_base_text(&job.diff, old_snapshot.get().text.get().clone(), new_snapshot.get().text.clone())
		finish := 'finish recalculating'
		host.trace(&finish)
	}
}
