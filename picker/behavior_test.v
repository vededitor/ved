module picker

import sync.arc

struct Counter {
mut:
	releases int
}

fn release_handle(id u64) {
	mut counter := unsafe { &Counter(voidptr(id)) }
	counter.releases++
}

struct LeaseState {
mut:
	ready    bool
	releases int
	polls    int
	fail     bool
}

fn release_lease(id u64) {
	mut state := unsafe { &LeaseState(voidptr(id)) }
	state.releases++
}

fn poll_lease(resource &NativeResource) !bool {
	mut state := unsafe { &LeaseState(voidptr(resource.id)) }
	state.polls++
	if state.fail { return error('fixture task failed') }
	return state.ready
}

struct NativeRecord {
	op     NativeOp
	object u64
	other  u64
	text   string
	count  int
	index  int
	flag   bool
	scalar f32
	layout ?PreviewLayout
	offset ScrollOffset
	action Action
}

struct DelegateRecord {
	method     DelegateMethod
	index      int
	query      string
	secondary  bool
	horizontal bool
	timeout_ms u64
}

struct Fixture {
mut:
	handles           []Object
	counters          []arc.Arc[picker.Counter]
	texts             []TextOwner
	leases            []arc.Arc[picker.LeaseState]
	runners           []arc.Arc[picker.LeaseState]
	jobs              []WeakMatchJob
	head_listeners    []HeadListener
	calls             []NativeRecord
	delegated         []DelegateRecord
	preview_updates   []Object
	backend_releases  int
	delegate_releases int
	count             int = 5
	index             int = 1
	blocked           []int
	separators        []int
	selected          map[int]bool
	query             string
	history           ?string
	completion        ?string
	child             ?string
	parent            ?string
	confirm_query     ?string
	supports          bool
	select_on_hover   bool = true
	should_dismiss    bool = true
	another_menu      bool
	menu_focused      bool
	menu_deployed     bool
	window_active     bool = true
	finalized         bool
	effect            bool
	preview_data      bool
	custom_footer     bool
	footer_actions    []PickerAction
	custom_checkbox   bool
	missing_match     bool
	clamp             bool
	persisted_layout  ?PreviewLayout
	shapes            map[int]Shape
	fail_ops          []NativeOp
	fail_schedule     bool
	offset            ScrollOffset = ScrollOffset{ item_index: 3, offset: 0.75 }
	reentered         int
}

fn fixture() arc.Arc[picker.Fixture] {
	mut handles := []Object{}
	mut counters := []arc.Arc[picker.Counter]{}
	for index in 0 .. 16 {
		counter := arc.new(Counter{})
		handles << new_object(NativeResource{ id: unsafe { u64(voidptr(counter.get())) }, release: release_handle }, u64(index + 1))
		counters << counter
	}
	return arc.new(Fixture{ handles: handles, counters: counters, texts: [shared_text('Choose an entry')] })
}

fn state_for(resource &NativeResource) &Fixture { return unsafe { &Fixture(voidptr(resource.id)) } }

fn release_backend(id u64) {
	mut state := unsafe { &Fixture(voidptr(id)) }
	for state.preview_updates.len > 0 { drop_owned(state.preview_updates.pop()) }
	state.backend_releases++
}

fn release_delegate(id u64) {
	mut state := unsafe { &Fixture(voidptr(id)) }
	state.delegate_releases++
}

fn fixture_backend(state &arc.Arc[picker.Fixture]) Backend {
	return Backend{ resource: NativeResource{ id: unsafe { u64(voidptr(state.get())) }, release: release_backend }, call: native_call, bind_head: bind_head, schedule: schedule_job }
}

fn all_overrides() []DelegateMethod {
	return [.separators_after_indices, .can_select, .select_on_hover, .selected_index_changed,
		.select_history, .finalize_update_matches, .confirm_update_query, .supports_multi_select,
		.is_item_selected, .toggle_item_selected, .selected_item_count, .clear_selection,
		.confirm_multi, .confirm_input, .should_dismiss, .confirm_completion, .select_child,
		.select_parent, .has_another_open_menu, .try_get_preview_data_for_match,
		.preview_layout_changed, .render_match_with_checkbox, .render_footer, .actions_menu]
}

fn fixture_delegate(state &arc.Arc[picker.Fixture], defaults bool) Delegate {
	return Delegate{
		resource:   NativeResource{ id: unsafe { u64(voidptr(state.get())) }, release: release_delegate }
		name_value: 'fixture'
		overrides:  if defaults {
			[]DelegateMethod{}
		} else {
			all_overrides()
		}
		call:       delegate_call
	}
}

fn fixture_picker(state &arc.Arc[picker.Fixture], config Config) !Picker {
	return new_picker(fixture_delegate(state, false), fixture_backend(state), config)
}

fn bind_head(resource &NativeResource, _ u64, listener HeadListener) ! {
	mut state := unsafe { state_for(resource) }
	state.head_listeners << listener
}

fn schedule_job(resource &NativeResource, job WeakMatchJob) !NativeResource {
	mut state := unsafe { state_for(resource) }
	if state.fail_schedule { return error('fixture scheduling failed') }
	state.jobs << job
	lease := arc.new(LeaseState{})
	id := unsafe { u64(voidptr(lease.get())) }
	state.runners << lease
	return NativeResource{ id: id, release: release_lease }
}

fn native_call(resource &NativeResource, call &NativeCall) !NativeReply {
	mut state := unsafe { state_for(resource) }
	state.calls << NativeRecord{ op: call.op, object: call.object, other: call.other, text: call.text.clone(), count: call.count, index: call.index, flag: call.flag, scalar: call.scalar, layout: call.layout, offset: call.offset, action: call.action }
	if call.op in state.fail_ops { return error('fixture ${call.op} failed') }
	match call.op {
		.new_editor_head, .new_empty_head {
			return NativeReply{ objects: [state.handles[0].clone()] }
		}
		.with_editor_head {
			return NativeReply{ objects: [state.handles[int(call.object) - 1].clone()] }
		}
		.new_uniform_scroll { return NativeReply{ objects: [state.handles[1].clone()] } }
		.new_list_state { return NativeReply{ objects: [state.handles[2].clone()] } }
		.new_actions_menu { return NativeReply{ objects: [state.handles[3].clone()] } }
		.head_focus_handle { return NativeReply{ objects: [state.handles[4].clone()] } }
		.editor_text { return NativeReply{ text: state.query.clone() } }
		.editor_set_text { state.query = call.text.clone() }
		.menu_is_focused { return NativeReply{ boolean: state.menu_focused } }
		.menu_is_deployed { return NativeReply{ boolean: state.menu_deployed } }
		.window_is_active { return NativeReply{ boolean: state.window_active } }
		.load_preview_layout { return NativeReply{ layout: state.persisted_layout } }
		.load_shape {
			key := if value := call.layout { int(value) } else { -1 }
			if key in state.shapes { return NativeReply{ shape: state.shapes[key] } }
		}
		.size_bounds_default {
			return NativeReply{ size_bounds: SizeBounds{ max_width: viewport(0.95), max_height: RelativeSize{ viewport_fraction: 0.95, rems: -9.5 }, min_results: Size{ width: 17.5, height: 20 }, min_preview: Size{ width: 8, height: 6 } } }
		}
		.shape_would_clamp_width { return NativeReply{ boolean: state.clamp } }
		.shape_results_position {
			return NativeReply{
				position: PositionAndShape{
					left:  40
					right: if (call.layout or { PreviewLayout.hidden }) == .below {
						f32(440)
					} else {
						f32(340)
					}
				}
			}
		}
		.preview_update {
			assert call.objects.len == 1
			for state.preview_updates.len > 0 { drop_owned(state.preview_updates.pop()) }
			state.preview_updates << call.objects[0].clone()
		}
		.preview_clear {
			for state.preview_updates.len > 0 { drop_owned(state.preview_updates.pop()) }
		}
		.list_logical_scroll_top { return NativeReply{ offset: state.offset } }
		.list_reset { state.offset = ScrollOffset{} }
		.list_scroll_to { state.offset = call.offset }
		.uniform_top_index { return NativeReply{ count: 7 } }
		.is_scrolled_to_end { return NativeReply{ optional_boolean: true } }
		.spacing_base_04_rem { return NativeReply{ scalar: 0.25 } }
		.key_binding {
			return NativeReply{ objects: [state.handles[if call.action == .confirm { 9 } else { 8 }].clone()] }
		}
		else {}
	}
	return NativeReply{}
}

fn delegate_call(resource &NativeResource, view &Picker, request &DelegateRequest) !DelegateReply {
	mut state := unsafe { state_for(resource) }
	state.delegated << DelegateRecord{ method: request.method, index: request.index, query: request.query.clone(), secondary: request.secondary, horizontal: request.horizontal, timeout_ms: request.timeout_ms }
	match request.method {
		.match_count { return DelegateReply{ count: state.count } }
		.selected_index { return DelegateReply{ count: state.index } }
		.separators_after_indices { return DelegateReply{ indices: state.separators.clone() } }
		.can_select { return DelegateReply{ boolean: request.index !in state.blocked } }
		.set_selected_index, .set_hovered_index {
			state.index = request.index
			// Imported delegate callbacks can read the entity: no picker mutex
			// may remain locked while they execute.
			assert view.snapshot().reopenable
			state.reentered++
		}
		.select_on_hover { return DelegateReply{ boolean: state.select_on_hover } }
		.select_history { return DelegateReply{ optional_text: state.history } }
		.selected_index_changed {
			if state.effect { return DelegateReply{ objects: [state.handles[5].clone()] } }
		}
		.placeholder_text { return DelegateReply{ texts: [state.texts[0].clone()] } }
		.update_matches {
			lease := arc.new(LeaseState{})
			id := unsafe { u64(voidptr(lease.get())) }
			state.leases << lease
			return DelegateReply{ tasks: [Task{ resource: NativeResource{ id: id, release: release_lease }, poll: poll_lease }] }
		}
		.finalize_update_matches { return DelegateReply{ boolean: state.finalized } }
		.confirm_update_query { return DelegateReply{ optional_text: state.confirm_query } }
		.supports_multi_select { return DelegateReply{ boolean: state.supports } }
		.is_item_selected { return DelegateReply{ boolean: request.index in state.selected } }
		.toggle_item_selected {
			if request.index in state.selected {
				state.selected.delete(request.index)
			} else {
				state.selected[request.index] = true
			}
		}
		.selected_item_count { return DelegateReply{ count: state.selected.len } }
		.clear_selection, .confirm_multi { state.selected.clear() }
		.should_dismiss { return DelegateReply{ boolean: state.should_dismiss } }
		.has_another_open_menu { return DelegateReply{ boolean: state.another_menu } }
		.confirm_completion { return DelegateReply{ optional_text: state.completion } }
		.select_child { return DelegateReply{ optional_text: state.child } }
		.select_parent { return DelegateReply{ optional_text: state.parent } }
		.try_get_preview_data_for_match {
			if state.preview_data { return DelegateReply{ objects: [state.handles[6].clone()] } }
		}
		.render_footer {
			if state.custom_footer { return DelegateReply{elements: [Element{kind: .native, id: 'custom-footer'}]} }
		}
		.actions_menu { return DelegateReply{actions: state.footer_actions.clone()} }
		.render_match {
			if !state.missing_match {
				return DelegateReply{ elements: [Element{ kind: .native, id: 'match', index: request.index, selected: request.selected, objects: [state.handles[10].clone()] }] }
			}
		}
		.render_match_with_checkbox {
			if state.custom_checkbox {
				return DelegateReply{ elements: [Element{ kind: .hflex, id: 'custom', children: [request.elements[0].clone()] }] }
			}
		}
		.confirm, .confirm_input, .dismissed, .preview_layout_changed {}
		else { return error('unexpected fixture delegate call ${request.method}') }
	}
	return DelegateReply{}
}

fn calls(state &Fixture, op NativeOp) int {
	mut count := 0
	for index in 0 .. state.calls.len { if state.calls[index].op == op { count++ } }
	return count
}

fn delegated(state &Fixture, method DelegateMethod) int {
	mut count := 0
	for index in 0 .. state.delegated.len { if state.delegated[index].method == method { count++ } }
	return count
}

fn poll_job(state &Fixture, index int) !bool {
	if job := state.jobs[index].upgrade() {
		defer { drop_owned(job) }
		return job.poll()
	}
	return true
}

fn complete_job(state &Fixture, index int) ! {
	mut lease := unsafe { state.leases[index].get() }
	lease.ready = true
	assert poll_job(state, index)!
}

fn finish_fixture(state &arc.Arc[picker.Fixture]) {
	mut inner := unsafe { state.get() }
	for inner.head_listeners.len > 0 { drop_owned(inner.head_listeners.pop()) }
	for inner.jobs.len > 0 { drop_owned(inner.jobs.pop()) }
	assert inner.backend_releases == 1, 'backend release count ${inner.backend_releases}'
	assert inner.delegate_releases == 1, 'delegate release count ${inner.delegate_releases}'
	for index in 0 .. inner.leases.len {
		assert inner.leases[index].get().releases == 1, 'delegate task ${index} released ${inner.leases[index].get().releases} times'
	}
	for index in 0 .. inner.runners.len {
		assert inner.runners[index].get().releases == 1, 'runner ${index} released ${inner.runners[index].get().releases} times'
	}
	for index in 0 .. inner.handles.len {
		assert inner.handles[index].strong_count() == 1, 'handle ${index + 1}: ${inner.handles[index].strong_count()}'
	}
	assert inner.texts[0].strong_count() == 1
	for inner.handles.len > 0 { drop_owned(inner.handles.pop()) }
	for index in 0 .. inner.counters.len {
		assert inner.counters[index].get().releases == 1
	}
}

fn test_construction_defaults_and_delegate_defaults() {
	state := fixture()
	defaults_view := new_picker(fixture_delegate(&state, true), fixture_backend(&state), Config{}) or { panic(err) }
	assert defaults_view.strong_count() == 1
	assert state.get().handles[0].strong_count() == 2
	assert state.get().handles[1].strong_count() == 2
	assert state.get().handles[3].strong_count() == 2
	assert state.get().texts[0].strong_count() == 1
	snapshot := defaults_view.snapshot()
	assert snapshot.default_shape.width == rems(34)
	assert snapshot.default_shape.height == rems(24)
	assert snapshot.size_bounds.min_results.width == 34
	assert !snapshot.show_scrollbar && snapshot.reopenable && !defaults_view.is_resizable()
	assert defaults_view.live_shape_uses_hidden_default() && !defaults_view.fill_height()
	assert defaults_view.draws_own_container() && snapshot.pending_update
	assert ((defaults_view.delegate().no_matches_text(&defaults_view) or { panic(err) }).value or { '' }) == 'No matches'
	assert (defaults_view.delegate().editor_position(&defaults_view) or { panic(err) }) == .start
	assert (defaults_view.delegate().documentation_aside_index(&defaults_view) or { panic(err) }).value == none
	assert (defaults_view.delegate().searchbar_trailer(&defaults_view) or { panic(err) }).len == 0
	assert (defaults_view.delegate().render_header(&defaults_view) or { panic(err) }).len == 0
	assert (defaults_view.delegate().render_footer(&defaults_view) or { panic(err) }).len == 0
	assert (defaults_view.delegate().actions_menu(&defaults_view) or { panic(err) }).len == 0
	assert (defaults_view.delegate().documentation_aside(&defaults_view) or { panic(err) }).len == 0
	assert (defaults_view.delegate().render_editor(&defaults_view, &state.get().handles[0]) or { panic(err) }).len == 0
	indicator := defaults_view.render_multi_select_indicator(2, false)
	assert (defaults_view.delegate().render_match_with_checkbox(&defaults_view, 2, false, indicator) or { panic(err) }).len == 0
	defaults_view.set_hovered_index(3) or { panic(err) }
	assert state.get().index == 3
	defaults_view.toggle_multi_select() or { panic(err) }
	defaults_view.multi_select_next() or { panic(err) }
	assert calls(state.get(), .propagate_action) == 2
	defaults_view.confirm_input(ConfirmInput{}) or { panic(err) }
	defaults_view.confirm_completion() or { panic(err) }
	defaults_view.select_child() or { panic(err) }
	defaults_view.select_parent() or { panic(err) }
	assert calls(state.get(), .propagate_action) == 5
	defaults_view.cancel() or { panic(err) }
	assert delegated(state.get(), .dismissed) == 1
	drop_owned(defaults_view)
	finish_fixture(&state)
}

fn test_selection_wrap_skip_history_and_effects() {
	state := fixture()
	mut inner := unsafe { state.get() }
	inner.blocked = [0, 2, 4]
	inner.effect = true
	inner.preview_data = true
	inner.persisted_layout = .right
	selection_view := fixture_picker(&state, Config{ preview_backends: [inner.handles[7].clone()] }) or { panic(err) }
	selection_view.select_next() or { panic(err) }
	assert inner.index == 3
	selection_view.select_next() or { panic(err) }
	assert inner.index == 1
	selection_view.select_previous() or { panic(err) }
	assert inner.index == 3
	selection_view.select_first() or { panic(err) }
	assert inner.index == 1
	selection_view.select_last() or { panic(err) }
	assert inner.index == 3
	selection_view.set_selected_index(2, none, true) or { panic(err) }
	assert inner.index == 3
	inner.blocked = [0, 1, 2, 3, 4]
	selection_view.set_selected_index(0, .down, true) or { panic(err) }
	selection_view.set_selected_index(4, .up, true) or { panic(err) }
	assert inner.index == 3
	inner.blocked = []int{}
	before_scroll := calls(inner, .uniform_scroll_nearest)
	selection_view.set_hovered_index(4) or { panic(err) }
	assert inner.index == 4 && calls(inner, .uniform_scroll_nearest) == before_scroll
	selection_view.cycle_selection() or { panic(err) }
	assert inner.index == 0
	inner.history = 'past query'
	before_notify := calls(inner, .notify)
	selection_view.editor_move_down() or { panic(err) }
	assert inner.query == 'past query' && inner.index == 0 && calls(inner, .notify) == before_notify
	selection_view.editor_move_up() or { panic(err) }
	inner.history = none
	inner.count = 0
	selection_view.select_next() or { panic(err) }
	selection_view.select_previous() or { panic(err) }
	selection_view.select_first() or { panic(err) }
	selection_view.select_last() or { panic(err) }
	assert calls(inner, .run_selected_effect) == 7
	assert inner.reentered == 7
	drop_owned(selection_view)
	finish_fixture(&state)
}

fn test_pending_tasks_cancel_before_and_after_poll_and_weak_lifetime() {
	state := fixture()
	pending_view := fixture_picker(&state, Config{}) or { panic(err) }
	weak := pending_view.downgrade()
	assert pending_view.strong_count() == 1
	pending_view.update_matches('second') or { panic(err) }
	assert state.get().leases[0].get().releases == 1
	assert state.get().runners[0].get().releases == 1
	assert state.get().jobs[0].upgrade() == none
	assert !(poll_job(state.get(), 1) or { panic(err) })
	assert state.get().leases[1].get().polls == 1
	pending_view.update_matches('third') or { panic(err) }
	assert state.get().leases[1].get().releases == 1
	assert state.get().runners[1].get().releases == 1
	drop_owned(pending_view)
	assert weak.upgrade() == none
	assert state.get().leases[2].get().releases == 1
	assert state.get().runners[2].get().releases == 1
	assert state.get().jobs[2].upgrade() == none
	drop_owned(weak)
	finish_fixture(&state)
}

fn test_deferred_confirm_normal_secondary_and_completed_asymmetry() {
	state := fixture()
	mut inner := unsafe { state.get() }
	confirm_view := fixture_picker(&state, Config{}) or { panic(err) }
	assert inner.delegated.last().method == .finalize_update_matches && inner.delegated.last().timeout_ms == 4
	confirm_view.confirm() or { panic(err) }
	assert (confirm_view.snapshot().confirm_on_update or { panic('missing pending confirmation') }) == false
	assert delegated(inner, .confirm) == 0
	complete_job(inner, 0) or { panic(err) }
	assert delegated(inner, .confirm) == 1 && !confirm_view.snapshot().pending_update
	assert confirm_view.snapshot().confirm_on_update == none
	confirm_view.update_matches('secondary') or { panic(err) }
	confirm_view.secondary_confirm() or { panic(err) }
	assert (confirm_view.snapshot().confirm_on_update or { panic('missing pending confirmation') }) == true
	complete_job(inner, 1) or { panic(err) }
	assert inner.delegated.last().method == .confirm && inner.delegated.last().secondary
	confirm_view.update_matches('synchronous secondary') or { panic(err) }
	inner.finalized = true
	confirm_view.secondary_confirm() or { panic(err) }
	assert confirm_view.snapshot().pending_update && inner.leases[2].get().releases == 0
	confirm_view.confirm() or { panic(err) }
	assert !confirm_view.snapshot().pending_update && inner.leases[2].get().releases == 1
	assert inner.delegated[inner.delegated.len - 2].method == .confirm_update_query
	drop_owned(confirm_view)
	finish_fixture(&state)
}

fn test_scroll_preservation_clear_preview_and_optional_end() {
	state := fixture()
	mut inner := unsafe { state.get() }
	scroll_view := fixture_picker(&state, Config{ container: .list, preview_backends: [inner.handles[7].clone()] }) or { panic(err) }
	inner.offset = ScrollOffset{ item_index: 3, offset: 0.75 }
	scroll_view.update_matches_with_options('keep offset', .preserve_offset) or { panic(err) }
	assert inner.offset == ScrollOffset{ item_index: 3, offset: 0.75 }
	complete_job(inner, 1) or { panic(err) }
	assert inner.offset == ScrollOffset{ item_index: 3, offset: 0.75 }
	assert (scroll_view.logical_scroll_top_index() or { panic(err) }) == 3
	assert (scroll_view.is_scrolled_to_end() or { panic(err) }).value or { false }
	inner.count = 0
	scroll_view.matches_updated(.preserve_offset) or { panic(err) }
	assert calls(inner, .preview_clear) == 1
	assert calls(inner, .list_scroll_to) == 3
	drop_owned(scroll_view)
	finish_fixture(&state)
}

fn test_multi_selection_and_query_confirm_routing() {
	state := fixture()
	mut inner := unsafe { state.get() }
	inner.supports = true
	multi_view := fixture_picker(&state, Config{}) or { panic(err) }
	multi_view.toggle_multi_select() or { panic(err) }
	assert multi_view.snapshot().select_instead_of_open
	multi_view.handle_click(2, false) or { panic(err) }
	assert 2 in inner.selected && delegated(inner, .confirm) == 0
	multi_view.do_confirm(true) or { panic(err) }
	assert inner.selected.len == 0 && !multi_view.snapshot().select_instead_of_open
	assert delegated(inner, .confirm_multi) == 1
	multi_view.handle_click(3, true) or { panic(err) }
	assert 3 in inner.selected && multi_view.snapshot().select_instead_of_open
	multi_view.toggle_multi_select() or { panic(err) }
	assert inner.selected.len == 0
	multi_view.multi_select_next() or { panic(err) }
	assert 3 in inner.selected && inner.index == 4
	multi_view.cancel() or { panic(err) }
	assert inner.selected.len == 0 && !multi_view.snapshot().select_instead_of_open
	inner.should_dismiss = false
	multi_view.cancel() or { panic(err) }
	assert delegated(inner, .dismissed) == 1
	inner.confirm_query = 'directory/'
	inner.blocked = [0]
	multi_view.do_confirm(false) or { panic(err) }
	assert inner.query == 'directory/' && inner.index == 1
	inner.confirm_query = none
	multi_view.handle_click(4, false) or { panic(err) }
	assert delegated(inner, .confirm) == 1
	before := delegated(inner, .set_selected_index)
	multi_view.handle_click(0, false) or { panic(err) }
	assert delegated(inner, .set_selected_index) == before
	multi_view.confirm_input(ConfirmInput{ secondary: true }) or { panic(err) }
	assert inner.delegated.last().method == .confirm_input && inner.delegated.last().secondary
	drop_owned(multi_view)
	finish_fixture(&state)
}

fn fixture_constructor(state &arc.Arc[picker.Fixture], index int) !Picker {
	match index {
		0 { return uniform_list(fixture_delegate(state, false), fixture_backend(state)) }
		1 {
			return uniform_list_with_preview(fixture_delegate(state, false), fixture_backend(state), state.get().handles[7].clone())
		}
		2 {
			return list_with_preview(fixture_delegate(state, false), fixture_backend(state), state.get().handles[7].clone())
		}
		3 {
			return list_with_preview_and_query_editor(fixture_delegate(state, false), fixture_backend(state), state.get().handles[7].clone(), state.get().handles[11].clone())
		}
		4 {
			return nonsearchable_uniform_list(fixture_delegate(state, false), fixture_backend(state))
		}
		5 { return nonsearchable_list(fixture_delegate(state, false), fixture_backend(state)) }
		else { return list(fixture_delegate(state, false), fixture_backend(state)) }
	}
}

fn test_all_constructor_paths_and_owned_builder_chain() {
	for index in 0 .. 7 {
		state := fixture()
		constructor_view := fixture_constructor(&state, index) or { panic(err) }
		assert constructor_view.strong_count() == 1
		assert constructor_view.snapshot().head_kind == if index in [4, 5] {
			HeadKind.empty
		} else {
			HeadKind.editor
		}
		assert constructor_view.snapshot().container_kind == if index in [2, 3, 5, 6] {
			ContainerKind.list
		} else {
			ContainerKind.uniform_list
		}
		assert constructor_view.is_resizable() == (index in [1, 2, 3])
		if index == 3 {
			assert state.get().handles[11].strong_count() == 2
		}
		drop_owned(constructor_view)
		finish_fixture(&state)
		drop_owned(state)
	}
	state := fixture()
	constructor_view := ((fixture_picker(&state, Config{ container: .list }) or { panic(err) }).initial_width(rems(42)).max_height(rems(30)).show_scrollbar(true).list_measure_all() or { panic(err) }).reopenable(false) or { panic(err) }
	assert constructor_view.strong_count() == 1
	assert constructor_view.snapshot().shape.centered.width == rems(42)
	assert constructor_view.snapshot().shape.centered.height == rems(30)
	assert constructor_view.snapshot().size_bounds.min_results.width == 42
	assert constructor_view.snapshot().show_scrollbar && !constructor_view.snapshot().reopenable
	assert calls(state.get(), .list_measure_all) == 1
	assert calls(state.get(), .deregister_reopenable) == 1
	constructor_view.focus() or { panic(err) }
	assert calls(state.get(), .focus) == 1
	drop_owned(constructor_view)
	finish_fixture(&state)
}

fn test_persisted_shape_preview_auto_layout_and_builder_defaults() {
	state := fixture()
	mut inner := unsafe { state.get() }
	inner.preview_data = true
	preview_view := (fixture_picker(&state, Config{ preview_backends: [inner.handles[7].clone()] }) or { panic(err) }).initial_width(rems(40)).max_height(rems(28))
	assert preview_view.live_shape_uses_hidden_default()
	preview_view.set_preview_right() or { panic(err) }
	assert (preview_view.preview_layout() or { panic('missing preview') }) == .right
	assert preview_view.fill_height() && preview_view.snapshot().shape.centered.width == viewport(0.6)
	assert calls(inner, .preview_update) == 1
	assert inner.handles[6].strong_count() == 2
	assert !preview_view.snapshot().shape_loaded_from_persistence
	inner.clamp = true
	assert preview_view.is_auto_vertical() or { panic(err) }
	assert ((preview_view.rendered_preview_layout() or { panic(err) }).value or { panic('missing layout') }) == .below
	assert (preview_view.results_width() or { panic(err) }) == 400
	preview_view.set_preview_below() or { panic(err) }
	assert !(preview_view.is_auto_vertical() or { panic(err) })
	assert calls(inner, .preview_update) == 1
	preview_view.toggle_preview_visible() or { panic(err) }
	assert !preview_view.fill_height()
	assert preview_view.snapshot().shape.centered.width == rems(40)
	assert preview_view.snapshot().shape.centered.height == rems(28)
	inner.fail_ops = [.load_shape]
	preview_view.toggle_preview() or { panic(err) }
	assert calls(inner, .log_error) == 1
	assert (preview_view.preview_layout() or { panic('missing preview') }) == .right
	assert preview_view.snapshot().shape.centered.width == viewport(0.6)
	drop_owned(preview_view)
	finish_fixture(&state)
	other := fixture()
	mut stored := unsafe { other.get() }
	stored.persisted_layout = .right
	stored.shapes[int(PreviewLayout.right)] = Shape{ kind: .resizing, position: PositionAndShape{ left: 10, right: 700, top: 12, bottom: 500, preview: 350 } }
	persisted := (fixture_picker(&other, Config{ preview_backends: [stored.handles[7].clone()] }) or { panic(err) }).initial_width(rems(44)).max_height(rems(31))
	assert persisted.snapshot().shape_loaded_from_persistence
	assert persisted.snapshot().shape.kind == .resizing
	assert persisted.snapshot().shape.position.right == 700
	persisted.set_preview_hidden() or { panic(err) }
	assert persisted.snapshot().shape.centered.width == rems(44)
	assert persisted.snapshot().shape_loaded_from_persistence && !persisted.live_shape_uses_hidden_default()
	drop_owned(persisted)
	finish_fixture(&other)
}

fn test_editor_query_actions_focus_and_blur_policy() {
	state := fixture()
	mut inner := unsafe { state.get() }
	editor_entity := fixture_picker(&state, Config{}) or { panic(err) }
	typed_query := 'typed'.clone()
	editor_entity.set_query(&typed_query) or { panic(err) }
	assert typed_query == 'typed'
	assert (editor_entity.query() or { panic(err) }) == 'typed'
	assert inner.leases.len == 1
	inner.head_listeners[0].dispatch(.buffer_edited) or { panic(err) }
	assert inner.leases.len == 2 && delegated(inner, .update_matches) == 2
	editor_entity.select_query() or { panic(err) }
	editor_entity.refresh_placeholder() or { panic(err) }
	assert calls(inner, .editor_select_all) == 1 && calls(inner, .editor_set_placeholder) == 1
	assert inner.texts[0].strong_count() == 1
	inner.completion = 'complete'
	inner.child = 'child/'
	inner.parent = '../'
	editor_entity.dispatch_action(.confirm_completion, false) or { panic(err) }
	assert inner.query == 'complete'
	editor_entity.dispatch_action(.select_child, false) or { panic(err) }
	assert inner.query == 'child/'
	editor_entity.dispatch_action(.select_parent, false) or { panic(err) }
	assert inner.query == '../'
	editor_entity.toggle_actions_menu() or { panic(err) }
	assert calls(inner, .menu_toggle) == 1
	inner.menu_focused = true
	editor_entity.on_editor_event(.blurred) or { panic(err) }
	inner.menu_focused = false
	inner.menu_deployed = true
	editor_entity.on_editor_event(.blurred) or { panic(err) }
	inner.menu_deployed = false
	inner.another_menu = true
	editor_entity.on_editor_event(.blurred) or { panic(err) }
	inner.another_menu = false
	inner.window_active = false
	editor_entity.on_editor_event(.blurred) or { panic(err) }
	assert delegated(inner, .dismissed) == 0
	inner.window_active = true
	editor_entity.on_editor_event(.blurred) or { panic(err) }
	assert delegated(inner, .dismissed) == 1
	drop_owned(editor_entity)
	finish_fixture(&state)
	empty_state := fixture()
	empty := (fixture_picker(&empty_state, Config{ head: .empty }) or { panic(err) }).embedded()
	assert !empty.draws_own_container() && !empty.is_resizable()
	ignored_query := 'ignored'
	empty.set_query(&ignored_query) or { panic(err) }
	empty.select_query() or { panic(err) }
	empty.refresh_placeholder() or { panic(err) }
	assert (empty.query() or { panic(err) }) == ''
	assert calls(empty_state.get(), .editor_set_text) == 0
	empty.on_empty_head_blur() or { panic(err) }
	assert delegated(empty_state.get(), .dismissed) == 1
	drop_owned(empty)
	finish_fixture(&empty_state)
}

fn binding_index(element &Element, kind BindingKind) int {
	for index in 0 .. element.bindings.len {
		if element.bindings[index].kind == kind { return index }
	}
	return -1
}

fn test_row_rendering_tooltip_checkbox_callbacks_and_exact_lifetimes() {
	state := fixture()
	mut inner := unsafe { state.get() }
	inner.supports = true
	inner.separators = [2]
	row_view := fixture_picker(&state, Config{}) or { panic(err) }
	row_view.toggle_multi_select() or { panic(err) }
	row := row_view.render_element(2) or { panic(err) }
	assert row_view.strong_count() == 1
	assert row.kind == .div && row.id == 'item' && row.index == 2
	assert row.style.cursor_pointer && row.style.ghost_hover
	assert row.style.border_variant && row.style.border_bottom_1 && row.style.padding_y_px == -1
	assert row.children[0].kind == .canvas && row.children[0].style.absolute && row.children[0].style.full_size
	assert row.children[1].kind == .hflex && row.children[1].children.len == 2
	assert row.children[1].children[0].kind == .checkbox
	assert row.children[1].children[0].style.fill && row.children[1].children[0].style.elevation == .modal_surface
	assert inner.handles[4].strong_count() == 2
	assert inner.handles[10].strong_count() == 2
	tooltip := row.bindings[binding_index(&row, .tooltip)].dispatch(UiEvent{}) or { panic(err) }
	assert tooltip[0].style.gap == 2 && tooltip[0].children.len == 3
	assert tooltip[0].children[0].children[1].text == 'Select'
	assert tooltip[0].children[2].children[1].text == 'Open'
	assert tooltip[0].children[1].kind == .divider
	drop_owned(tooltip)
	before := calls(inner, .prevent_default)
	row.children[1].children[0].bindings[0].dispatch(UiEvent{}) or { panic(err) }
	assert 2 in inner.selected && calls(inner, .prevent_default) == before
	row.bindings[binding_index(&row, .right_mouse_up)].dispatch(UiEvent{ platform: true }) or { panic(err) }
	assert 2 !in inner.selected
	row.bindings[binding_index(&row, .hover)].dispatch(UiEvent{ hovered: true }) or { panic(err) }
	assert inner.index == 2
	tracker := row_view.bounds_tracker()
	bounds := Bounds{ origin: Point{ x: 4, y: 8 }, size: Size{ width: 200, height: 24 } }
	row.children[0].bindings[0].dispatch(UiEvent{ bounds: bounds }) or { panic(err) }
	assert (tracker.item_bounds(2) or { panic('missing row bounds') }) == bounds
	tracker.set_picker_bounds(bounds)
	assert (tracker.picker_bounds() or { panic('missing row_view bounds') }) == bounds
	weak := row_view.downgrade()
	drop_owned(row_view)
	assert weak.upgrade() == none
	assert inner.delegate_releases == 1 && inner.backend_releases == 0
	before_toggle := delegated(inner, .toggle_item_selected)
	row.bindings[binding_index(&row, .click)].dispatch(UiEvent{}) or { panic(err) }
	assert delegated(inner, .toggle_item_selected) == before_toggle
	row.children[0].bindings[0].dispatch(UiEvent{ bounds: Bounds{ size: Size{ width: 50 } } }) or { panic(err) }
	assert (tracker.item_bounds(2) or { panic('missing row bounds') }).size.width == 50
	drop_owned(row)
	drop_owned(tracker)
	drop_owned(weak)
	finish_fixture(&state)
}

fn test_custom_checkbox_headers_hover_and_virtual_list_processors() {
	state := fixture()
	mut inner := unsafe { state.get() }
	inner.supports = true
	inner.custom_checkbox = true
	inner.select_on_hover = false
	inner.blocked = [0]
	custom_view := fixture_picker(&state, Config{}) or { panic(err) }
	custom_view.toggle_multi_select() or { panic(err) }
	row := custom_view.render_element(1) or { panic(err) }
	assert !row.style.ghost_hover && row.children[1].id == 'custom'
	assert row.children[1].children[0].kind == .checkbox
	assert binding_index(&row, .hover) == -1
	row.bindings[binding_index(&row, .left_mouse_down)].dispatch(UiEvent{}) or { panic(err) }
	assert calls(inner, .prevent_default) == 1
	header := custom_view.render_element(0) or { panic(err) }
	assert !header.style.cursor_pointer && binding_index(&header, .tooltip) == -1
	assert header.children[1].children.len == 1 && header.children[1].children[0].kind == .native
	container := custom_view.render_element_container() or { panic(err) }
	assert container.kind == .uniform_list && container.id == 'candidates'
	assert container.style.sizing == .infer && container.style.padding_y_unit_1
	rows := container.bindings[0].dispatch(UiEvent{ start: 1, end: 4 }) or { panic(err) }
	assert rows.len == 3 && rows[0].index == 1 && rows[2].index == 3
	drop_owned(rows)
	drop_owned(container)
	drop_owned(header)
	drop_owned(row)
	drop_owned(custom_view)
	finish_fixture(&state)
	list_state := fixture()
	mut list_inner := unsafe { list_state.get() }
	list_inner.persisted_layout = .below
	list_view := fixture_picker(&list_state, Config{ container: .list, preview_backends: [list_inner.handles[7].clone()] }) or { panic(err) }
	list_container := list_view.render_element_container() or { panic(err) }
	assert list_container.kind == .list && list_container.style.sizing == .auto && list_container.style.padding_y_rem == 0.25
	items := list_container.bindings[0].dispatch(UiEvent{ index: 4 }) or { panic(err) }
	assert items.len == 1 && items[0].index == 4
	drop_owned(items)
	drop_owned(list_container)
	drop_owned(list_view)
	finish_fixture(&list_state)
}

fn test_constructor_failure_task_failure_and_retained_cancelled_delivery() {
	for failure in [NativeOp.new_actions_menu, .size_bounds_default] {
		state := fixture()
		mut inner := unsafe { state.get() }
		inner.fail_ops = [failure]
		if result := fixture_picker(&state, Config{}) {
			drop_owned(result)
			assert false
		}
		finish_fixture(&state)
		drop_owned(state)
	}
	state := fixture()
	failure_view := fixture_picker(&state, Config{}) or { panic(err) }
	job := state.get().jobs[0].upgrade() or { panic('missing task') }
	assert !(job.poll() or { panic(err) })
	failure_view.update_matches('replace') or { panic(err) }
	assert state.get().leases[0].get().releases == 1
	before := calls(state.get(), .notify)
	assert job.poll() or { panic(err) }
	assert calls(state.get(), .notify) == before
	drop_owned(job)
	mut inner := unsafe { state.get() }
	inner.fail_schedule = true
	if _ := failure_view.update_matches('schedule fails') {
		assert false
	}
	assert inner.leases[1].get().releases == 1 && inner.leases[2].get().releases == 1
	inner.fail_schedule = false
	failure_view.update_matches('poll fails') or { panic(err) }
	mut lease := unsafe { inner.leases[3].get() }
	lease.fail = true
	if _ := poll_job(inner, 2) {
		assert false
	}
	assert lease.releases == 1
	drop_owned(failure_view)
	finish_fixture(&state)
}

fn test_footer_delegate_override_and_absence() {
	state := fixture()
	mut inner := unsafe { state.get() }
	view := fixture_picker(&state, Config{})!
	before := calls(inner, .head_focus_handle)
	assert view.render_footer()!.len == 0
	assert calls(inner, .head_focus_handle) == before
	inner.custom_footer = true
	inner.footer_actions = [button('Accept', .confirm)]
	custom := view.render_footer()!
	assert custom.len == 1 && custom[0].id == 'custom-footer'
	assert delegated(inner, .actions_menu) == 1
	assert calls(inner, .head_focus_handle) == before
}

fn test_footer_preview_controls_use_logical_layout_and_focused_tooltips() {
	state := fixture()
	mut inner := unsafe { state.get() }
	view := fixture_picker(&state, Config{preview_backends: [inner.handles[7].clone()]})!
	hidden := view.render_footer()!
	assert hidden[0].children.len == 1
	assert hidden[0].children[0].children.len == 1
	toggle := &hidden[0].children[0].children[0]
	assert !toggle.style.accent && toggle.children[0].style.key_size_px == 12
	toggle.bindings[0].dispatch(UiEvent{})!
	inner.clamp = true
	inner.footer_actions = [button('Accept', .confirm)]
	visible := view.render_footer()!
	assert visible[0].children.len == 2
	controls := &visible[0].children[0]
	assert controls.children[0].style.accent && controls.children[1].style.vertical
	assert controls.children[3].selected && controls.children[3].text == 'DiffSplitAuto'
	assert !controls.children[2].selected
	tip := controls.children[2].bindings[1].dispatch(UiEvent{})!
	assert tip[0].children[0].text == 'Preview Below'
	assert inner.calls.last().action == .set_preview_below && inner.calls.last().object == 5
	controls.children[2].bindings[0].dispatch(UiEvent{})!
	below := view.render_footer()!
	assert below[0].children[0].children[2].selected
	assert below[0].children[0].children[3].text == 'DiffSplit'
	controls.children[3].bindings[0].dispatch(UiEvent{})!
	assert view.preview_layout()? == .right
	assert view.strong_count() == 1
}

fn test_footer_menu_rebuilds_and_restores_focus_before_toggle_dispatch() {
	state := fixture()
	mut inner := unsafe { state.get() }
	inner.footer_actions = [header('Commands').toggled(true), separator().toggled(false),
		button('Open', .toggle_actions_menu), button('Switch', .toggle_actions_menu).toggled(false),
		PickerAction{label: 'Native', objects: [inner.handles[10].clone()]}.toggled(true)]
	view := fixture_picker(&state, Config{})!
	footer := view.render_footer()!
	assert footer[0].style.full_width && footer[0].style.border_top_1
	assert footer[0].children.len == 1
	popover := &footer[0].children[0]
	assert popover.objects[0].raw() == 4
	assert popover.style.attach_top_right && popover.style.anchor_bottom_right
	assert popover.style.offset_px.y == -2
	assert popover.children[0].style.selected_tinted_accent
	popover.children[0].bindings[0].dispatch(UiEvent{})!
	assert inner.calls.last().op == .menu_toggle && inner.calls.last().object == 4
	inner.footer_actions.clear()
	for _ in 0 .. 2 {
		menu := popover.bindings[0].dispatch(UiEvent{})!
		assert menu[0].objects[0].raw() == 5
		assert menu[0].children.len == 5
		assert menu[0].children[0].kind == .menu_header && menu[0].children[0].bindings.len == 0
		assert menu[0].children[1].kind == .divider && menu[0].children[1].bindings.len == 0
		assert !menu[0].children[2].style.toggle_at_end
		assert menu[0].children[3].style.toggle_at_end && !menu[0].children[3].selected
		assert menu[0].children[4].selected
		command := menu[0].children[4].bindings[0].menu_command()?
		assert command.objects[0].raw() == 11
		before := calls(inner, .focus)
		menu[0].children[2].bindings[0].dispatch(UiEvent{})!
		assert calls(inner, .focus) == before
		menu[0].children[3].bindings[0].dispatch(UiEvent{})!
		assert inner.calls[inner.calls.len - 2].op == .focus
		assert inner.calls[inner.calls.len - 2].object == 5
		assert inner.calls.last().op == .menu_toggle
		menu[0].children[4].bindings[0].dispatch(UiEvent{})!
		assert inner.calls.last().op == .dispatch_menu_action
	}
}

fn test_footer_focus_failure_stops_toggle_dispatch() {
	state := fixture()
	mut inner := unsafe { state.get() }
	inner.footer_actions = [button('Switch', .toggle_actions_menu).toggled(false)]
	view := fixture_picker(&state, Config{})!
	footer := view.render_footer()!
	menu := footer[0].children[0].bindings[0].dispatch(UiEvent{})!
	inner.fail_ops = [.focus]
	menu[0].children[0].bindings[0].dispatch(UiEvent{}) or {
		assert err.msg().contains('focus')
		assert calls(inner, .menu_toggle) == 0
		return
	}
	assert false
}
