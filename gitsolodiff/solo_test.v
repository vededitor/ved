module gitsolodiff

import sync.arc

struct TestHost {
mut:
	config           Settings
	existing         []ExistingView
	resolve          bool = true
	markers          []arc.Weak[Identity]
	plans            []MultiBufferPlan
	views            []SoloDiffView
	bound            []arc.Arc[Identity]
	activated        []u64
	focused          []u64
	serializes       bool = true
	scrollbar        bool
	origin_moves     int
	settings_watches int
	toggles          int
	editor_style     DiffStyle
	removed          int
	ranges           []PointRange
	context          u32
	notifications    int
	selections       []AnchorRange
	excerpt          ?Excerpt
	statuses         []SecondaryStatus
	status           ?StatusEntry
	diff_count       int
	actions          []Action
	stages           []StageRequest
	fail_stage       bool
	called           []string
	file_name        ?string
	compact_path     ?string
}

fn (h &TestHost) settings() Settings { return h.config }

fn (h &TestHost) repository_id(repository u64) u64 { return repository + 100 }

fn (h &TestHost) existing_views(_ u64) []ExistingView {
	mut out := []ExistingView{}
	for v in h.existing {
		out << ExistingView{ identity: v.identity.clone(), repository_id: v.repository_id, repo_path: v.repo_path.clone() }
	}
	return out
}

fn (h &TestHost) repo_path_to_project_path(_ u64, path &string) ?string {
	if !h.resolve { return none }
	return 'project/${*path}'
}

fn (h &TestHost) workspace_project(_ u64) arc.Arc[Identity] { return arc.new(Identity{ id: 3 }) }

fn (h &TestHost) buffer_snapshot(_ u64) BufferSnapshot {
	return BufferSnapshot{ max_point: Point{ row: 20 }, remote_id: 11, capability: 'read-write' }
}

fn (h &TestHost) hunks_intersecting_buffer(_ u64, _ u64, first Anchor, last Anchor) []Hunk {
	assert first.buffer_id == 11 && first.kind == .minimum && last.kind == .maximum
	return [Hunk{ range: PointRange{ start: Point{ row: 10 }, end: Point{ row: 11 } } }]
}

fn (h &TestHost) editor_diff_style(_ u64) DiffStyle { return h.editor_style }

fn (h &TestHost) editor_selection_snapshot(_ u64) SelectionSnapshot {
	return SelectionSnapshot{ ranges: h.selections.clone(), newest_head: Anchor{ buffer_id: 11, offset: 10 }, diff_hunk_count: h.diff_count }
}

fn (h &TestHost) excerpt_containing(_ u64, _ Anchor) ?Excerpt { return h.excerpt }

fn (h &TestHost) hunks_in_ranges(_ u64, ranges &[]AnchorRange) []SecondaryStatus {
	if ranges.len == 0 { return []SecondaryStatus{} }
	return h.statuses.clone()
}

fn (h &TestHost) status_for_path(_ u64, _ &string) ?StatusEntry {
	if status := h.status {
		return StatusEntry{ repo_path: status.repo_path.clone(), has_staged: status.has_staged, has_unstaged: status.has_unstaged, status_code: status.status_code, diff_stat: status.diff_stat }
	}
	return none
}

fn (h &TestHost) focus_handle(editor u64) u64 { return editor + 1000 }

fn (h &TestHost) buffer_file_name(_ u64) ?string {
	if value := h.file_name { return value.clone() }
	return none
}

fn (h &TestHost) buffer_compact_path(_ u64) ?string {
	if value := h.compact_path { return value.clone() }
	return none
}

fn (h &TestHost) debug_repo_path(path &string) string { return '"${*path}"' }

fn (h &TestHost) display_repo_path(path &string) string { return path.clone() }

fn (h &TestHost) translate_editor_event(event string) []string { return ['item:${event}'] }

fn (h &TestHost) editor_act_as(editor u64, _ EntityType) ?arc.Arc[Identity] {
	return arc.new(Identity{ id: editor + 1 })
}

fn (h &TestHost) project_items(_ u64) []ProjectItem {
	return [ProjectItem{ id: 11, path: 'src/a.rs' }]
}

fn (h &TestHost) active_project_path(_ u64) ?string { return 'project/src/a.rs' }

fn (h &TestHost) editor_can_save(_ u64) bool { return true }

fn (h &TestHost) file_status_label_color(status int) u32 { return u32(status + 10) }

fn (h &TestHost) item_solo_view(item u64) ?arc.Arc[Identity] {
	for owner in h.bound { if owner.get().id == item { return owner.clone() } }
	return none
}

fn (h &TestHost) git_status_icon(status int) Node {
	return Node{ kind: 'GitStatus', text: status.str() }
}

fn (mut h TestHost) activate_item(_ u64, item &arc.Arc[Identity], focus bool, history bool) {
	assert focus && history
	h.activated << item.get().id
}

fn (mut h TestHost) focus(handle u64) { h.focused << handle }

fn (mut h TestHost) open_buffer(_ u64, path string) !arc.Arc[Identity] {
	assert path == 'project/src/a.rs'
	return arc.new(Identity{ id: 11 })
}

fn (mut h TestHost) open_uncommitted_diff(_ u64, buffer arc.Arc[Identity]) !arc.Arc[Identity] {
	assert buffer.get().id == 11
	return arc.new(Identity{ id: 12 })
}

fn (mut h TestHost) create_view_identity() arc.Arc[Identity] { return arc.new(Identity{ id: 14 }) }

fn (mut h TestHost) create_multibuffer(plan MultiBufferPlan) arc.Arc[Identity] {
	h.plans << plan
	return arc.new(Identity{ id: 15 })
}

fn (mut h TestHost) create_splittable_editor(style DiffStyle, _ arc.Arc[Identity], _ arc.Arc[Identity], _ arc.Arc[Identity]) arc.Arc[Identity] {
	h.editor_style = style
	return arc.new(Identity{ id: 16 })
}

fn (mut h TestHost) set_should_serialize(_ u64, value bool) { h.serializes = value }

fn (mut h TestHost) set_diff_scrollbar_markers(_ u64, value bool) { h.scrollbar = value }

fn (mut h TestHost) go_to_next_hunk_from_origin(_ u64, point Point, wrap bool) {
	assert point.row == 0 && point.column == 0 && wrap
	h.origin_moves++
}

fn (mut h TestHost) observe_settings(_ arc.Weak[Identity]) Subscription {
	h.settings_watches++
	marker := arc.new(Identity{ id: 1 })
	h.markers << marker.downgrade()
	return Subscription{ id: 1, marker: marker }
}

fn (mut h TestHost) add_view_to_active_pane(_ u64, view SoloDiffView, activate bool) arc.Arc[Identity] {
	assert activate
	result := view.identity.clone()
	h.views << view
	return result
}

fn (mut h TestHost) toggle_split(_ u64) {
	h.toggles++
	h.editor_style = if h.editor_style == .split { DiffStyle.unified } else { DiffStyle.split }
}

fn (mut h TestHost) remove_excerpts_for_buffer_path(_ u64, _ u64) { h.removed++ }

fn (mut h TestHost) update_excerpts_for_buffer_path(_ u64, _ arc.Arc[Identity], ranges []PointRange, count u32, _ arc.Arc[Identity]) {
	h.ranges = ranges
	h.context = count
}

fn (mut h TestHost) notify() { h.notifications++ }

fn (mut h TestHost) defer_action(action Action) { h.actions << action }

fn (mut h TestHost) schedule_stage(request StageRequest) { h.stages << request }

fn (mut h TestHost) stage_entries(_ u64, paths []string, stage bool) ! {
	assert paths == ['src/a.rs']
	if h.fail_stage { return error('disk') }
	h.called << if stage { 'stage' } else { 'unstage' }
}

fn (mut h TestHost) editor_deactivated(_ u64) { h.called << 'deactivated' }

fn (mut h TestHost) set_nav_history(_ u64, history string) { h.called << history }

fn (mut h TestHost) editor_navigate(_ u64, data arc.Arc[NavData]) bool {
	h.called << data.get().payload.clone()
	return true
}

fn (mut h TestHost) editor_added_to_workspace(_ u64, _ u64) { h.called << 'added' }

fn (mut h TestHost) save_editor(_ u64, _ SaveOptions, _ arc.Arc[Identity]) ! { h.called << 'save' }

fn view_for(workspace &arc.Arc[Identity], mut host TestHost) SoloDiffView {
	return new_view(arc.new(Identity{ id: 3 }), arc.new(Identity{ id: 7 }), 'src/a.rs'.clone(), arc.new(Identity{ id: 11 }), arc.new(Identity{ id: 12 }), workspace.clone(), mut host)
}

fn test_open_reuses_matching_view_and_retains_pending_workspace() {
	workspace := arc.new(Identity{ id: 9 })
	mut host := TestHost{}
	host.existing << ExistingView{ identity: arc.new(Identity{ id: 20 }), repository_id: 107, repo_path: 'src/a.rs' }
	task := open_or_focus(StatusEntry{ repo_path: 'src/a.rs' }, arc.new(Identity{ id: 7 }), workspace.downgrade(), mut host)
	assert task.state == .ready && host.activated == [u64(20)] && host.focused == [u64(1020)]
	owner := run_open(task, mut host) or { panic(err) }
	assert owner.get().id == 20 && host.views.len == 0
	mut fresh := TestHost{}
	pending := open_or_focus(StatusEntry{ repo_path: 'src/a.rs' }, arc.new(Identity{ id: 7 }), workspace.downgrade(), mut fresh)
	assert pending.state == .pending && workspace.strong_count() == 2
	result := run_open(pending, mut fresh) or { panic(err) }
	assert result.get().id == 14 && fresh.views.len == 1
	assert !fresh.serializes && fresh.origin_moves == 1 && fresh.settings_watches == 1
	assert !fresh.plans[0].headers && fresh.plans[0].ranges[0].start.row == 10
}

fn expired_workspace() arc.Weak[Identity] {
	owner := arc.new(Identity{ id: 9 })
	return owner.downgrade()
}

fn test_open_errors_and_full_file_excerpts() {
	mut host := TestHost{ resolve: false }
	missing := open_or_focus(StatusEntry{ repo_path: 'src/a.rs' }, arc.new(Identity{ id: 7 }), expired_workspace(), mut host)
	assert missing.state == .failed && missing.failure == 'workspace was dropped'
	workspace := arc.new(Identity{ id: 9 })
	bad_path := open_or_focus(StatusEntry{ repo_path: 'src/a.rs' }, arc.new(Identity{ id: 7 }), workspace.downgrade(), mut host)
	assert bad_path.state == .failed && bad_path.failure.contains('could not resolve repository path')
	host.config = Settings{ show_full_file: true, context_lines: 3 }
	mut view := view_for(&workspace, mut host)
	assert host.plans[0].context_lines == 0 && host.plans[0].ranges[0].end.row == 20 && host.scrollbar
	set_showing_full_file(mut view, false, mut host)
	assert !host.scrollbar && host.context == 3 && host.ranges[0].start.row == 10 && host.removed == 1
	set_showing_full_file(mut view, false, mut host)
	assert host.removed == 1
}

fn test_settings_toggle_only_on_global_style_change() {
	workspace := arc.new(Identity{ id: 9 })
	mut host := TestHost{}
	mut view := view_for(&workspace, mut host)
	host.editor_style = .split
	on_settings_changed(mut view, mut host)
	assert host.toggles == 0 && host.notifications == 0
	host.config = Settings{ diff_style: .split }
	on_settings_changed(mut view, mut host)
	assert host.toggles == 0 && host.notifications == 1
	host.config = Settings{ diff_style: .unified }
	on_settings_changed(mut view, mut host)
	assert host.toggles == 1 && host.notifications == 2
}

fn test_button_states_selection_excerpt_and_secondary_status_matrix() {
	workspace := arc.new(Identity{ id: 9 })
	mut host := TestHost{ diff_count: 1, excerpt: Excerpt{ start: Anchor{ offset: 0 }, end: Anchor{ offset: 20 } } }
	view := view_for(&workspace, mut host)
	for secondary in [SecondaryStatus.has_secondary, .addition_pending, .overlap, .no_secondary,
		.removal_pending] {
		host.statuses = [secondary]
		state := button_states(&view, &host)
		assert state.stage == (secondary in [.has_secondary, .addition_pending, .overlap])
		assert state.unstage == (secondary in [.overlap, .no_secondary, .removal_pending])
		assert state.restore && state.prev_next && !state.selection && state.stage_file
	}
	host.excerpt = none
	assert !button_states(&view, &host).restore
	host.selections = [AnchorRange{ start: Anchor{ offset: 1 }, end: Anchor{ offset: 2 } }]
	host.statuses = [.overlap]
	state := button_states(&view, &host)
	assert state.selection && state.stage && state.unstage
}

fn test_toolbars_preview_buttons_disable_dispatch_and_stage_errors() {
	workspace := arc.new(Identity{ id: 9 })
	mut host := TestHost{ config: Settings{ status_style: .icon }, status: StatusEntry{ has_staged: true, status_code: 4, diff_stat: DiffStat{ added: 8, deleted: 2 } } }
	mut view := view_for(&workspace, mut host)
	host.bound << view.identity.clone()
	mut toolbar := new_git_toolbar()
	assert set_active_pane_item(mut toolbar, u64(14), true, &host) == .primary_right
	git := render_git_toolbar(&toolbar, &view, &host)
	assert git.children[0].kind == 'DiffStat' && git.children[0].added == 8
	assert git.children[6].children[0].text == 'Unstage All'
	activate_toolbar(&git.children[2].children[0], &toolbar, mut view, mut host)
	assert host.actions.len == 0
	activate_toolbar(&git.children[6].children[0], &toolbar, mut view, mut host)
	assert host.stages.len == 1 && !host.stages[0].stage
	activate_toolbar(&git.children[8], &toolbar, mut view, mut host)
	assert host.actions == [Action.commit] && host.focused == [u64(1016)]
	style := render_style_toolbar(&toolbar, &view, &host)
	assert style.children[0].tooltip == 'Show Full File' && style.children[3].kind == 'GitStatus'
	activate_toolbar(&style.children[0], &toolbar, mut view, mut host)
	assert view.showing_full_file
	host.fail_stage = true
	request := StageRequest{ repository: view.repository.clone(), workspace: view.workspace.clone(), path: view.repo_path.clone(), stage: true }
	run_stage(&request, mut host) or {
		assert err.msg() == 'failed to stage file: disk'
		return
	}
	assert false
}

fn test_item_identity_breadcrumbs_and_editor_delegation() {
	workspace := arc.new(Identity{ id: 9 })
	mut host := TestHost{ config: Settings{ status_style: .label_color, buffer_font: 'Mono' }, status: StatusEntry{ status_code: 2 } }
	view := view_for(&workspace, mut host)
	assert tab_content_text(&view, &host) == 'src/a.rs'
	assert (tab_tooltip_text(&view, &host) or { '' }) == 'src/a.rs'
	assert tab_icon().text == 'Diff'
	assert act_as_type(&view, .splittable_editor, &host) == none
	own := act_as_type(&view, .solo_diff, &host) or { panic('self') }
	assert arc.ptr_eq(&own, &view.identity)
	crumbs := breadcrumbs(&view, &host)
	assert crumbs.highlights[0].end == 8 && crumbs.highlights[0].color == 12 && crumbs.font == 'Mono'
	assert breadcrumb_location() == .primary_left
	assert to_item_events('changed', &host) == ['item:changed']
	assert telemetry_event_text() or { '' } == 'Solo Diff View Opened'
	deactivated(&view, mut host)
	set_nav_history(&view, 'history', mut host)
	assert navigate(&view, arc.new(NavData{ payload: 'navigation' }), mut host)
	added_to_workspace(&view, 9, mut host)
	assert can_save(&view, &host)
	save(&view, SaveOptions{}, arc.new(Identity{ id: 3 }), mut host) or { panic(err) }
	assert host.called == ['deactivated', 'history', 'navigation', 'added', 'save']
	assert for_each_project_item(&view, &host)[0].id == 11
	assert (active_project_path(&view, &host) or { '' }) == 'project/src/a.rs'
}

fn weak_toolbar(mut host TestHost) Toolbar {
	workspace := arc.new(Identity{ id: 9 })
	view := view_for(&workspace, mut host)
	return Toolbar{ solo_diff: [view.identity.downgrade()] }
}

fn test_toolbar_and_settings_subscription_do_not_outlive_view() {
	mut host := TestHost{}
	toolbar := weak_toolbar(mut host)
	assert solo_diff(&toolbar) == none
	assert host.markers[0].upgrade() == none
	assert render_style_toolbar(&toolbar, none, &host).kind == 'Empty'
	assert render_git_toolbar(&toolbar, none, &host).kind == 'Empty'
}
