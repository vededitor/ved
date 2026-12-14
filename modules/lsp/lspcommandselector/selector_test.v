// vtest vflags: -ownership
module lspcommandselector

import sync.arc
import json2

struct TestRelease implements NativeRelease, Drop {
	calls arc.Atomic[int]
}

fn (mut value TestRelease) release(id u64) { value.calls.add(1) }

@[markused]
fn (mut value TestRelease) drop() { value.calls.drop() }

fn handle(id u64) arc.Arc[NativeHandle] {
	return native_handle(id, TestRelease{ calls: arc.new_atomic(0) })
}

struct PickerRelease implements NativeRelease, Drop {
mut:
	delegates []Delegate
}

fn (mut value PickerRelease) release(id u64) {}

@[markused]
fn (mut value PickerRelease) drop() {
	for value.delegates.len > 0 {
		delegate := value.delegates.pop()
		drop_owned(delegate)
	}
	unsafe { value.delegates.free() }
}

struct TestExecute implements ExecuteSource, Drop {
	store       arc.Arc[NativeHandle]
	command     string
	arguments   []json2.Any
	failure     bool
	with_result bool
	drops       arc.Atomic[int]
}

fn (mut task TestExecute) await_result() !ExecuteResult {
	if task.failure { return error('outer: inner') }
	return ExecuteResult{ display: if task.with_result {
		?string('{"ok":true}'.to_owned())
	} else {
		?string(none)
	} }
}

@[markused]
fn (mut task TestExecute) drop() {
	task.store.drop()
	task.drops.add(1)
	task.drops.drop()
	unsafe {
		task.command.free()
		task.arguments.free()
	}
}

struct TestMatch implements MatchSource, Drop {
	candidates arc.Arc[CandidateList]
	background arc.Arc[NativeHandle]
	query      string
	cancelled  arc.Atomic[bool]
	drops      arc.Atomic[int]
}

fn (mut source TestMatch) await_matches() []StringMatch {
	assert !source.cancelled.load()
	return [StringMatch{ candidate_id: 1, text: source.candidates.get().values[1].text.clone(), positions: [
		0,
		2,
	], score: 4.5 }]
}

@[markused]
fn (mut source TestMatch) drop() {
	source.candidates.drop()
	source.background.drop()
	source.cancelled.drop()
	source.drops.add(1)
	source.drops.drop()
	unsafe { source.query.free() }
}

struct TestHost {
mut:
	has_editor        bool     = true
	singleton         bool     = true
	active_fallback   bool     = true
	has_language      bool     = true
	adapters          []string = ['rust'.to_owned()]
	statuses          []ServerStatus
	worktree          ?VisibleWorktree
	opened            ?[]u64
	provider_ids      []u64
	provider_commands [][]string
	provider_calls    []u64
	text              string
	parsed_text       string
	parse_calls       int
	read_only         []bool
	spawned           []ExecutionTask
	commands          []string
	argument_counts   []int
	server_ids        []u64
	failure           bool
	with_result       bool = true
	logs              []string
	errors            []string
	order             []string
	notified          int
	dismissals        int
	fuzzy_calls       int
	fuzzy_query       string
	fuzzy_parameters  []int
	resets            int
	focused           u64
	observed          int
	registered        int
	installed         int
	modal_commands    []AvailableCommand
	placeholder       string
	args_weak         []arc.Weak[NativeHandle]
	cancel_drops      arc.Atomic[int]
	execute_drops     arc.Atomic[int]
	match_drops       arc.Atomic[int]
}

fn make_host() TestHost {
	return TestHost{ cancel_drops: arc.new_atomic(0), execute_drops: arc.new_atomic(0), match_drops: arc.new_atomic(0) }
}

fn (mut host TestHost) observe_workspaces(observer WorkspaceObserver) { host.observed++ }

fn (mut host TestHost) register_command_renderer(workspace_id u64, renderer CommandActionRenderer) {
	host.registered++
}

fn (mut host TestHost) install_toggle_action(workspace_id u64, action WorkspaceToggle) {
	host.installed++
}

fn (mut host TestHost) active_editor(workspace_id u64) ?arc.Arc[NativeHandle] {
	if !host.has_editor { return none }
	return handle(2)
}

fn (mut host TestHost) editor_singleton(editor_id u64) ?arc.Arc[NativeHandle] {
	if !host.singleton { return none }
	return handle(3)
}

fn (mut host TestHost) editor_active_buffer(editor_id u64) ?arc.Arc[NativeHandle] {
	if !host.active_fallback { return none }
	return handle(8)
}

fn (mut host TestHost) workspace_project(workspace_id u64) arc.Arc[NativeHandle] {
	return handle(9)
}

fn (mut host TestHost) project_lsp_store(project_id u64) arc.Arc[NativeHandle] { return handle(10) }

fn (mut host TestHost) buffer_language(buffer_id u64) ?string {
	if !host.has_language { return none }
	return 'Rust'.to_owned()
}

fn (mut host TestHost) language_adapters(project_id u64, language &string) []string {
	assert *language == 'Rust'
	return host.adapters.clone()
}

fn (mut host TestHost) buffer_worktree(buffer_id u64) ?VisibleWorktree { return host.worktree }

fn (mut host TestHost) opened_server_ids(store_id u64, buffer_id u64) ?[]u64 {
	if opened := host.opened { return opened.clone() }
	return none
}

fn (mut host TestHost) language_server_statuses(project_id u64) []ServerStatus {
	return host.statuses.clone()
}

fn (mut host TestHost) execute_command_provider(store_id u64, server_id u64) ?[]string {
	host.provider_calls << server_id
	for i, id in host.provider_ids {
		if id == server_id { return host.provider_commands[i].clone() }
	}
	return none
}

fn (mut host TestHost) toggle_modal(workspace_id u64, request ModalRequest) {
	host.modal_commands = request.commands.clone()
}

fn (mut host TestHost) new_arguments_editor(placeholder &string) arc.Arc[NativeHandle] {
	host.placeholder = placeholder.clone()
	entity := handle(4)
	host.args_weak = [entity.downgrade()]
	return entity
}

fn (mut host TestHost) new_picker(delegate Delegate) arc.Arc[NativeHandle] {
	return native_handle(5, PickerRelease{ delegates: [delegate] })
}

fn (mut host TestHost) picker_arguments_editor(picker_id u64) arc.Arc[NativeHandle] {
	weak := host.args_weak[0].clone()
	return weak.upgrade() or { panic('expired arguments editor') }
}

fn (mut host TestHost) focus_handle(entity_id u64) arc.Arc[NativeHandle] {
	return handle(entity_id)
}

fn (mut host TestHost) contains_focused(focus_id u64) bool { return host.focused == focus_id }

fn (mut host TestHost) focus(focus_id u64) { host.focused = focus_id }

fn (mut host TestHost) editor_text(editor_id u64) string { return host.text.clone() }

fn (mut host TestHost) deserialize_json_stream(text &string) ![]json2.Any {
	host.parse_calls++
	host.parsed_text = text.clone()
	if *text == '42 true {"key":"value"}' {
		return [json2.Any(i64(42)), json2.Any(true), json2.Any({
			'key': json2.Any('value'.to_owned())
		})]
	}
	return error('invalid JSON stream')
}

fn (mut host TestHost) set_editor_read_only(editor_id u64, read_only bool) {
	host.read_only << read_only
	host.order << if read_only { 'lock'.to_owned() } else { 'unlock'.to_owned() }
}

fn (mut host TestHost) execute_command(store arc.Arc[NativeHandle], server_id u64, command string, arguments []json2.Any) PendingExecution {
	host.server_ids << server_id
	host.commands << command.clone()
	host.argument_counts << arguments.len
	source := TestExecute{ store: store, command: command, arguments: arguments, failure: host.failure, with_result: host.with_result, drops: host.execute_drops.clone() }
	cancellation := native_handle(80, TestRelease{ calls: host.cancel_drops.clone() })
	return pending_execution(source, cancellation)
}

fn (mut host TestHost) spawn_execution(task ExecutionTask) { host.spawned << task }

fn (mut host TestHost) background_executor() arc.Arc[NativeHandle] { return handle(90) }

fn (mut host TestHost) begin_fuzzy_match(candidates arc.Arc[CandidateList], query string, case_sensitive bool, smart_case bool, maximum int, cancelled arc.Atomic[bool], background arc.Arc[NativeHandle]) MatchSource {
	host.fuzzy_calls++
	host.fuzzy_query = query.clone()
	host.fuzzy_parameters = [int(case_sensitive), int(smart_case), maximum, int(cancelled.load())]
	return TestMatch{ candidates: candidates, background: background, query: query, cancelled: cancelled, drops: host.match_drops.clone() }
}

fn (mut host TestHost) reset_picker_selection(picker_id u64, index int, notify bool) {
	assert index == 0
	assert !notify
	host.resets++
}

fn (mut host TestHost) emit_dismiss(selector_id u64) {
	host.dismissals++
	host.order << 'dismiss'.to_owned()
}

fn (mut host TestHost) notify_picker(picker_id u64) {
	host.notified++
	host.order << 'notify'.to_owned()
}

fn (mut host TestHost) log_info(message &string) { host.logs << message.clone() }

fn (mut host TestHost) log_error(message &string) { host.errors << message.clone() }

fn (mut host TestHost) arguments_keybinding(focus_id u64) arc.Arc[NativeHandle] {
	return handle(91)
}

fn (mut host TestHost) take_execution() ExecutionTask { return host.spawned.pop() }

fn example_commands() []AvailableCommand {
	return [
		AvailableCommand{ server_name: 'rust'.to_owned(), server_id: 7, command: 'alpha'.to_owned() },
		AvailableCommand{ server_name: 'rust'.to_owned(), server_id: 7, command: 'beta'.to_owned() },
	]
}

fn make_delegate(selector &arc.Arc[NativeHandle]) Delegate {
	return new_delegate(selector.downgrade(), handle(10), handle(4), example_commands())
}

fn example_matches() []StringMatch {
	return [StringMatch{ candidate_id: 0, text: 'alpha'.to_owned() },
		StringMatch{ candidate_id: 1, text: 'beta'.to_owned(), positions: [0] }]
}

fn test_commands_are_sorted_by_all_fields_and_deduplicated() {
	s := handle(1)
	items := [
		AvailableCommand{ server_name: 'rust'.to_owned(), server_id: 7, command: 'alpha'.to_owned() },
		AvailableCommand{ server_name: 'rust'.to_owned(), server_id: 7, command: 'beta'.to_owned() },
		AvailableCommand{ server_name: 'rust'.to_owned(), server_id: 7, command: 'alpha'.to_owned() },
		AvailableCommand{ server_name: 'abc'.to_owned(), server_id: 99, command: 'z'.to_owned() },
		AvailableCommand{ server_name: 'rust'.to_owned(), server_id: 6, command: 'z'.to_owned() },
	]
	d := new_delegate(s.downgrade(), handle(10), handle(4), items)
	assert d.commands.get().values.len == 4
	assert d.commands.get().values[0].server_name == 'abc'
	assert d.commands.get().values[1].server_id == 6
	assert d.commands.get().values[2].command == 'alpha'
	assert d.candidates.get().values[3].id == 3
	assert d.candidates.get().values[3].text == 'beta'
}

fn test_available_commands_prioritizes_opened_servers_and_is_lazy() {
	mut host := make_host()
	buffer := handle(3)
	project := handle(9)
	host.statuses = [ServerStatus{ id: 1, name: 'rust'.to_owned(), worktree: u64(20) },
		ServerStatus{ id: 2, name: 'rust'.to_owned(), worktree: u64(99) },
		ServerStatus{ id: 3, name: 'other'.to_owned() }]
	host.worktree = VisibleWorktree{ id: 20, visible: true }
	host.opened = [u64(2)]
	host.provider_ids = [u64(1), 2]
	host.provider_commands = [['first'.to_owned()], ['second'.to_owned(), 'third'.to_owned()]]
	mut iter := available_commands(&buffer, &project, mut host)
	assert iter.adapters == ['rust']
	assert iter.statuses.len == 3 && iter.statuses[1].name == 'rust' && iter.statuses[1].id == 2
	assert iter.has_opened && iter.opened == [u64(2)]
	assert iter.next(mut host) or { panic('missing') }.command == 'second'
	assert host.provider_calls == [u64(2)]
	assert iter.next(mut host) or { panic('missing') }.command == 'third'
	assert iter.next(mut host) == none
	host.opened = []u64{}
	host.provider_calls.clear()
	mut empty := available_commands(&buffer, &project, mut host)
	assert empty.next(mut host) == none
	assert host.provider_calls.len == 0
}

fn test_worktree_visibility_language_and_missing_provider_branches() {
	mut host := make_host()
	buffer := handle(3)
	project := handle(9)
	host.statuses = [ServerStatus{ id: 1, name: 'rust'.to_owned(), worktree: u64(20) },
		ServerStatus{ id: 2, name: 'rust'.to_owned(), worktree: u64(99) },
		ServerStatus{ id: 3, name: 'rust'.to_owned() }]
	host.provider_ids = [u64(2), 3]
	host.provider_commands = [['two'.to_owned()], ['three'.to_owned()]]
	host.worktree = VisibleWorktree{ id: 20, visible: true }
	mut iter := available_commands(&buffer, &project, mut host)
	assert iter.next(mut host) or { panic('missing') }.command == 'three'
	assert host.provider_calls == [u64(1), 3]
	host.worktree = VisibleWorktree{ id: 20, visible: false }
	host.provider_calls.clear()
	mut hidden := available_commands(&buffer, &project, mut host)
	assert hidden.next(mut host) or { panic('missing') }.command == 'two'
	assert host.provider_calls == [u64(1), 2]
	host.has_language = false
	host.provider_calls.clear()
	mut missing := available_commands(&buffer, &project, mut host)
	assert missing.next(mut host) == none
	assert host.provider_calls.len == 0
}

fn test_registration_toggle_active_buffer_and_modal_order() {
	mut host := make_host()
	workspace := handle(1)
	init(mut host)
	WorkspaceObserver{}.workspace_created(&workspace, mut host)
	assert host.observed == 1 && host.registered == 1
	assert active_buffer(&workspace, mut host) or { panic('missing') }.get().id == 3
	host.singleton = false
	assert active_buffer(&workspace, mut host) or { panic('missing') }.get().id == 8
	host.active_fallback = false
	assert !CommandActionRenderer{}.render(&workspace, mut host)
	host.active_fallback = true
	host.statuses = [ServerStatus{ id: 1, name: 'rust'.to_owned() },
		ServerStatus{ id: 2, name: 'rust'.to_owned() }]
	host.provider_ids = [u64(1), 2]
	host.provider_commands = [['z'.to_owned(), 'a'.to_owned(), 'a'.to_owned()], ['b'.to_owned()]]
	assert CommandActionRenderer{}.render(&workspace, mut host)
	assert host.provider_calls == [u64(1)]
	WorkspaceToggle{}.invoke(&workspace, mut host)
	assert host.modal_commands.len == 3
	assert host.modal_commands[0].command == 'a'
	assert host.modal_commands[1].command == 'z'
	assert host.installed == 1
	host.has_editor = false
	assert active_buffer(&workspace, mut host) == none
}

fn test_argument_stream_trims_unicode_and_falls_back_whole_text() {
	mut host := make_host()
	selector := handle(1)
	d := make_delegate(&selector)
	host.text = '\t\u2003\n'.to_owned()
	assert d.parse_arguments(mut host).len == 0
	assert host.parse_calls == 0
	host.text = '\u200342 true {"key":"value"}\u3000'.to_owned()
	values := d.parse_arguments(mut host)
	assert values.len == 3
	assert host.parsed_text == '42 true {"key":"value"}'
	host.text = '  42 invalid  '.to_owned()
	fallback := d.parse_arguments(mut host)
	assert fallback.len == 1
	assert fallback[0].str() == '42 invalid'
}

fn test_selection_match_footer_and_focus_render_properties() {
	mut host := make_host()
	entity := handle(1)
	mut d := make_delegate(&entity)
	assert name() == 'lsp command selector'
	assert d.placeholder_text() == 'Select a language server command…'
	assert d.match_count() == 0 && !d.can_select(0)
	d.matches = example_matches()
	d.set_selected_index(1)
	assert d.selected_index() == 1 && d.can_select(1) && !d.can_select(2)
	row := d.render_match(1, true) or { panic('missing') }
	assert row.inset && row.sparse && row.selected && !row.disabled
	assert row.text == 'beta' && row.positions == [0] && row.server_label == 'rust'
	assert d.render_match(2, false) == none
	host.focused = 4
	assert d.has_another_open_menu(mut host)
	footer := d.render_footer(mut host)
	assert footer.vertical && footer.padding_units == 2 && footer.top_border_units == 1
	assert footer.label == 'Arguments' && footer.hint == 'to switch focus' && footer.status == none
	view := new(&entity, handle(10), example_commands(), mut host)
	assert host.placeholder == 'JSON arguments (42, {"key": "value"}, …) or plain text for one string'
	view.toggle_arguments_focus(mut host)
	assert host.focused == 5
	view.toggle_arguments_focus(mut host)
	assert host.focused == 4
	assert view.focus_handle(mut host).get().id == 5
	rendered := view.render()
	assert rendered.vertical && rendered.key_context == 'LspCommandSelector'
}

fn test_empty_match_task_retains_candidates_then_releases_them() {
	mut host := make_host()
	selector := handle(1)
	picker := handle(5)
	mut d := make_delegate(&selector)
	assert d.candidates.strong_count() == 1
	mut task := d.update_matches(''.to_owned(), &picker, mut host)
	assert d.candidates.strong_count() == 2
	completion := complete_match_task(mut task) or { panic('missing') }
	assert d.candidates.strong_count() == 1
	finish_matches(mut d, &picker, completion, mut host)
	assert picker.strong_count() == 1
	assert d.matches.len == 2 && d.matches[1].candidate_id == 1
	assert d.matches[0].positions.len == 0 && d.matches[0].score == 0
	assert d.selected == 0 && host.resets == 1 && host.notified == 1 && host.fuzzy_calls == 0
	assert complete_match_task(mut task) == none
}

fn test_fuzzy_task_parameters_cancellation_and_identity_guard() {
	mut host := make_host()
	selector := handle(1)
	picker := handle(5)
	other := handle(6)
	mut d := make_delegate(&selector)
	mut task := d.update_matches('bt'.to_owned(), &picker, mut host)
	assert host.fuzzy_query == 'bt' && host.fuzzy_parameters == [0, 1, 100, 0]
	completion := complete_match_task(mut task) or { panic('missing') }
	assert host.match_drops.load() == 1 && d.candidates.strong_count() == 1
	finish_matches(mut d, &other, completion, mut host)
	assert picker.strong_count() == 1 && other.strong_count() == 1
	assert host.notified == 0 && d.matches.len == 0
	mut cancelled := d.update_matches('x'.to_owned(), &picker, mut host)
	assert d.candidates.strong_count() == 2
	cancelled.drop()
	assert host.match_drops.load() == 2 && d.candidates.strong_count() == 1
}

fn test_confirm_invalid_selection_and_running_guard() {
	mut host := make_host()
	selector := handle(1)
	picker := handle(5)
	mut d := make_delegate(&selector)
	d.confirm(&picker, mut host)
	assert host.commands.len == 0
	d.matches = [StringMatch{ candidate_id: 99 }]
	d.confirm(&picker, mut host)
	assert host.commands.len == 0
	d.matches = example_matches()
	d.confirm(&picker, mut host)
	assert d.is_executing() && !d.can_select(0)
	assert d.render_match(0, false) or { panic('missing') }.disabled
	footer := d.render_footer(mut host)
	assert footer.status or { '' } == 'Executing command…' && footer.status_muted
	d.confirm(&picker, mut host)
	assert host.commands.len == 1 && host.read_only == [true]
	mut task := host.take_execution()
	task.drop()
	d.drop()
	assert host.cancel_drops.load() == 1 && host.execute_drops.load() == 1
}

fn test_success_completion_logs_unlocks_notifies_and_dismisses_in_order() {
	mut host := make_host()
	selector := handle(1)
	picker := handle(5)
	mut d := make_delegate(&selector)
	d.matches = example_matches()
	d.selected = 1
	host.text = 'plain text'.to_owned()
	d.confirm(&picker, mut host)
	assert host.server_ids == [u64(7)] && host.commands == ['beta'] && host.argument_counts == [1]
	mut task := host.take_execution()
	completion := complete_execution_task(mut task, mut host) or { panic('missing') }
	assert host.execute_drops.load() == 1
	finish_execution(mut d, &picker, completion, mut host)
	assert picker.strong_count() == 1 && selector.strong_count() == 1
	assert host.logs == ['LSP command beta returned {"ok":true}']
	assert host.read_only == [true, false] && !d.is_executing() && d.can_select(0)
	assert host.order == ['lock', 'notify', 'unlock', 'notify', 'dismiss']
	assert host.cancel_drops.load() == 1
}

fn test_failure_completion_keeps_modal_open_and_allows_retry() {
	mut host := make_host()
	selector := handle(1)
	picker := handle(5)
	mut d := make_delegate(&selector)
	d.matches = example_matches()
	host.failure = true
	d.confirm(&picker, mut host)
	mut task := host.take_execution()
	completion := complete_execution_task(mut task, mut host) or { panic('missing') }
	finish_execution(mut d, &picker, completion, mut host)
	assert host.errors == ['Failed to execute LSP command alpha: outer: inner']
	assert host.dismissals == 0 && d.can_select(0)
	footer := d.render_footer(mut host)
	assert footer.status_error && !footer.status_muted
	assert footer.status or { '' } == host.errors[0]
	host.failure = false
	host.with_result = false
	d.confirm(&picker, mut host)
	mut retry := host.take_execution()
	done := complete_execution_task(mut retry, mut host) or { panic('missing') }
	finish_execution(mut d, &picker, done, mut host)
	assert host.logs.len == 0 && host.dismissals == 1 && host.cancel_drops.load() == 2
}

fn retained_picker(selector &arc.Arc[NativeHandle], mut host Host) arc.Arc[NativeHandle] {
	view := new(selector, handle(10), example_commands(), mut host)
	return view.picker.clone()
}

fn test_picker_retains_delegate_after_selector_value_is_dropped() {
	mut host := make_host()
	selector := handle(1)
	mut retained := retained_picker(&selector, mut host)
	weak := host.args_weak[0].clone()
	assert_native_alive(&weak)
	assert retained.strong_count() == 1
	retained.drop()
	assert weak.upgrade() == none
}

fn assert_native_alive(weak &arc.Weak[NativeHandle]) {
	value := weak.upgrade() or { panic('expected live native handle') }
	assert value.get().id == 4
}
