module tabswitcher

import sync.arc

struct PaneRecord {
	identity arc.Arc[Identity]
mut:
	items   []arc.Arc[Identity]
	active  int
	history []u64
	preview ?u64
}

struct Activation {
	pane    u64
	index   int
	focus   bool
	history bool
}

struct Move {
	source      u64
	destination u64
	item        u64
	index       int
}

struct TestHost {
mut:
	panes             []PaneRecord
	items             map[u64]ItemSnapshot
	recent            map[u64]u64
	workspace_panes   []int
	focused_dock      int = -1
	modifiers_value   u32
	preview           bool
	query_order       []int
	deferred          []DeferredQuery
	observers         []arc.Weak[Core]
	picker_owners     []arc.Weak[Core]
	modals            []TabSwitcher
	picker_searchable bool
	picker_width      f32
	actions           []ToggleAction
	observed          bool
	cycles            int
	dismissals        int
	confirmations     int
	notifications     int
	activations       []Activation
	closes            []string
	clone_requests    []CloneRequest
	clone_items       []arc.Arc[Identity]
	moves             []Move
	added             []arc.Arc[Identity]
	stopped           int
	errors            []string
	diagnostics       Diagnostics = .all
	severity          []int
	decoration_kind   DecorationKind = .dot
	git_enabled       bool           = true
}

fn (h &TestHost) workspace_snapshot(_ u64) WorkspaceSnapshot { return workspace_snapshot_for(h) }

fn workspace_snapshot_for(h &TestHost) WorkspaceSnapshot {
	mut panes := []arc.Arc[Identity]{}
	for index in h.workspace_panes { panes << h.panes[index].identity.clone() }
	mut docks := []Dock{}
	if h.focused_dock >= 0 {
		docks << Dock{ focused: true, pane: [h.panes[h.focused_dock].identity.clone()] }
	}
	active := &h.panes[0]
	return WorkspaceSnapshot{ panes: panes, active_pane: active.identity.clone(), docks: docks, recent: h.recent.clone(), database_id: u64(99), active_item: active.items[active.active].get().id }
}

fn (h &TestHost) project(_ u64) arc.Arc[Identity] { return arc.new(Identity{ id: 70 }) }

fn (h &TestHost) pane_snapshot(id u64) PaneSnapshot { return pane_snapshot_for(h, id) }

fn pane_snapshot_for(h &TestHost, id u64) PaneSnapshot {
	for pane in h.panes {
		if pane.identity.get().id != id { continue }
		mut items := []arc.Arc[Identity]{}
		for item in pane.items { items << item.clone() }
		active := if pane.items.len > 0 && pane.active < pane.items.len {
			?u64(pane.items[pane.active].get().id)
		} else {
			?u64(none)
		}
		return PaneSnapshot{ items: items, active_index: pane.active, active_item: active, activation_history: pane.history.clone(), preview_item: pane.preview }
	}
	return PaneSnapshot{}
}

fn (h &TestHost) tab_details(items &[]arc.Arc[Identity]) []int {
	return []int{len: items.len, init: index + 1}
}

fn (h &TestHost) item_snapshot(item u64) ItemSnapshot { return h.items[item].clone() }

fn (h &TestHost) modifiers() u32 { return h.modifiers_value }

fn (h &TestHost) settings() Settings { return Settings{ show_file_preview: h.preview } }

fn (h &TestHost) item_settings() ItemSettings {
	return ItemSettings{ git_status: h.git_enabled, show_diagnostics: h.diagnostics }
}

fn (h &TestHost) item_tab_icon(item u64) ?Icon {
	if item == 4 { return none }
	return Icon{ name: 'File' }
}

fn (h &TestHost) project_entry(_ u64, _ &ProjectPath) ?Entry { return Entry{ ignored: true } }

fn (h &TestHost) git_status_summary(_ u64, _ &ProjectPath) ?int { return 2 }

fn (h &TestHost) git_label_color(status int, ignored bool, selected bool) u32 {
	assert status == 2 && ignored
	return if selected { u32(21) } else { u32(22) }
}

fn (h &TestHost) diagnostic_severities(_ u64, _ &ProjectPath) []int { return h.severity.clone() }

fn (h &TestHost) diagnostic_decoration(severity ?int) ?IconDecoration {
	if value := severity {
		return IconDecoration{ kind: h.decoration_kind, color: u32(value + 30) }
	}
	return none
}

fn (h &TestHost) selected_background() u32 { return 40 }

fn (h &TestHost) element_background() u32 { return 41 }

fn (h &TestHost) tab_content(item u64, params TabContentParams) Node {
	assert params.selected && !params.deemphasized && params.max_title_len == 18446744073709551615 && params.truncate_title_middle
	return Node{ kind: 'TabContent', text: 'item:${item}:detail:${params.detail}:preview:${params.preview}' }
}

fn (h &TestHost) item_indicator(_ &arc.Arc[Identity]) ?Node {
	return Node{ kind: 'Indicator', color: 55 }
}

fn (h &TestHost) picker_focus(picker u64) arc.Arc[Identity] {
	return arc.new(Identity{ id: picker + 100 })
}

fn (mut h TestHost) observe_new_workspaces() { h.observed = true }

fn (mut h TestHost) register_action(_ u64, action ToggleAction) { h.actions << action }

fn (mut h TestHost) subscribe_workspace_detached(_ arc.Arc[Identity], switcher arc.Weak[Core]) {
	h.observers << switcher
}

fn (mut h TestHost) create_picker(owner arc.Weak[Core], searchable bool, width f32) arc.Arc[Identity] {
	h.picker_owners << owner
	h.picker_searchable = searchable
	h.picker_width = width
	return arc.new(Identity{ id: 77 })
}

fn (mut h TestHost) toggle_modal(_ u64, switcher TabSwitcher) { h.modals << switcher }

fn (mut h TestHost) cycle_selection(_ u64) { h.cycles++ }

fn (mut h TestHost) emit_dismiss(_ &arc.Arc[Core]) { h.dismissals++ }

fn (mut h TestHost) dispatch_confirm() { h.confirmations++ }

fn (mut h TestHost) defer_query(request DeferredQuery) { h.deferred << request }

fn (mut h TestHost) fuzzy_match(candidates &[]Candidate, _ &string, max_results int) []int {
	assert max_results == 10000 && candidates.len == 4 && candidates[0].id == 0
	return h.query_order.clone()
}

fn (mut h TestHost) notify_picker(_ u64) { h.notifications++ }

fn (mut h TestHost) activate_item(pane u64, index int, focus bool, history bool) {
	h.activations << Activation{ pane: pane, index: index, focus: focus, history: history }
}

fn (mut h TestHost) close_items_with_project_path(_ u64, path ProjectPath, intent bool, all bool) {
	assert intent && all
	h.closes << 'all:${path.path}'
}

fn (mut h TestHost) close_item_detached_and_log(pane u64, item u64, intent bool) {
	assert intent
	h.closes << '${pane}:${item}'
}

fn (mut h TestHost) start_clone_on_split(item arc.Arc[Identity], database ?u64, request CloneRequest) {
	assert (database or { 0 }) == 99
	h.clone_items << item
	h.clone_requests << request
}

fn (mut h TestHost) add_item(_ u64, item arc.Arc[Identity], focus bool, history bool) {
	assert focus && history
	h.added << item
}

fn (mut h TestHost) move_item(source u64, destination u64, item u64, index int, focus bool) {
	assert focus
	h.moves << Move{ source: source, destination: destination, item: item, index: index }
}

fn (mut h TestHost) stop_propagation() { h.stopped++ }

fn (mut h TestHost) log_error(message string) { h.errors << message }

fn make_host() TestHost {
	return TestHost{ panes: [
		PaneRecord{ identity: arc.new(Identity{ id: 10 }), items: [
			arc.new(Identity{ id: 1 }),
			arc.new(Identity{ id: 2 }),
		], active: 0, history: [
			u64(1),
			2,
		], preview: u64(2) },
		PaneRecord{ identity: arc.new(Identity{ id: 20 }), items: [
			arc.new(Identity{ id: 3 }),
			arc.new(Identity{ id: 4 }),
		], active: 0, history: [
			u64(4),
			3,
		] },
	], items: {
		u64(1): ItemSnapshot{ path: ProjectPath{ worktree: 1, path: 'same' }, single_file_path: ProjectPath{ worktree: 1, path: 'same' }, text: 'first', can_split: true }
		u64(2): ItemSnapshot{ path: ProjectPath{ worktree: 1, path: 'second' }, single_file_path: ProjectPath{ worktree: 1, path: 'second' }, text: 'second', can_split: true }
		u64(3): ItemSnapshot{ path: ProjectPath{ worktree: 1, path: 'same' }, single_file_path: ProjectPath{ worktree: 1, path: 'same' }, text: 'third', can_split: true }
		u64(4): ItemSnapshot{ text: 'terminal' }
	}, recent: {
		u64(1): u64(5)
		u64(2): u64(20)
		u64(3): u64(10)
	}, workspace_panes: [0, 1] }
}

fn make_switcher(workspace &arc.Arc[Identity], all bool, open_active bool, last bool, mut host TestHost) TabSwitcher {
	mut original := []OriginalItem{}
	for pane in host.panes {
		original << OriginalItem{ pane: pane.identity.clone(), index: pane.active }
	}
	return new_switcher(arc.new(Identity{ id: 70 }), last, host.panes[0].identity.downgrade(), workspace.downgrade(), all, open_active, original, mut host)
}

fn run_pending(mut host TestHost) {
	request := host.deferred.pop()
	run_deferred(&request, mut host)
}

fn render_item(switcher &TabSwitcher, index int, selected bool, host &Host) Node {
	core := switcher.core.get()
	rlock core.state {
		return render_match(&core.state.delegate[0], index, selected, host) or { panic('row') }
	}
}

fn test_registration_dock_selection_and_existing_modal_cycles() {
	mut host := make_host()
	workspace := arc.new(Identity{ id: 90 })
	initialize(mut host)
	register(90, mut host)
	host.focused_dock = 1
	open(workspace.clone(), false, false, false, mut host)
	assert host.observed && host.actions == [ToggleAction.toggle, .toggle_all, .open_in_active_pane]
	assert !host.picker_searchable && host.picker_width == 28
	modal := TabSwitcher{ core: host.modals[0].core.clone() }
	update_matches(&modal, '', mut host)
	assert match_ids(&modal) == [u64(3), 4]
	handle_toggle(workspace.clone(), &modal, .toggle, false, mut host)
	assert host.cycles == 1 && host.modals.len == 1
	assert render(&modal).retain[0].get().id == 77
}

fn test_local_history_initial_preview_and_selection_preservation() {
	mut host := make_host()
	host.preview = true
	workspace := arc.new(Identity{ id: 90 })
	switcher := make_switcher(&workspace, false, false, false, mut host)
	update_matches(&switcher, '', mut host)
	assert match_ids(&switcher) == [u64(2), 1] && selected_position(&switcher) == 1
	assert host.activations[0].index == 0 && !host.activations[0].focus
	select_index(&switcher, 0, mut host)
	host.panes[0].history = [u64(2), 1]
	update_matches(&switcher, '', mut host)
	assert match_ids(&switcher) == [u64(1), 2] && selected_position(&switcher) == 1
	update_matches(&switcher, 'ignored by nonsearchable picker', mut host)
	assert match_ids(&switcher) == [u64(1), 2] && selected_position(&switcher) == 0
}

fn test_global_deferred_history_path_dedup_and_fuzzy_order() {
	mut host := make_host()
	host.preview = true
	workspace := arc.new(Identity{ id: 90 })
	switcher := make_switcher(&workspace, true, true, false, mut host)
	update_matches(&switcher, '', mut host)
	assert match_ids(&switcher).len == 0 && host.deferred.len == 1
	run_pending(mut host)
	assert match_ids(&switcher) == [u64(2), 3, 4] && selected_position(&switcher) == 1
	assert host.activations.len == 0
	host.query_order = [3, 0, 2]
	update_matches(&switcher, 'query', mut host)
	run_pending(mut host)
	assert match_ids(&switcher) == [u64(4), 1] && selected_position(&switcher) == 0
}

fn test_modifier_release_confirms_or_dismisses_only_once() {
	mut host := make_host()
	host.modifiers_value = 3
	workspace := arc.new(Identity{ id: 90 })
	empty := make_switcher(&workspace, false, false, false, mut host)
	handle_modifiers_changed(&empty, 0, mut host)
	handle_modifiers_changed(&empty, 0, mut host)
	assert host.dismissals == 1
	normal := make_switcher(&workspace, false, false, false, mut host)
	update_matches(&normal, '', mut host)
	handle_modifiers_changed(&normal, 7, mut host)
	assert host.confirmations == 0
	handle_modifiers_changed(&normal, 1, mut host)
	assert host.confirmations == 1
	global := make_switcher(&workspace, true, false, false, mut host)
	handle_modifiers_changed(&global, 0, mut host)
	assert host.confirmations == 1 && host.dismissals == 1
}

fn test_confirm_and_cancel_restore_original_items_and_close_targets() {
	mut host := make_host()
	workspace := arc.new(Identity{ id: 90 })
	switcher := make_switcher(&workspace, false, false, false, mut host)
	update_matches(&switcher, '', mut host)
	confirm(&switcher, mut host)
	assert host.activations.len == 3 && !host.activations[0].focus && !host.activations[1].focus && host.activations[2].focus && host.activations[2].history
	dismissed(&switcher, mut host)
	assert host.activations.len == 3 && host.dismissals == 1
	handle_close_selected_item(&switcher, mut host)
	assert host.closes == ['10:1']
	cancel := make_switcher(&workspace, false, false, false, mut host)
	dismissed(&cancel, mut host)
	assert host.activations.len == 5 && host.dismissals == 2
}

fn test_open_in_active_pane_clone_move_and_close_all_paths() {
	mut host := make_host()
	workspace := arc.new(Identity{ id: 90 })
	switcher := make_switcher(&workspace, true, true, false, mut host)
	update_matches(&switcher, '', mut host)
	run_pending(mut host)
	confirm(&switcher, mut host)
	assert host.clone_items.len == 1 && host.clone_items[0].get().id == 3
	callback := CloneRequest{ pane: host.clone_requests[0].pane.clone() }
	complete_clone(&callback, arc.new(Identity{ id: 33 }), mut host)
	assert host.added.len == 1
	activate_close(&switcher, 1, mut host)
	assert host.closes == ['all:same'] && host.stopped == 1
	select_index(&switcher, 2, mut host)
	confirm(&switcher, mut host)
	assert host.moves.len == 1 && host.moves[0].source == 20 && host.moves[0].destination == 10 && host.moves[0].index == 2
	host.workspace_panes = [1]
	confirm(&switcher, mut host)
	assert host.moves.len == 1 && host.activations.last().pane == 20 && host.activations.last().index == 1
}

fn test_workspace_removal_sync_and_icon_diagnostic_rendering() {
	mut host := make_host()
	host.severity = [3, 1, 2]
	workspace := arc.new(Identity{ id: 90 })
	switcher := make_switcher(&workspace, false, false, false, mut host)
	update_matches(&switcher, '', mut host)
	host.panes[0].active = 1
	weak := switcher.core.downgrade()
	on_workspace_event(&weak, .item_removed, mut host)
	assert selected_position(&switcher) == 0
	row := render_item(&switcher, 0, false, &host)
	assert row.end_slot[0].close_right_mouse_up && row.end_slot[0].children[0].color == 55
	assert row.children[0].children[0].text == 'item:2:detail:2:preview:true'
	assert row.icon[0].icon.color == 22
	decoration := row.icon[0].decoration or { panic('decoration') }
	assert decoration.color == 31 && decoration.knockout == 41 && decoration.x == -2 && decoration.y == -2
	host.decoration_kind = .triangle
	host.diagnostics = .errors
	filtered := render_item(&switcher, 1, true, &host)
	assert filtered.icon[0].decoration == none && filtered.hover_slot.len == 1
}

fn pending_after_owner_drops(workspace &arc.Arc[Identity], mut host TestHost) DeferredQuery {
	switcher := make_switcher(workspace, true, false, false, mut host)
	update_matches(&switcher, '', mut host)
	return host.deferred.pop()
}

fn retain_and_release(workspace &arc.Arc[Identity], mut host TestHost) arc.Weak[Core] {
	request := pending_after_owner_drops(workspace, mut host)
	weak := request.core.downgrade()
	assert request.core.strong_count() == 1
	run_deferred(&request, mut host)
	switcher := TabSwitcher{ core: request.core.clone() }
	assert match_ids(&switcher) == [u64(2), 3, 1, 4]
	return weak
}

fn test_deferred_query_retains_actual_core_and_weak_observers_release() {
	mut host := make_host()
	workspace := arc.new(Identity{ id: 90 })
	weak := retain_and_release(&workspace, mut host)
	assert weak.upgrade() == none
	assert host.panes[0].identity.strong_count() == 1
	assert host.panes[0].items[0].strong_count() == 1
	assert host.observers[0].upgrade() == none && host.picker_owners[0].upgrade() == none
	assert from_settings(&Content{ tab_switcher: SettingsContent{ show_file_preview: true } }).show_file_preview
	assert name() == 'tab switcher' && placeholder_text() == 'Search all tabs…' && (no_matches_text() or { '' }) == 'No tabs'
	assert !select_on_hover() && separators_after_indices().len == 0
}
