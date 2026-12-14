// vtest vflags: -ownership
module profileselector

import modules.ui.buttonlike as ui
import sync.arc
import os

fn release_test_resource(_ u64) {}
fn handle(id u64) NativeRef { return native_ref(ui.NativeLease{ id: id, release: release_test_resource }) }
fn provider_for_test() arc.Arc[Provider] { return new_provider(ui.NativeLease{ id: 90, release: release_test_resource }, true, true) }
fn fixture_profiles(ids []string) AvailableProfiles {
	mut entries := []AvailableProfile{}
	for id in ids { entries << AvailableProfile{ id: profile_id(id.clone()), name: id.to_upper() } }
	return AvailableProfiles{ entries: entries }
}

struct MockHost {
mut:
	current string = 'write'
	supported bool = true
	selected_model bool = true
	restricted bool
	downgraded bool
	deployed bool
	dead_picker bool
	bindings bool = true
	available AvailableProfiles
	settings map[string]ProfileSettings
	allowed []string
	calls []string
	switches []string
	policy_calls []string
	notifies int
	dismissals int
	defers int
	creates int
	reveals []u64
	native_query string
	tasks []SearchTask
	blocking_results []StringMatch
	blocking_queries []string
	dispatched []Action
	binding_focus []u64
	side DocumentationSide = .left
}

fn mock_host() MockHost {
	return MockHost{ available: fixture_profiles(['write','ask','minimal','custom']), settings: {
		'write': ProfileSettings{ name: 'Write', tools: [ToolSetting{ name: 'read', enabled: true }, ToolSetting{ name: 'edit', enabled: true }, ToolSetting{ name: 'disabled', enabled: false }, ToolSetting{ name: 'shell', enabled: true }] }
		'ask': ProfileSettings{ name: 'Ask', tools: [ToolSetting{ name: 'read', enabled: true }] }
		'minimal': ProfileSettings{ name: 'Minimal' }
		'custom': ProfileSettings{ name: 'Custom', tools: [ToolSetting{ name: 'edit', enabled: true }] }
	}, allowed: ['read'] }
}
fn (mut h MockHost) provider_profile_id(_ &Provider) ProfileId { h.calls << 'profile_id'; return profile_id(h.current.clone()) }
fn (mut h MockHost) provider_set_profile(_ &Provider, id ProfileId) { h.current = id.text(); h.calls << 'set:${h.current}' }
fn (mut h MockHost) provider_profiles_supported(_ &Provider) bool { h.calls << 'supported'; return h.supported }
fn (mut h MockHost) provider_model_selected(_ &Provider) bool { h.calls << 'model'; return h.selected_model }
fn (mut h MockHost) provider_pick_profile(_ &Provider, id ProfileId, thread_only bool) { h.current = id.text(); h.calls << 'pick:${h.current}:${thread_only}' }
fn (mut h MockHost) provider_is_restricted(_ &Provider) bool { h.calls << 'restricted'; return h.restricted }
fn (mut h MockHost) provider_profile_downgraded(_ &Provider) bool { h.calls << 'downgraded'; return h.downgraded }
fn (mut h MockHost) available_profiles() AvailableProfiles { h.calls << 'available'; return h.available.clone() }
fn (mut h MockHost) profile_settings(id &ProfileId) ?ProfileSettings {
	h.calls << 'settings:${id.text()}'
	if value := h.settings[id.text()] { return value.clone() }
	return none
}
fn (mut h MockHost) tool_allowed_in_restricted_mode(value &string) bool { h.policy_calls << value.clone(); return *value in h.allowed }
fn (mut h MockHost) observe_settings() ui.NativeLease { h.calls << 'observe'; return ui.NativeLease{ id: 10, release: release_test_resource } }
fn (mut h MockHost) new_menu_handle() NativeRef { h.calls << 'menu'; return handle(11) }
fn (_ &MockHost) foreground_executor() NativeRef { return handle(12) }
fn (_ &MockHost) background_executor() NativeRef { return handle(13) }
fn (mut h MockHost) create_picker(show_scrollbar bool, initial_width_rems f32) NativePicker { assert show_scrollbar && initial_width_rems == 18; h.creates++; h.calls << 'create'; return NativePicker{ entity: handle(20), focus: handle(21) } }
fn (h &MockHost) picker_query(_ &NativeRef) string { return h.native_query.clone() }
fn (h &MockHost) picker_is_deployed(_ &NativeRef) bool { return h.deployed }
fn (mut h MockHost) set_picker_selected_index(_ &NativeRef, index u64, direction ?bool, reveal bool) { assert direction == none && reveal; h.reveals << index }
fn (_ &MockHost) weak_picker() NativeRef { return handle(22) }
fn (h &MockHost) try_update_picker(_ &NativeRef) ?ui.NativeLease { if h.dead_picker { return none }; return ui.NativeLease{ id: 24, release: release_test_resource } }
fn (mut h MockHost) spawn_search(task SearchTask) ui.NativeLease { h.tasks << task; return ui.NativeLease{ id: 23, release: release_test_resource } }
fn (mut h MockHost) block_on_search(request &SearchRequest, foreground &NativeRef) []StringMatch {
	assert !request.case_sensitive && request.smart_case && request.limit == 100
	assert !request.cancel.load() && foreground.native_id() == 12
	h.blocking_queries << request.query.clone()
	return h.blocking_results.clone()
}
fn (mut h MockHost) notify() { h.notifies++; h.calls << 'notify' }
fn (mut h MockHost) emit_dismiss() { h.dismissals++; h.calls << 'dismiss' }
fn (mut h MockHost) defer_clear_query() { h.defers++; h.calls << 'defer' }
fn (mut h MockHost) profile_switched(id &ProfileId, source string) { h.switches << '${id.text()}:${source}'; h.calls << 'telemetry' }
fn (mut h MockHost) key_binding(_ Action, focus &[]NativeRef) ?KeyBinding {
	for item in *focus { h.binding_focus << item.native_id() }
	if !h.bindings { return none }
	return KeyBinding{ keystrokes: ['ctrl-p'], native: handle(30) }
}
fn (h &MockHost) documentation_side() DocumentationSide { return h.side }
fn (mut h MockHost) dispatch_action(action Action) { h.dispatched << action }

struct MockSearch {
mut:
	results []StringMatch
	queries []string
	candidate_names [][]string
	cancelled []bool
}
fn (mut search MockSearch) match_strings(candidates &CandidateSet, query &string, case_sensitive bool, smart_case bool, limit u64, cancel &arc.Atomic[bool], _ &NativeRef) []StringMatch {
	assert !case_sensitive && smart_case && limit == 100
	search.queries << query.clone()
	search.cancelled << cancel.load()
	mut values := []string{}
	for candidate in candidates.values { values << candidate.string.clone() }
	search.candidate_names << values
	return search.results.clone()
}

fn make_delegate(mut host MockHost) ProfilePickerDelegate { return new_delegate(provider_for_test(), host.available.clone(), handle(12), handle(13), handle(1), mut host) }

fn test_ordered_candidates_builtin_partition_header_and_string_ids() {
	candidates := candidates_from(fixture_profiles(['write','custom','ask','other']))
	assert candidates[0].is_builtin && !candidates[1].is_builtin && candidates[2].is_builtin
	entries := entries_from_candidates(&candidates)
	assert entries.len == 5 && entries[1].kind == .header && entries[1].header == 'Custom Profiles'
	assert entries[2].candidate_index == 1 && entries[3].candidate_index == 2 && entries[4].candidate_index == 3
	strings := string_candidates(&candidates)
	assert strings.values[2].id == 2 && strings.values[2].string == 'ASK'
	custom_first := candidates_from(fixture_profiles(['custom','ask','another']))
	assert entries_from_candidates(&custom_first).len == 3
	empty := []ProfileCandidate{}
	assert entries_from_candidates(&empty).len == 0
}

fn test_provider_defaults_restricted_filter_order_and_documentation() {
	mut h := mock_host()
	h.restricted = true; h.downgraded = true
	default_provider := new_provider(ui.NativeLease{ id: 90, release: release_test_resource }, false, false)
	assert !default_provider.get().is_restricted(mut h) && !default_provider.get().profile_downgraded(mut h)
	assert h.calls.len == 0
	id := profile_id('write')
	assert restricted_forbidden_tools(&id, mut h) == ['edit','shell']
	assert h.policy_calls == ['read','edit','shell']
	missing := profile_id('missing')
	assert restricted_forbidden_tools(&missing, mut h).len == 0
	for candidate in candidates_from(fixture_profiles(['write','ask','minimal','custom'])) {
		if candidate.id.text() == 'custom' { assert documentation(&candidate) == none }
		else { assert (documentation(&candidate) or { panic('missing docs') }).len > 10 }
	}
}

fn test_delegate_selection_headers_saturation_and_empty_labels() {
	mut h := mock_host(); h.current = 'custom'
	mut picker := make_delegate(mut h)
	assert picker.match_count() == 5 && picker.selected_index() == 4
	assert picker.first_selectable_index() == ?u64(0)
	assert !picker.can_select(3) && picker.can_select(4) && !picker.can_select(~u64(0))
	picker.set_selected_index(~u64(0), mut h)
	assert picker.selected_index() == 4
	assert name() == 'profile selector' && picker.placeholder_text() == 'Search profiles…'
	assert picker.no_matches_text() == ?string('No profiles match your search.')
	h.available = AvailableProfiles{}
	mut empty := make_delegate(mut h)
	empty.set_selected_index(45, mut h)
	assert empty.selected_index() == 0 && empty.match_count() == 0 && !empty.can_select(0)
	assert empty.no_matches_text() == ?string('No profiles.')
	h.available = fixture_profiles(['write','custom']); h.current = 'missing'
	fallback := make_delegate(mut h)
	assert fallback.selected_index() == 0
}

fn test_blocking_refresh_preserves_match_order_positions_and_drops_invalid_ids() {
	mut h := mock_host()
	mut picker := make_delegate(mut h)
	empty_query := ''
	all := picker.search_blocking(&empty_query, mut h)
	assert all.len == 4 && all[2].candidate_id == 2 && all[2].score == 0 && all[2].positions.len == 0 && all[2].string == 'MINIMAL'
	assert h.blocking_queries.len == 0
	h.blocking_results = [StringMatch{ candidate_id: 3, positions: [u64(2),4] }, StringMatch{ candidate_id: ~u64(0) }, StringMatch{ candidate_id: 0, positions: [u64(0)] }]
	h.current = 'write'
	picker.refresh_profiles(h.available.clone(), 'w', mut h)
	assert h.blocking_queries == ['w'] && picker.selected_index() == 1
	entries := picker.entries_snapshot()
	assert entries.len == 2 && entries[0].candidate_index == 3 && entries[0].positions == [u64(2),4]
	assert entries[1].candidate_index == 0 && h.notifies == 1
	h.current = 'custom'
	picker.refresh_profiles(h.available.clone(), '', mut h)
	assert picker.selected_index() == 4 && picker.match_count() == 5 && h.notifies == 2
}

fn test_cycle_uses_fresh_order_and_unknown_profile_starts_from_second() {
	mut h := mock_host()
	mut selector := new_selector(provider_for_test(), handle(1), mut h)
	h.available = fixture_profiles(['minimal','custom','write'])
	h.current = 'missing'
	selector.cycle_profile(mut h)
	assert h.current == 'custom' && h.switches == ['custom:cycle'] && h.notifies == 1
	selector.cycle_profile(mut h)
	assert h.current == 'write'
	selector.cycle_profile(mut h)
	assert h.current == 'minimal'
	h.supported = false; selector.cycle_profile(mut h)
	assert h.switches.len == 3
	h.supported = true; h.available = AvailableProfiles{}; selector.cycle_profile(mut h)
	assert h.switches.len == 3
	h.available = fixture_profiles(['minimal']); selector.cycle_profile(mut h)
	assert h.switches.len == 4 && h.current == 'minimal'
}

fn test_lazy_picker_refresh_focus_and_reveal_only_when_menu_closed() {
	mut h := mock_host()
	mut selector := new_selector(provider_for_test(), handle(1), mut h)
	assert h.calls == ['observe','available','menu']
	assert selector.focus_handle().native_id() == 1 && selector.menu_handle().native_id() == 11
	first := selector.ensure_picker(mut h)
	assert first.native_id() == 20 && h.creates == 1 && selector.focus_handle().native_id() == 21
	h.current = 'custom'
	_ := selector.ensure_picker(mut h)
	assert h.creates == 1 && h.reveals == [u64(4)]
	h.deployed = true; h.current = 'ask'
	_ := selector.ensure_picker(mut h)
	assert h.reveals == [u64(4)]
	h.available = fixture_profiles(['ask','new']); h.native_query = 'n'
	h.blocking_results = [StringMatch{ candidate_id: 1 }]
	selector.settings_changed(mut h)
	_ := selector.ensure_picker(mut h)
	assert h.blocking_queries == ['n'] && !selector.pending_refresh
	assert selector.pickers[0].delegate.match_count() == 1
	assert selector.profiles.entries[1].id.text() == 'new'
}

fn test_selector_render_gates_unknown_name_warning_and_live_tooltip() {
	mut h := mock_host(); h.selected_model = false
	mut selector := new_selector(provider_for_test(), handle(1), mut h)
	theme := ui.Theme{ border_variant: ui.hsla(0.2,0.3,0.4,1) }
	empty := selector.render(&theme, mut h)
	assert empty.kind == .empty && h.creates == 0
	h.selected_model = true; h.supported = false
	unsupported := selector.render(&theme, mut h)
	assert unsupported.kind == .button && unsupported.disabled && unsupported.text == 'Tools Unsupported'
	assert unsupported.tooltip_text == ?string('This model does not support tools.') && unsupported.label_size == .small
	h.supported = true; h.restricted = true; h.downgraded = true; h.current = 'missing'; h.deployed = true
	plan := selector.render(&theme, mut h)
	assert plan.kind == .picker_popover && plan.anchor == .bottom_right && plan.profile_tooltip
	assert plan.children[0].text == 'Unknown' && plan.children[0].start_icons[0].text == 'Warning'
	assert plan.children[0].end_icons[0].text == 'ChevronUp' && h.policy_calls.len == 0
	tooltip := render_profile_tooltip(&theme, mut h)
	assert tooltip.children.len == 2 && tooltip.children[0].children[0].text == 'Change Profile'
	assert tooltip.children[1].children[0].text == 'Cycle Through Profiles'
	assert tooltip.children[1].layout.border_top_pixels == 1 && tooltip.children[1].layout.padding_top_rems == 0.25
	assert tooltip.children[0].children[1].keybindings[0].keystrokes == ['ctrl-p']
	h.bindings = false
	without_bindings := render_profile_tooltip(&theme, mut h)
	assert without_bindings.children[0].children.len == 1
}

fn test_async_cancellation_stale_query_empty_query_and_current_selection() {
	mut h := mock_host(); mut picker := make_delegate(mut h)
	first := picker.update_matches('old', mut h)
	old_cancel := picker.cancellation() or { panic('missing cancellation') }
	second := picker.update_matches('new', mut h)
	assert !first.is_ready() && !second.is_ready() && old_cancel.load()
	mut search := MockSearch{ results: [StringMatch{ candidate_id: 3 },StringMatch{ candidate_id: 1 }] }
	old_task := h.tasks.pop_left()
	old_completion := old_task.run(mut search)
	picker.complete_update_matches(old_completion, mut h)
	assert picker.match_count() == 5 && h.notifies == 0
	h.current = 'ask'
	new_task := h.tasks.pop_left()
	new_completion := new_task.run(mut search)
	picker.complete_update_matches(new_completion, mut h)
	assert picker.match_count() == 2 && picker.selected_index() == 1 && h.notifies == 1
	assert search.cancelled == [true,false]
	third := picker.update_matches('pending', mut h)
	pending_cancel := picker.cancellation() or { panic('missing cancellation') }
	ready := picker.update_matches('', mut h)
	assert ready.is_ready() && !third.is_ready() && !pending_cancel.load()
	assert picker.match_count() == 5 && picker.query_snapshot() == ''
	pending := h.tasks.pop_left()
	completion := pending.run(mut search)
	picker.complete_update_matches(completion, mut h)
	assert picker.match_count() == 5 && h.notifies == 2
}

fn test_async_captured_candidates_survive_refresh_and_dead_weak_update_is_ignored() {
	mut h := mock_host(); mut picker := make_delegate(mut h)
	task_owner := picker.update_matches('same', mut h)
	h.blocking_results = [StringMatch{ candidate_id: 0 }]
	picker.refresh_profiles(fixture_profiles(['replacement']), 'same', mut h)
	mut search := MockSearch{ results: [StringMatch{ candidate_id: 0 }, StringMatch{ candidate_id: 3 }] }
	request := h.tasks.pop_left()
	completion := request.run(mut search)
	assert search.candidate_names[0] == ['WRITE','ASK','MINIMAL','CUSTOM']
	h.dead_picker = true
	picker.complete_update_matches(completion, mut h)
	assert picker.match_count() == 1 && h.notifies == 1 && !task_owner.is_ready()
	h.dead_picker = false
	second := picker.update_matches('same', mut h)
	request2 := h.tasks.pop_left()
	completion2 := request2.run(mut search)
	picker.complete_update_matches(completion2, mut h)
	assert picker.match_count() == 1 && h.notifies == 2 && !second.is_ready()
}

fn test_confirm_secondary_header_invalid_candidate_and_deferred_dismissal_order() {
	mut h := mock_host(); mut picker := make_delegate(mut h)
	picker.selected = 3; picker.confirm(false, mut h)
	assert h.dismissals == 0
	picker.selected = 4; h.calls.clear(); picker.confirm(true, mut h)
	assert h.current == 'custom' && h.switches == ['custom:picker']
	assert h.calls == ['pick:custom:true','telemetry','dismiss']
	picker.filtered_entries = [ProfilePickerEntry{ kind: .profile, candidate_index: 99 }]; picker.selected = 0
	picker.confirm(false, mut h)
	assert h.dismissals == 2 && h.switches.len == 1
	picker.selected = 99; picker.confirm(false, mut h)
	assert h.dismissals == 2
	picker.query = 'still here'; h.calls.clear(); picker.dismissed(mut h)
	assert h.calls == ['defer','dismiss'] && picker.query_snapshot() == 'still here'
	cleared := picker.update_matches('', mut h)
	assert cleared.is_ready() && picker.query_snapshot() == ''
}

fn test_render_rows_warning_active_icons_headers_hover_and_positions() {
	mut h := mock_host(); h.restricted = true
	mut picker := make_delegate(mut h)
	theme := ui.Theme{}
	header := picker.render_match(3, false, &theme, mut h) or { panic('missing header') }
	assert header.layout.padding_x_rems == 0.625 && header.layout.margin_top_rems == 0.375
	assert header.layout.padding_top_rems == 0.5 && header.layout.border_top_pixels == 1
	assert header.children[0].text == 'Custom Profiles' && header.children[0].label_size == .xsmall
	row := picker.render_match(0, true, &theme, mut h) or { panic('missing row') }
	assert row.id.kind == .profile_picker_item && row.id.index == 0 && row.hover_listeners.len == 1
	item := &row.children[0]
	assert item.inset && item.sparse_spacing && item.selected && item.profile_ids[0].text() == 'write'
	assert item.end_slot[0].children[0].text == 'Warning' && item.end_slot[0].children[1].text == 'Check'
	row.dispatch_hover(true, mut picker, mut h)
	assert picker.documentation_aside_index() == ?u64(0)
	custom_row := picker.render_match(4, false, &theme, mut h) or { panic('missing custom row') }
	custom_row.dispatch_hover(true, mut picker, mut h)
	row.dispatch_hover(false, mut picker, mut h)
	assert picker.documentation_aside_index() == ?u64(4)
	custom_row.dispatch_hover(false, mut picker, mut h)
	assert picker.documentation_aside_index() == none
	h.restricted = false
	plain := picker.render_match(4, false, &theme, mut h) or { panic('missing plain row') }
	assert plain.hover_listeners.len == 0 && plain.children[0].end_slot.len == 0
	picker.filtered_entries = [ProfilePickerEntry{ kind: .profile, candidate_index: 1, positions: [u64(0),2] }]
	highlighted := picker.render_match(0, false, &theme, mut h) or { panic('missing highlighted row') }
	assert highlighted.children[0].children[0].positions == [u64(0),2]
	assert picker.render_match(~u64(0), false, &theme, mut h) == none
}

fn test_documentation_aside_capture_description_warning_combinations_and_side() {
	mut h := mock_host(); mut picker := make_delegate(mut h)
	theme := ui.Theme{}
	assert picker.documentation_aside(mut h) == none
	picker.hovered = u64(0)
	description := picker.documentation_aside(mut h) or { panic('missing description') }
	assert description.render(&theme).children.len == 1
	h.restricted = true; h.side = .right
	combined := picker.documentation_aside(mut h) or { panic('missing combined aside') }
	plan := combined.render(&theme)
	assert combined.side == .right && plan.children.len == 3 && plan.children[1].layout.border_top_pixels == 1
	assert plan.children[2].children[1].text == '• edit' && plan.children[2].children[2].text == '• shell'
	picker.hovered = u64(4)
	warning := picker.documentation_aside(mut h) or { panic('missing warning') }
	assert warning.render(&theme).children.len == 1
	h.restricted = false
	assert picker.documentation_aside(mut h) == none
	picker.hovered = u64(3); assert picker.documentation_aside(mut h) == none
	picker.hovered = ~u64(0); assert picker.documentation_aside(mut h) == none
	// Rc/Arc capture is a snapshot: later settings changes cannot invalidate it.
	h.settings.clear()
	assert combined.clone().render(&theme).children[2].children[1].text == '• edit'
}

fn test_footer_binding_focus_size_actions_and_restricted_row() {
	mut h := mock_host(); picker := make_delegate(mut h); theme := ui.Theme{}
	footer := picker.render_footer(&theme, mut h) or { panic('missing footer') }
	assert footer.children.len == 1 && footer.layout.full_width
	configure := &footer.children[0].children[0]
	assert configure.button_full_width && (configure.button_style or { panic('missing style') }).kind == .outlined
	assert configure.keybindings[0].size_rems == ?f32(0.75) && h.binding_focus == [u64(1)]
	configure.dispatch_click(mut h)
	assert h.dispatched == [Action.manage_profiles]
	h.restricted = true
	warning_footer := picker.render_footer(&theme, mut h) or { panic('missing warning footer') }
	assert warning_footer.children.len == 2
	warning := &warning_footer.children[1].children[0]
	assert warning.text == 'Restricted Mode' && warning.color == .warning && warning.start_icons[0].icon_size == .small
	assert (warning.button_style or { panic('missing warning style') }).tint == .warning
	assert warning.tooltip_text == ?string('Some tools are disabled. Click to review trust settings.')
	warning.dispatch_click(mut h)
	assert h.dispatched == [Action.manage_profiles,Action.toggle_worktree_security]
	h.bindings = false
	no_binding := picker.render_footer(&theme, mut h) or { panic('missing footer') }
	assert no_binding.children[0].children[0].keybindings.len == 0
}

fn release_counted(id u64) {
	path := os.join_path(@VMODROOT, 'build', 'tmp', 'profile-release-${os.getpid()}')
	mut file := os.open_append(path) or { panic(err) }
	file.writeln(id.str()) or { panic(err) }
	file.close()
}

fn exercise_capture_owners(mut h MockHost, provider arc.Arc[Provider]) {
	mut picker := new_delegate(provider.clone(), h.available.clone(), handle(12), handle(13), handle(1), mut h)
	assert provider.strong_count() == 2
	task_owner := picker.update_matches('query', mut h)
	assert provider.strong_count() == 3
	mut search := MockSearch{}
	request := h.tasks.pop_left()
	completion := request.run(mut search)
	assert provider.strong_count() == 3
	picker.complete_update_matches(completion, mut h)
	assert provider.strong_count() == 2 && !task_owner.is_ready()
}

fn test_async_shared_provider_captures_release_once_without_gc() {
	path := os.join_path(@VMODROOT, 'build', 'tmp', 'profile-release-${os.getpid()}')
	os.write_file(path, '') or { panic(err) }
	mut h := mock_host()
	exercise_capture_owners(mut h, new_provider(ui.NativeLease{ id: 1001, release: release_counted }, true, true))
	assert (os.read_file(path) or { panic(err) }) == '1001\n'
	os.rm(path) or { panic(err) }
}
