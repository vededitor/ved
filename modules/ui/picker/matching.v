module picker

import sync.arc

pub fn (view &Picker) on_editor_event(event HeadEvent) ! {
	if view.snapshot().head_kind != .editor {
		return error('picker editor event requires an editor head')
	}
	match event {
		.buffer_edited { view.update_matches(view.query()!)! }
		.blurred {
			menu := view.menu_object()
			defer { drop_owned(menu) }
			menu_focused := (view.native(NativeCall{ op: .menu_is_focused, object: menu.raw() })!).boolean
				|| (view.native(NativeCall{ op: .menu_is_deployed, object: menu.raw() })!).boolean
				|| view.delegate().has_another_open_menu(view)!
			if view.draws_own_container() && (view.native(NativeCall{ op: .window_is_active })!).boolean && !menu_focused {
				view.cancel()!
			}
		}
		.empty_blurred { return error('empty-head blur cannot be sent to an editor head') }
	}
}

pub fn (view &Picker) on_empty_head_blur() ! {
	if view.snapshot().head_kind != .empty {
		return error('picker empty-head blur requires an empty head')
	}
	if (view.native(NativeCall{ op: .window_is_active })!).boolean { view.cancel()! }
}

pub fn (view &Picker) refresh_placeholder() ! {
	if view.snapshot().head_kind != .editor { return }
	placeholder := view.delegate().placeholder_text(view)!
	defer { drop_owned(placeholder) }
	head := view.head_object()
	defer { drop_owned(head) }
	view.native(NativeCall{ op: .editor_set_placeholder, object: head.raw(), text: placeholder.text() })!

	view.notify()!
}

pub fn (view &Picker) refresh() ! { view.update_matches(view.query()!)! }

pub fn (view &Picker) update_matches(query string) ! {
	view.update_matches_with_options(query, .reveal_selected)!
}

pub fn (view &Picker) update_matches_with_options(query string, scroll ScrollBehavior) ! {
	mut tasks := [view.delegate().update_matches(view, query)!]
	defer {
		for tasks.len > 0 { drop_owned(tasks.pop()) }
	}
	// Synchronous delegate changes are visible before its task is polled.
	view.matches_updated(scroll)!
	mut guard := view.owner.get().borrow_mut()
	guard.data.generation++
	generation := guard.data.generation
	drop_owned(guard)
	cancellation := arc.new(Cancellation{})
	job := new_match_job(view, cancellation.clone(), generation, scroll)
	defer { drop_owned(job) }
	env := &view.owner.get().backend
	resource := env.owner.get().schedule(&env.owner.get().resource, job.downgrade())!
	mut next := PendingUpdate{ generation: generation, delegate_tasks: [tasks.pop()], runners: [RunnerTask{ job: job.clone(), resource: resource }], cancel: cancellation }
	mut replaced := []PendingUpdate{}
	mut install := view.owner.get().borrow_mut()
	for install.data.pending.len > 0 { replaced << install.data.pending.pop() }
	install.data.pending << next
	drop_owned(install)
	for replaced.len > 0 { drop_owned(replaced.pop()) }
}

fn (view &Picker) cancel_pending_updates() {
	mut pending := []PendingUpdate{}
	mut guard := view.owner.get().borrow_mut()
	for guard.data.pending.len > 0 { pending << guard.data.pending.pop() }
	drop_owned(guard)
	for pending.len > 0 { drop_owned(pending.pop()) }
}

fn (view &Picker) pending_is(generation u64) bool {
	guard := view.owner.get().borrow_mut()
	value := guard.data.pending.len > 0 && guard.data.pending[0].generation == generation
	drop_owned(guard)
	return value
}

fn (view &Picker) take_delegate_task(generation u64) []Task {
	mut tasks := []Task{}
	mut guard := view.owner.get().borrow_mut()
	if guard.data.pending.len > 0 && guard.data.pending[0].generation == generation && guard.data.pending[0].delegate_tasks.len > 0 {
		tasks << guard.data.pending[0].delegate_tasks.pop()
	}
	drop_owned(guard)
	return tasks
}

// GPUI's async closure is a resumable local state machine. The scheduler owns
// only a weak delivery token; PendingUpdate owns the future and cancellation.
pub fn (job &MatchJob) poll() !bool {
	if job.owner.get().cancel.get().is_cancelled() { return true }
	mut guard := job.owner.get().borrow_mut()
	if guard.data.phase == .complete {
		drop_owned(guard)
		return true
	}
	if guard.data.polling {
		drop_owned(guard)
		return false
	}
	guard.data.polling = true
	starting := guard.data.phase == .scheduled
	mut tasks := []Task{}
	for guard.data.tasks.len > 0 { tasks << guard.data.tasks.pop() }
	drop_owned(guard)
	if starting {
		if view := job.owner.get().view.upgrade() {
			tasks = view.take_delegate_task(job.owner.get().generation)
			drop_owned(view)
		}
	}
	if tasks.len == 0 {
		job.finish_poll([]Task{}, .complete)
		return true
	}
	ready := tasks[0].is_ready() or {
		for tasks.len > 0 { drop_owned(tasks.pop()) }
		job.finish_poll([]Task{}, .complete)
		return err
	}
	if job.owner.get().cancel.get().is_cancelled() {
		for tasks.len > 0 { drop_owned(tasks.pop()) }
		job.finish_poll([]Task{}, .complete)
		return true
	}
	if !ready {
		job.finish_poll(tasks, .waiting)
		return false
	}
	for tasks.len > 0 { drop_owned(tasks.pop()) }
	job.finish_poll([]Task{}, .complete)
	if view := job.owner.get().view.upgrade() {
		defer { drop_owned(view) }
		if !view.pending_is(job.owner.get().generation) { return true }
		view.matches_updated(job.owner.get().scroll)!
		mut confirm := view.owner.get().borrow_mut()
		pending_confirm := confirm.data.confirm_on_update
		confirm.data.confirm_on_update = none
		drop_owned(confirm)
		if secondary := pending_confirm { view.do_confirm(secondary)! }
	}
	return true
}

fn (job &MatchJob) finish_poll(tasks []Task, phase JobPhase) {
	mut guard := job.owner.get().borrow_mut()
	guard.data.tasks = tasks
	guard.data.phase = phase
	guard.data.polling = false
	drop_owned(guard)
}

fn (job &MatchJob) cancel_tasks() {
	job.owner.get().cancel.get().cancel()
	mut tasks := []Task{}
	mut guard := job.owner.get().borrow_mut()
	for guard.data.tasks.len > 0 { tasks << guard.data.tasks.pop() }
	guard.data.phase = .complete
	drop_owned(guard)
	for tasks.len > 0 { drop_owned(tasks.pop()) }
}

pub fn (view &Picker) matches_updated(scroll ScrollBehavior) ! {
	count := view.delegate().match_count(view)!
	if count == 0 {
		previews := view.preview_backends()
		defer { drop_owned(previews) }
		if previews.len > 0 {
			view.native(NativeCall{ op: .preview_clear, object: previews[0].raw() })!
		}
	}
	container := view.container_object()
	defer { drop_owned(container) }
	if view.snapshot().container_kind == .list {
		if scroll == .reveal_selected {
			view.native(NativeCall{ op: .list_reset, object: container.raw(), count: count })!
			index := view.delegate().selected_index(view)!
			view.scroll_to_item_index(index)!
		} else {
			offset := (view.native(NativeCall{ op: .list_logical_scroll_top, object: container.raw() })!).offset
			view.native(NativeCall{ op: .list_reset, object: container.raw(), count: count })!
			view.native(NativeCall{ op: .list_scroll_to, object: container.raw(), offset: offset })!
		}
	} else if scroll == .reveal_selected {
		index := view.delegate().selected_index(view)!
		view.scroll_to_item_index(index)!
	}
	view.cancel_pending_updates()
	view.update_preview()!
	view.notify()!
}

fn (view &Picker) preview_backends() []Object {
	guard := view.owner.get().borrow_mut()
	mut values := []Object{}
	if guard.data.previews.len > 0 { values << guard.data.previews[0].backend.clone() }
	drop_owned(guard)
	return values
}

pub fn (view &Picker) update_preview() ! {
	if layout := view.preview_layout() {
		if layout == .hidden { return }
		update := view.delegate().try_get_preview_data_for_match(view)!
		defer { drop_owned(update) }
		if update.len > 0 {
			backends := view.preview_backends()
			defer { drop_owned(backends) }
			if backends.len > 0 {
				view.native(NativeCall{ op: .preview_update, object: backends[0].raw(), other: update[0].raw(), objects: [update[0].clone()] })!
			}
		}
	}
}

pub fn (view &Picker) query() !string {
	if view.snapshot().head_kind == .empty { return '' }
	head := view.head_object()
	defer { drop_owned(head) }
	reply := view.native(NativeCall{ op: .editor_text, object: head.raw() })!
	defer { drop_owned(reply) }
	return reply.text.clone()
}

pub fn (view &Picker) set_query(query &string) ! {
	if view.snapshot().head_kind == .empty { return }
	head := view.head_object()
	defer { drop_owned(head) }
	view.native(NativeCall{ op: .editor_set_text, object: head.raw(), text: query.clone() })!
	view.native(NativeCall{ op: .editor_move_to_end, object: head.raw() })!
}

pub fn (view &Picker) select_query() ! {
	if view.snapshot().head_kind == .empty { return }
	head := view.head_object()
	defer { drop_owned(head) }
	view.native(NativeCall{ op: .editor_select_all, object: head.raw() })!
}

pub fn (view &Picker) scroll_to_item_index(index int) ! {
	container := view.container_object()
	defer { drop_owned(container) }
	op := if view.snapshot().container_kind == .list {
		NativeOp.list_reveal
	} else {
		NativeOp.uniform_scroll_nearest
	}
	view.native(NativeCall{ op: op, object: container.raw(), index: index })!
}

pub struct OptionalBool {
pub:
	value ?bool
}

pub fn (view &Picker) is_scrolled_to_end() !OptionalBool {
	container := view.container_object()
	defer { drop_owned(container) }
	reply := view.native(NativeCall{ op: .is_scrolled_to_end, object: container.raw(), flag: view.snapshot().container_kind == .list })!
	return OptionalBool{ value: reply.optional_boolean }
}
