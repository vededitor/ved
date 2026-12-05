// vtest vflags: -ownership
module quickactionbar

import sync.arc

struct RecordedEvent {
	kind string
	id u64
	action ActionKind
	skip_soft_wrap bool
	quick_launch bool
	quick_bar bool
	location ToolbarLocation
	diff_base DiffBase
	vim bool
	helix bool
	max_lines u32
}

struct FixtureHost {
mut:
	configuration Settings
	state EditorSnapshot
	dismissed bool = true
	deployed bool
	has_fs bool = true
	context_menu_present bool = true
	next_id u64 = 1000
	events []RecordedEvent
	detached []NativeLease
	released arc.Atomic[int] @[required]
}

fn new_host(counter &arc.Atomic[int]) FixtureHost {
	return FixtureHost{released: counter.clone()}
}

fn tracked_lease(id u64, kind EntityKind, counter &arc.Atomic[int]) NativeLease {
	retained := counter.clone()
	return NativeLease{id: id, kind: kind, release: fn [retained] (_ u64) { retained.add(1) }}
}

fn tracked_handle(id u64, kind EntityKind, counter &arc.Atomic[int]) arc.Arc[NativeLease] {
	return arc.new(tracked_lease(id, kind, counter))
}

fn (mut host FixtureHost) settings() Settings { return host.configuration }
fn (mut host FixtureHost) editor_snapshot(editor &arc.Arc[NativeLease]) EditorSnapshot {
	host.events << RecordedEvent{kind: 'snapshot', id: editor.get().id}
	return host.state
}
fn (mut host FixtureHost) focus_handle(editor &arc.Arc[NativeLease]) arc.Arc[NativeLease] {
	return tracked_handle(editor.get().id + 100, .focus, &host.released)
}
fn (mut host FixtureHost) search_dismissed(_ &arc.Arc[NativeLease]) bool { return host.dismissed }
fn (mut host FixtureHost) observe_global(view_id u64, observation Observation) NativeLease {
	host.next_id++
	host.events << RecordedEvent{kind: observation.str(), id: view_id}
	return tracked_lease(host.next_id, .subscription, &host.released)
}
fn (mut host FixtureHost) observe_editor(_ u64, editor &arc.Arc[NativeLease]) NativeLease {
	host.next_id++
	host.events << RecordedEvent{kind: 'observe_editor', id: editor.get().id}
	return tracked_lease(host.next_id, .subscription, &host.released)
}
fn (mut host FixtureHost) detach_subscription(subscription NativeLease) { host.detached << subscription }
fn (mut host FixtureHost) new_popover() arc.Arc[NativeLease] {
	host.next_id++
	return tracked_handle(host.next_id, .popover, &host.released)
}
fn (mut host FixtureHost) popover_deployed(_ &arc.Arc[NativeLease]) bool { return host.deployed }
fn (mut host FixtureHost) notify(view_id u64) { host.events << RecordedEvent{kind: 'notify', id: view_id} }
fn (mut host FixtureHost) emit_location(view_id u64, location ToolbarLocation) {
	host.events << RecordedEvent{kind: 'location', id: view_id, location: location}
}
fn (mut host FixtureHost) workspace_filesystem(workspace &arc.Arc[NativeLease]) ?arc.Arc[NativeLease] {
	if !host.has_fs { return none }
	return tracked_handle(workspace.get().id + 200, .filesystem, &host.released)
}
fn (mut host FixtureHost) toggle_search(search &arc.Arc[NativeLease], action &Action) {
	host.events << RecordedEvent{kind: 'search', id: search.get().id, action: action.kind}
}
fn (mut host FixtureHost) dispatch_action(action &Action, focus_id u64) {
	host.events << RecordedEvent{kind: 'dispatch', id: focus_id, action: action.kind, skip_soft_wrap: action.skip_soft_wrap}
}
fn (mut host FixtureHost) editor_action(editor &arc.Arc[NativeLease], action &Action) {
	host.events << RecordedEvent{kind: 'editor_action', id: editor.get().id, action: action.kind,
		quick_launch: action.quick_launch, quick_bar: action.deployed_from_quick_action_bar}
}
fn (mut host FixtureHost) update_diff_base(filesystem &arc.Arc[NativeLease], value DiffBase) {
	host.events << RecordedEvent{kind: 'diff_base', id: filesystem.get().id, diff_base: value}
}
fn (mut host FixtureHost) override_vim_mode(enabled bool) {
	host.events << RecordedEvent{kind: 'vim_mode', vim: enabled}
	host.configuration = Settings{...host.configuration, vim_mode: enabled}
}
fn (mut host FixtureHost) override_helix_mode(enabled bool) {
	host.events << RecordedEvent{kind: 'helix_mode', helix: enabled}
	host.configuration = Settings{...host.configuration, helix_mode: enabled}
}
fn (mut host FixtureHost) refresh_window() { host.events << RecordedEvent{kind: 'refresh'} }
fn (mut host FixtureHost) render_context_menu(editor &arc.Arc[NativeLease], max_lines u32) ?Node {
	host.events << RecordedEvent{kind: 'context_menu', id: editor.get().id, max_lines: max_lines}
	if !host.context_menu_present { return none }
	return Node{kind: .external, id: 'editor context menu'}
}
fn (mut host FixtureHost) render_repl_menu(_ &arc.Arc[NativeLease], _ &arc.Weak[NativeLease]) []Node {
	return [Node{kind: .external, id: 'repl'}]
}
fn (mut host FixtureHost) render_preview_button(_ &arc.Arc[NativeLease], _ &arc.Weak[NativeLease]) []Node {
	return [Node{kind: .external, id: 'preview'}]
}
fn (mut host FixtureHost) base01_spacing_rems() f32 { return 0.25 }

fn make_bar(workspace &arc.Arc[NativeLease], counter &arc.Atomic[int], mut host FixtureHost) QuickActionBar {
	return new_quick_action_bar(tracked_handle(1, .search_bar, counter), workspace,
		tracked_lease(2, .view, counter), mut host)
}

fn count_events(host &FixtureHost, kind string) int {
	mut count := 0
	for index in 0 .. host.events.len { if host.events[index].kind == kind { count++ } }
	return count
}

fn index_of_entry(node &Node, label string) int {
	for index in 0 .. node.menu_entries.len { if node.menu_entries[index].label == label { return index } }
	return -1
}

fn index_of_child(node &Node, id string) int {
	for index in 0 .. node.children.len { if node.children[index].id == id { return index } }
	return -1
}

fn test_initial_settings_and_independent_observers() {
	counter := arc.new_atomic(0)
	workspace := tracked_handle(3, .workspace, &counter)
	mut host := new_host(&counter)
	host.configuration = Settings{quick_actions: false}
	mut bar := make_bar(&workspace, &counter, mut host)
	assert bar.get_toolbar_item_location() == .hidden
	assert count_events(&host, 'location') == 1
	assert count_events(&host, 'agent_settings') == 1
	assert count_events(&host, 'toolbar_settings') == 1
	assert host.detached.len == 1
	bar.settings_changed(.agent_settings, mut host)
	assert count_events(&host, 'notify') == 0
	host.configuration = Settings{agent_enabled: true, agent_button: true}
	bar.settings_changed(.agent_settings, mut host)
	bar.settings_changed(.agent_settings, mut host)
	assert count_events(&host, 'notify') == 1
	assert !bar.show
	bar.settings_changed(.toolbar_settings, mut host)
	assert bar.show
	assert count_events(&host, 'location') == 2
}

fn test_active_item_observation_replacement_and_none_semantics() {
	counter := arc.new_atomic(0)
	workspace := tracked_handle(3, .workspace, &counter)
	editor := tracked_handle(4, .editor, &counter)
	other := tracked_handle(5, .other_item, &counter)
	mut host := new_host(&counter)
	mut bar := make_bar(&workspace, &counter, mut host)
	assert bar.set_active_pane_item(ItemRef{handle: &editor}, mut host) == .primary_right
	assert editor.strong_count() == 2
	assert bar.get_toolbar_item_location() == .primary_right
	assert editor.strong_count() == 2
	assert bar.inlay_subscription.len == 1
	bar.editor_changed(&editor, mut host)
	assert count_events(&host, 'notify') == 0
	host.state = EditorSnapshot{supports_semantic_tokens: true}
	bar.editor_changed(&editor, mut host)
	bar.editor_changed(&editor, mut host)
	assert count_events(&host, 'notify') == 1
	assert bar.set_active_pane_item(none, mut host) == .hidden
	assert bar.inlay_subscription.len == 1
	before := counter.load()
	assert bar.set_active_pane_item(ItemRef{handle: &other}, mut host) == .hidden
	assert bar.inlay_subscription.len == 0
	assert counter.load() == before + 1
	bar.editor_changed(&editor, mut host)
	assert count_events(&host, 'notify') == 1
	assert bar.render(mut host).id == 'empty quick action bar'
}

fn test_toolbar_order_search_assistant_and_action_captures() {
	counter := arc.new_atomic(0)
	workspace := tracked_handle(3, .workspace, &counter)
	editor := tracked_handle(4, .editor, &counter)
	mut host := new_host(&counter)
	host.configuration = Settings{agent_enabled: true, agent_button: true}
	host.state = EditorSnapshot{singleton_buffer: true}
	host.dismissed = false
	mut bar := make_bar(&workspace, &counter, mut host)
	bar.set_active_pane_item(ItemRef{handle: &editor}, mut host)
	plan := bar.render(mut host)
	assert editor.strong_count() == 2
	assert plan.kind == .row && plan.gap_rems == 0.25
	assert plan.children.len == 5
	assert plan.children[0].id == 'repl' && plan.children[1].id == 'preview'
	assert plan.children[2].id == 'toggle buffer search' && plan.children[2].toggled
	assert plan.children[2].tooltip[0].text == 'Buffer Search'
	assert plan.children[2].tooltip[0].focus_handles[0].get().id == 104
	assert plan.children[3].id == 'toggle inline assistant'
	plan.children[2].activate(mut host)
	plan.children[3].activate(mut host)
	assert count_events(&host, 'search') == 1
	assert host.events.last().action == .inline_assist
	host.configuration = Settings{agent_enabled: true, agent_button: false}
	host.state = EditorSnapshot{}
	minimal := bar.render(mut host)
	assert minimal.children.len == 3
}

fn test_code_actions_enablement_origin_anchor_and_parameters() {
	counter := arc.new_atomic(0)
	editor := tracked_handle(4, .editor, &counter)
	mut host := new_host(&counter)
	unavailable := code_actions_dropdown(&editor, &EditorSnapshot{}, mut host)
	assert unavailable.children[0].disabled
	assert unavailable.children[0].tooltip[0].text == 'No Code Actions Available'
	unavailable.children[0].activate(mut host)
	assert count_events(&host, 'editor_action') == 0
	state := EditorSnapshot{has_available_code_actions: true, code_actions_menu_open: true, code_actions_from_quick_bar: true}
	deployed := code_actions_dropdown(&editor, &state, mut host)
	assert deployed.children[0].toggled && deployed.children[0].tooltip.len == 0
	assert deployed.children.len == 2 && deployed.children[1].kind == .deferred
	assert deployed.children[1].children[0].local_position
	assert deployed.children[1].children[0].anchor_top_right
	assert deployed.children[1].children[0].x_px == 20 && deployed.children[1].children[0].y_px == 20
	assert host.events.last().max_lines == 16
	deployed.children[0].activate(mut host)
	assert host.events.last().quick_bar && !host.events.last().quick_launch
	assert host.events.last().action == .toggle_code_actions
	wrong_origin := code_actions_dropdown(&editor, &EditorSnapshot{...state, code_actions_from_quick_bar: false}, mut host)
	assert wrong_origin.children.len == 1 && !wrong_origin.children[0].toggled
	assert wrong_origin.children[0].tooltip[0].text == 'Code Actions'
	host.context_menu_present = false
	absent := code_actions_dropdown(&editor, &state, mut host)
	assert absent.children.len == 1
}

fn test_selection_controls_source_order_gates_and_actions() {
	counter := arc.new_atomic(0)
	focus := tracked_handle(7, .focus, &counter)
	popover := tracked_handle(8, .popover, &counter)
	mut host := new_host(&counter)
	plan := selection_dropdown(&focus, &popover, &EditorSnapshot{}, false, mut host)
	assert plan.menu_entries.len == 21
	assert plan.menu_entries[0].label == 'Select All'
	assert plan.menu_entries[5].label == 'Add Cursor Below'
	ai := index_of_entry(&plan, 'Add to Agent Thread')
	hunk := index_of_entry(&plan, 'Next Hunk')
	assert plan.menu_entries[ai].disabled && plan.menu_entries[hunk].disabled
	plan.menu_entries[ai].activate(mut host)
	assert count_events(&host, 'dispatch') == 0
	plan.menu_entries[4].activate(mut host)
	assert host.events.last().action == .add_cursor_above
	assert host.events.last().skip_soft_wrap && host.events.last().id == 7
	no_ai := selection_dropdown(&focus, &popover, &EditorSnapshot{has_diff_hunks: true, has_selection: true}, true, mut host)
	assert index_of_entry(&no_ai, 'Add to Agent Thread') == -1
	assert no_ai.menu_entries.len == 19
	assert !no_ai.menu_entries[index_of_entry(&no_ai, 'Next Hunk')].disabled
}

fn all_features() EditorSnapshot {
	return EditorSnapshot{supports_inlay_hints: true, supports_semantic_tokens: true, supports_code_lens: true,
		supports_minimap: true, has_minimap: true, has_edit_prediction_provider: true,
		show_edit_predictions: true, is_full: true, supports_inline_diagnostics: true,
		inline_diagnostics_enabled: true, diagnostics_enabled: true, diagnostics_severity_off: true,
		show_line_numbers: true, selection_menu_enabled: true}
}

fn test_editor_settings_capabilities_disabled_documentation_and_source_order() {
	counter := arc.new_atomic(0)
	editor := tracked_handle(4, .editor, &counter)
	weak := editor.downgrade()
	focus := tracked_handle(7, .focus, &counter)
	popover := tracked_handle(8, .popover, &counter)
	mut host := new_host(&counter)
	filesystems := []arc.Arc[NativeLease]{}
	features := all_features()
	plan := settings_dropdown(&weak, &focus, &popover, &filesystems, &features, &Settings{}, mut host)
	assert plan.menu_entries[0].label == 'Inlay Hints' && plan.menu_entries[1].label == 'Inline Values'
	assert plan.menu_entries[2].label == 'Semantic Highlights' && plan.menu_entries[3].label == 'Code Lens'
	assert plan.menu_entries[4].label == 'Minimap' && plan.menu_entries[4].toggled
	prediction := index_of_entry(&plan, 'Edit Predictions')
	diagnostic := index_of_entry(&plan, 'Diagnostics')
	inline_diagnostic := index_of_entry(&plan, 'Inline Diagnostics')
	assert plan.menu_entries[prediction].disabled && !plan.menu_entries[prediction].toggled
	assert plan.menu_entries[prediction].documentation_on_left
	assert plan.menu_entries[prediction].documentation.contains('excluded files list')
	assert !plan.menu_entries[diagnostic].toggled
	assert plan.menu_entries[inline_diagnostic].disabled && !plan.menu_entries[inline_diagnostic].toggled
	assert plan.menu_entries[inline_diagnostic].documentation.contains('regular diagnostics')
	plan.menu_entries[prediction].activate(mut host)
	assert count_events(&host, 'editor_action') == 0
	plan.menu_entries[0].activate(mut host)
	assert host.events.last().action == .toggle_inlay_hints
	assert editor.strong_count() == 1
	assert index_of_entry(&plan, 'Diff Against Default Branch') == -1
	minimal := settings_dropdown(&weak, &focus, &popover, &filesystems, &EditorSnapshot{}, &Settings{}, mut host)
	assert index_of_entry(&minimal, 'Inline Values') == -1
	assert index_of_entry(&minimal, 'Diagnostics') == -1
	assert index_of_entry(&minimal, 'Edit Predictions') == -1
}

fn test_mode_and_diff_callbacks_use_captured_values_and_mutually_disable_modes() {
	counter := arc.new_atomic(0)
	editor := tracked_handle(4, .editor, &counter)
	weak := editor.downgrade()
	focus := tracked_handle(7, .focus, &counter)
	popover := tracked_handle(8, .popover, &counter)
	filesystems := [tracked_handle(9, .filesystem, &counter)]
	mut host := new_host(&counter)
	settings := Settings{diff_base: .default_branch, vim_mode: true, helix_mode: false}
	plan := settings_dropdown(&weak, &focus, &popover, &filesystems, &EditorSnapshot{}, &settings, mut host)
	plan.menu_entries[index_of_entry(&plan, 'Diff Against Default Branch')].activate(mut host)
	assert host.events.last().diff_base == .head && host.events.last().id == 9
	plan.menu_entries[index_of_entry(&plan, 'Vim Mode')].activate(mut host)
	assert !host.configuration.vim_mode && !host.configuration.helix_mode
	assert host.events[host.events.len - 3].kind == 'vim_mode'
	assert host.events[host.events.len - 2].kind == 'helix_mode'
	assert host.events.last().kind == 'refresh'
	plan.menu_entries[index_of_entry(&plan, 'Helix Mode')].activate(mut host)
	assert !host.configuration.vim_mode && host.configuration.helix_mode
	assert host.events[host.events.len - 3].kind == 'helix_mode'
	assert host.events[host.events.len - 2].kind == 'vim_mode'
	assert host.events.last().kind == 'refresh'
	plan.menu_entries[index_of_entry(&plan, 'Helix Mode')].activate(mut host)
	assert host.configuration.helix_mode
	assert count_events(&host, 'refresh') == 3
}

fn expired_editor_callback(counter &arc.Atomic[int]) MenuEntry {
	editor := tracked_handle(21, .editor, counter)
	weak := editor.downgrade()
	return editor_toggle('Line Numbers', false, .toggle_line_numbers, &weak, false, '')
}

fn expired_workspace_bar(counter &arc.Atomic[int], mut host FixtureHost) QuickActionBar {
	workspace := tracked_handle(31, .workspace, counter)
	return make_bar(&workspace, counter, mut host)
}

fn test_weak_editor_callbacks_and_workspace_do_not_extend_native_lifetimes() {
	counter := arc.new_atomic(0)
	mut host := new_host(&counter)
	entry := expired_editor_callback(&counter)
	assert counter.load() == 1
	entry.activate(mut host)
	assert count_events(&host, 'editor_action') == 0
	mut bar := expired_workspace_bar(&counter, mut host)
	assert counter.load() == 2
	editor := tracked_handle(4, .editor, &counter)
	bar.set_active_pane_item(ItemRef{handle: &editor}, mut host)
	plan := bar.render(mut host)
	settings := index_of_child(&plan, 'editor-settings')
	assert index_of_entry(&plan.children[settings], 'Diff Against Default Branch') == -1
}

fn owned_button(counter &arc.Atomic[int]) Node {
	focus := tracked_handle(7, .focus, counter)
	search := tracked_handle(8, .search_bar, counter)
	return new_button('test', .search, true, Action{kind: .find}, focus, 'Find',
		Handler{kind: .search, action: Action{kind: .find}, strong: [search]}).render()
}

fn consume_button(node Node, mut host FixtureHost) {
	node.activate(mut host)
	assert node.tooltip[0].focus_handles[0].get().id == 7
}

fn test_consumed_button_owns_captures_until_rendered_node_is_dropped() {
	counter := arc.new_atomic(0)
	mut host := new_host(&counter)
	node := owned_button(&counter)
	assert counter.load() == 0
	consume_button(node, mut host)
	assert counter.load() == 2
	assert count_events(&host, 'search') == 1
}

fn close_bar_and_render(counter &arc.Atomic[int]) {
	workspace := tracked_handle(3, .workspace, counter)
	editor := tracked_handle(4, .editor, counter)
	mut host := new_host(counter)
	mut bar := make_bar(&workspace, counter, mut host)
	bar.set_active_pane_item(ItemRef{handle: &editor}, mut host)
	plan := bar.render(mut host)
	assert plan.children.len == 3
}

fn test_full_bar_render_releases_all_native_entities_subscriptions_and_captures() {
	counter := arc.new_atomic(0)
	close_bar_and_render(&counter)
	assert counter.load() == 11
}
