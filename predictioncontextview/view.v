// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncontextview

import sync.arc

pub enum Action {
	/// Go to the previous context retrieval run
	go_back
	/// Go to the next context retrieval run
	go_forward
}

pub struct RetrievalRun implements Drop {
pub:
	editor     arc.Arc[Editor]
	started_at u64
pub mut:
	metadata    []Metadata
	finished_at ?u64
}

pub fn (mut run RetrievalRun) drop() {
	run.editor.drop()
	for run.metadata.len > 0 { drop_owned(run.metadata.pop()) }
	unsafe { run.metadata.free() }
}

pub struct ViewState implements Drop {
	empty_focus arc.Arc[FocusState]
	project     arc.Arc[Project]
	store       arc.Arc[Store]
mut:
	runs         []RetrievalRun
	current_ix   uint
	update_tasks []UpdateTask
}

pub fn (mut state ViewState) drop() {
	for state.update_tasks.len > 0 { drop_owned(state.update_tasks.pop()) }
	for state.runs.len > 0 { drop_owned(state.runs.pop()) }
	state.empty_focus.drop()
	state.project.drop()
	state.store.drop()
	unsafe {
		state.update_tasks.free()
		state.runs.free()
	}
}

pub struct EditPredictionContextView implements Drop {
	core arc.Arc[ViewState]
}

pub fn (mut view EditPredictionContextView) drop() { view.core.drop() }

pub fn new_context_view(project arc.Arc[Project], client &arc.Arc[Client], users &arc.Arc[UserStore], host &Host) !EditPredictionContextView {
	store := host.global_store(client, users)!
	focus := host.new_focus_handle()!
	core := arc.new(ViewState{ project: project, store: store, empty_focus: focus })
	task := host.subscribe_debug(&core.get().store, &core.get().project, DebugListener{ owner: core.downgrade() })!
	mut state := unsafe { core.get() }
	state.update_tasks << task
	return EditPredictionContextView{ core: core }
}

pub struct DebugListener implements Drop {
	owner arc.Weak[ViewState]
}

pub fn (mut listener DebugListener) drop() { listener.owner.drop() }

pub fn (listener &DebugListener) receive(event DebugEvent, host &Host) !bool {
	core := listener.owner.upgrade() or { return false }
	mut view := EditPredictionContextView{ core: core }
	defer { view.drop() }
	view.handle_store_event(event, host)!
	return true
}

struct EventBatch implements Drop {
mut:
	values   []DebugEvent
	disposed bool
}

fn (mut batch EventBatch) drop() {
	if batch.disposed { return }
	batch.disposed = true
	for batch.values.len > 0 { drop_owned(batch.values.pop()) }
	unsafe { batch.values.free() }
}

pub fn (view &EditPredictionContextView) handle_store_event(incoming DebugEvent, host &Host) ! {
	mut owned := EventBatch{ values: [incoming] }
	defer { owned.drop() }
	event := unsafe { &owned.values[0] }
	match event {
		RetrievalStarted {
			if event.project_entity_id == view.core.get().project.get().entity_id {
				start_run(view, event.timestamp_ns, host)!
			}
		}
		RetrievalFinished {
			if event.project_entity_id == view.core.get().project.get().entity_id {
				finish_run(view, event.timestamp_ns, &event.metadata, host)!
			}
		}
		PredictionStarted, PredictionFinished {}
	}
}

pub fn (view &EditPredictionContextView) handle_context_retrieval_started(info RetrievalStarted, host &Host) ! {
	start_run(view, info.timestamp_ns, host)!
}

fn start_run(view &EditPredictionContextView, timestamp u64, host &Host) ! {
	mut state := unsafe { view.core.get() }
	if state.runs.len > 0 && state.runs[state.runs.len - 1].finished_at == none {
		drop_owned(state.runs.pop())
	}
	multibuffer := host.new_multibuffer(true)!
	editor := host.new_editor(multibuffer, state.project.clone())!
	if state.runs.len == 32 {
		mut discarded := state.runs.pop_left()
		discarded.drop()
	}
	state.runs << RetrievalRun{ editor: editor, started_at: timestamp }
	host.notify(&view.core)!
}

pub fn (view &EditPredictionContextView) handle_context_retrieval_finished(info RetrievalFinished, host &Host) ! {
	mut payload := info
	defer { payload.drop() }
	finish_run(view, payload.timestamp_ns, &payload.metadata, host)!
}

fn finish_run(view &EditPredictionContextView, timestamp u64, metadata &[]Metadata, host &Host) ! {
	mut state := unsafe { view.core.get() }
	if state.runs.len == 0 { return }
	last := state.runs.len - 1
	state.runs[last].finished_at = timestamp
	mut copied := []Metadata{}
	for i in 0 .. (*metadata).len { copied << (*metadata)[i].clone() }
	for state.runs[last].metadata.len > 0 { drop_owned(state.runs[last].metadata.pop()) }
	unsafe { state.runs[last].metadata.free() }
	state.runs[last].metadata = copied
	files := host.related_files(&state.store, &state.project)!
	editor := state.runs[last].editor.clone()
	multibuffer := state.runs[last].editor.get().buffer.clone()
	if state.current_ix + 2 == uint(state.runs.len) { state.current_ix++ }
	host.schedule(PopulateTask{ view: view.core.downgrade(), editor: editor, multibuffer: multibuffer, files: files })!
}

pub fn (view &EditPredictionContextView) handle_go_back(host &Host) ! {
	mut state := unsafe { view.core.get() }
	if state.current_ix > 0 { state.current_ix-- }
	host.focus(view.focus_handle())!
	host.notify(&view.core)!
}

pub fn (view &EditPredictionContextView) handle_go_forward(host &Host) ! {
	mut state := unsafe { view.core.get() }
	maximum := if state.runs.len == 0 { uint(0) } else { uint(state.runs.len) - 1 }
	next := state.current_ix + 1
	state.current_ix = if next < maximum { next } else { maximum }
	host.focus(view.focus_handle())!
	host.notify(&view.core)!
}

pub fn (view &EditPredictionContextView) current_index() uint { return view.core.get().current_ix }

pub fn (view &EditPredictionContextView) run_count() uint { return uint(view.core.get().runs.len) }

pub fn (view &'a EditPredictionContextView) current_run['a]() ?&'a RetrievalRun {
	state := view.core.get()
	if state.current_ix >= uint(state.runs.len) { return none }
	return &state.runs[state.current_ix]
}

pub fn (view &EditPredictionContextView) render_informational_footer() Footer {
	state := view.core.get()
	run := &state.runs[state.current_ix]
	new_run_started := state.runs.len > 0 && state.runs[state.runs.len - 1].finished_at == none
	mut rows := []FooterRow{}
	for i in 0 .. run.metadata.len {
		rows << FooterRow{ key: run.metadata[i].key.clone(), value: run.metadata[i].value.clone() }
	}
	finished := run.finished_at or { run.started_at }
	elapsed := if finished > run.started_at {
		(finished - run.started_at) / 1_000_000
	} else {
		u64(0)
	}
	rows << FooterRow{ key: 'Total Time', value: arc.new('${elapsed} ms') }
	return Footer{
		styles:           ['h_flex', 'p_2', 'w_full', 'font_buffer', 'text_xs', 'border_t_1', 'gap_2',
			'table:no_ui_font', 'metadata:h_full:flex_1', 'navigation:text_align_right:justify_end']
		rows:             rows
		count:            '${state.current_ix + 1}/${state.runs.len}'
		back_disabled:    state.current_ix == 0 || state.runs.len < 2
		forward_disabled: state.current_ix + 1 == uint(state.runs.len)
		animation:        new_run_started
	}
}

pub fn (view &EditPredictionContextView) focus_handle() arc.Arc[FocusState] {
	state := view.core.get()
	if state.current_ix < uint(state.runs.len) {
		return state.runs[state.current_ix].editor.get().focus.clone()
	}
	return state.empty_focus.clone()
}

pub fn (_ &EditPredictionContextView) tab_content_text() string { return 'Edit Prediction Context' }

pub fn (_ &EditPredictionContextView) buffer_kind() BufferKind { return .multibuffer }

pub fn (view &EditPredictionContextView) act_as_type(kind EntityType, self_handle &EditPredictionContextView) ?AnyEntity {
	if kind == .context_view { return AnyEntity(ViewEntity{ owner: self_handle.core.clone() }) }
	if kind == .editor {
		state := view.core.get()
		if state.current_ix >= uint(state.runs.len) { return none }
		return AnyEntity(EditorEntity{ owner: state.runs[state.current_ix].editor.clone() })
	}
	return none
}

pub fn (view &EditPredictionContextView) render() ViewRender {
	state := view.core.get()
	if state.runs.len == 0 {
		return ViewRender{
			styles:        ['v_flex', 'size_full', 'empty:size_full:justify_center:items_center']
			empty_message: 'No retrieval runs yet'
			actions:       [
				.go_back,
				.go_forward,
			]
		}
	}
	return ViewRender{
		styles:  ['v_flex', 'size_full']
		editor:  [state.runs[state.current_ix].editor.clone()]
		footers: [view.render_informational_footer()]
		actions: [
			.go_back,
			.go_forward,
		]
	}
}
