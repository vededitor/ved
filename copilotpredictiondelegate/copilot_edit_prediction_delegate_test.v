// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module copilotpredictiondelegate

import sync.arc

struct MockRelease implements Drop {}
fn (mut _ MockRelease) release(_ u64) {}
fn (mut _ MockRelease) drop() {}
fn handle(id u64) arc.Arc[NativeHandle] { return native_handle(id, MockRelease{}) }

struct MockHost {
mut:
	text string = 'abc old xyz'
	authorized bool = true
	valid bool = true
	interpolate bool = true
	empty_edits bool
	server bool = true
	queued []CopilotEditPrediction
	jobs []RefreshJob
	completed []ActiveCompletion
	task_weaks []arc.Weak[NativeHandle]
	calls []string
	inline_items []InlineCompletionItem
	inline_arguments []string
}
fn (mut h MockHost) is_authorized(_ u64) bool { return h.authorized }
fn (mut h MockHost) spawn_refresh(job RefreshJob) arc.Arc[NativeHandle] {
	h.jobs << job
	lease := handle(90)
	h.task_weaks << lease.downgrade()
	return lease
}
fn (mut h MockHost) wait_millis(duration u64) ! { h.calls << 'wait:${duration}' }
fn (mut h MockHost) completions(_ u64, _ u64, _ Anchor) ![]CopilotEditPrediction {
	h.calls << 'completions'
	mut result := []CopilotEditPrediction{}
	for h.queued.len > 0 { result << h.queued.pop_left() }
	return result
}
fn (mut h MockHost) buffer_snapshot(id u64) BufferSnapshot {
	return BufferSnapshot{lease: handle(30), buffer_id: id}
}
fn (mut h MockHost) range_offsets(_ u64, range AnchorRange) OffsetRange {
	return OffsetRange{start: int(range.start.native_id), end: int(range.end.native_id)}
}
fn (mut h MockHost) text_for_range(_ u64, range OffsetRange) string { return h.text[range.start..range.end] }
fn (mut h MockHost) anchor_after(_ u64, offset int) Anchor { return Anchor{buffer_id: 2, native_id: u64(offset)} }
fn (mut h MockHost) preview_edits(_ u64, edits []Edit) !arc.Arc[NativeHandle] {
	h.calls << 'preview:${*edits[0].text.get()}'
	return handle(40)
}
fn (mut h MockHost) complete_refresh(_ u64, completion ActiveCompletion) ! {
	h.calls << 'complete'
	h.completed << completion
}
fn (mut h MockHost) notify(_ u64) { h.calls << 'notify' }
fn (mut h MockHost) accept_completion(_ u64, _ &CopilotEditPrediction) { h.calls << 'accept' }
fn (mut h MockHost) anchor_valid(_ u64, _ Anchor) bool { return h.valid }
fn (mut h MockHost) interpolate_edits(_ &BufferSnapshot, _ &BufferSnapshot, edits &[]Edit) ?[]Edit {
	if !h.interpolate { return none }
	if h.empty_edits { return []Edit{} }
	mut result := []Edit{}
	for edit in *edits { result << Edit{range: edit.range, text: edit.text.clone()} }
	return result
}
fn (mut h MockHost) server_authenticated(_ u64) bool { return h.server }
fn (mut h MockHost) notify_inline_edit(_ u64, arguments &string) ! {
	h.inline_arguments << arguments.clone()
	return error('notification intentionally ignored')
}
fn (mut h MockHost) notify_completion(_ u64, item InlineCompletionItem) ! {
	h.inline_items << item
	return error('notification intentionally ignored')
}
fn (mut h MockHost) to_point_utf16(_ u64, anchor Anchor) Utf16Point {
	return Utf16Point{character: u32(anchor.native_id)}
}
fn prediction(text string, source CompletionSource, command ?Command) CopilotEditPrediction {
	return CopilotEditPrediction{
		buffer: handle(2)
		source: source
		command: command
		range: AnchorRange{start: Anchor{buffer_id: 2}, end: Anchor{buffer_id: 2, native_id: 11}}
		text: text
		snapshot: BufferSnapshot{lease: handle(31), buffer_id: 2}
	}
}
fn active_fixture(source CompletionSource, command ?Command) ActiveCompletion {
	return ActiveCompletion{completion: prediction('abc new xyz', source, command), edit_preview: handle(40)}
}
fn test_metadata_and_state() {
	mut d := new_delegate(handle(1))
	mut h := MockHost{}
	assert name() == 'copilot'
	assert display_name() == 'Copilot'
	assert show_predictions_in_menu() && show_tab_accept_marker()
	assert d.icons().disabled == 'CopilotDisabled'
	assert !d.is_refreshing()
	assert d.active_completion() == none
	assert d.is_enabled(mut h)
	h.authorized = false
	assert !d.is_enabled(mut h)
	d.accept(mut h)
	assert h.calls.len == 0
}
fn test_unicode_prefix_suffix_and_trim() {
	a := 'α😀tail'
	b := 'α😀town'
	assert common_prefix(&a, &b) == 7
	assert common_suffix(&a, &b) == 0
	mut h := MockHost{}
	p := prediction('abc NEW xyz', .inline_completion, none)
	t := trim_completion(&p, mut h) or { panic('missing trim') }
	assert t.range.start.native_id == 4
	assert t.range.end.native_id == 7
	assert *t.text.get() == 'NEW'
	p2 := prediction('abc old xyz', .inline_completion, none)
	assert trim_completion(&p2, mut h) == none
	p3 := prediction('abc \u2003 xyz', .inline_completion, none)
	assert trim_completion(&p3, mut h) == none
}
fn test_refresh_orders_debounce_completion_preview_and_commit() {
	mut d := new_delegate(handle(1))
	owner := handle(7)
	mut h := MockHost{}
	h.queued << prediction('abc new xyz', .inline_completion, none)
	h.queued << prediction('abc ignored xyz', .inline_completion, none)
	d.refresh(&owner, handle(2), Anchor{}, 75, mut h)
	assert d.is_refreshing()
	job := h.jobs.pop_left()
	job.run(mut h) or { panic(err) }
	assert h.calls == ['wait:75', 'completions', 'preview:new', 'complete']
	assert h.completed.len == 1
	completed := h.completed.pop()
	d.finish_refresh(7, completed, mut h)
	assert !d.is_refreshing()
	assert d.active_completion() or { panic('missing') }.completion.text == 'new'
	d.accept(mut h)
	assert h.calls[h.calls.len - 1] == 'accept'
	d.discard()
	assert d.active_completion() == none
}
fn test_empty_refresh_does_not_clear_pending_or_old_completion() {
	mut d := new_delegate(handle(1))
	owner := handle(7)
	mut h := MockHost{}
	d.refresh(&owner, handle(2), Anchor{}, 0, mut h)
	job := h.jobs.pop()
	job.run(mut h) or { panic(err) }
	assert d.is_refreshing()
	assert h.calls == ['completions']
	d.finish_refresh(7, active_fixture(.inline_completion, none), mut h)
	d.refresh(&owner, handle(2), Anchor{}, 0, mut h)
	assert !d.is_refreshing()
}
fn test_replacing_task_cancels_previous_lease() {
	mut d := new_delegate(handle(1))
	owner := handle(7)
	mut h := MockHost{}
	d.refresh(&owner, handle(2), Anchor{}, 10, mut h)
	d.refresh(&owner, handle(2), Anchor{}, 20, mut h)
	assert h.task_weaks[0].upgrade() == none
	assert h.task_weaks[1].upgrade() != none
}
fn test_suggest_guards_and_inline_notification() {
	mut d := new_delegate(handle(1))
	mut h := MockHost{}
	buffer := handle(2)
	wrong := handle(3)
	assert d.suggest(&buffer, mut h) == none
	d.finish_refresh(7, active_fixture(.inline_completion, Command{title: 't', command: 'c', arguments_json: '[1]'}), mut h)
	assert d.suggest(&wrong, mut h) == none
	h.valid = false
	assert d.suggest(&buffer, mut h) == none
	h.valid = true
	h.interpolate = false
	assert d.suggest(&buffer, mut h) == none
	h.interpolate = true
	h.empty_edits = true
	assert d.suggest(&buffer, mut h) == none
	h.empty_edits = false
	suggestion := d.suggest(&buffer, mut h) or { panic('missing suggestion') }
	assert suggestion.edits.len == 1
	assert h.inline_items.len == 1
	assert h.inline_items[0].insert_text == 'abc new xyz'
	assert h.inline_items[0].range.end.character == 11
	assert h.inline_items[0].command or { panic('missing command') }.command == 'c'
	assert d.active_completion() != none
}
fn test_next_edit_notification_and_unauthenticated_server() {
	mut d := new_delegate(handle(1))
	mut h := MockHost{}
	buffer := handle(2)
	d.finish_refresh(7, active_fixture(.next_edit_suggestion, Command{arguments_json: '["arg"]'}), mut h)
	_ = d.suggest(&buffer, mut h) or { panic('missing suggestion') }
	assert h.inline_arguments == ['["arg"]']
	h.server = false
	_ = d.suggest(&buffer, mut h) or { panic('missing suggestion') }
	assert h.inline_arguments.len == 1
	d.finish_refresh(7, active_fixture(.next_edit_suggestion, none), mut h)
	h.server = true
	_ = d.suggest(&buffer, mut h) or { panic('missing suggestion') }
	assert h.inline_arguments.len == 1
}
fn test_owned_job_does_not_retain_delegate() {
	mut h := MockHost{}
	mut owner := handle(7)
	job := RefreshJob{owner: owner.downgrade(), copilot: handle(1), buffer: handle(2)}
	owner.drop()
	h.queued << prediction('abc new xyz', .inline_completion, none)
	job.run(mut h) or {
		assert err.msg() == 'delegate was released'
		assert h.completed.len == 0
		return
	}
	assert false
}
