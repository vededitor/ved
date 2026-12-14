module diffmultibuffer

import modules.project.lsplogstore as native

fn release_native(id u64) {
	assert id > 0
}

fn entity(id u64) native.Entity { return native.new_entity(id, release_native) }

fn make_view(identity &native.Entity, workspace &native.Entity) DiffMultibuffer {
	return DiffMultibuffer{ identity: identity.downgrade(), workspace: workspace.downgrade(), focus: entity(4), buffer: entity(5), diff_list: entity(6), split_editor: entity(7), subscription: entity(8), empty_label: 'No changes' }
}

fn make_path_key(path string) PathKey { return PathKey{ sort_prefix: u64(2), path: path } }

fn load_data(id u64, conflicts bool) LoadedBuffer {
	return LoadedBuffer{
		display_buffer: entity(1000 + id)
		main_buffer:    entity(2000 + id)
		diff:           entity(3000 + id)
		conflict_set:   if conflicts {
			[entity(4000 + id)]
		} else {
			[]native.Entity{}
		}
	}
}

fn range_at(start u64, end u64) MultiRange {
	return MultiRange{ start: MultiAnchor{ buffer_id: 1, token: start }, end: MultiAnchor{ buffer_id: 1, token: end } }
}

struct FakeHost {
	Adapter
mut:
	preferences           Settings
	state                 BufferState
	focus_state_value     FocusState
	bindings              []Binding
	buffer_bindings       []BufferBinding
	subscriptions         [][]native.Entity
	works                 []Work
	load_entries          []LoadEntry
	load_weaks            []native.WeakEntity
	loaded_weaks          []native.WeakEntity
	repo_weaks            []native.WeakEntity
	snapshot_weaks        []native.WeakEntity
	buffer_snapshot_weaks []native.WeakEntity
	subscription_weaks    []native.WeakEntity
	yield_weaks           []native.WeakEntity
	started               []u64
	blocked               []u64
	failed                []u64
	with_conflicts        []u64
	yield_ready           bool = true
	yields                int
	window_open           bool = true
	repo_available        bool = true
	awaiting              bool
	loading               bool
	worker_ready          bool = true
	conflict_paths        []string
	previous              []BufferPath
	locations             map[string]MultiAnchor
	path_lookup           map[u64]PathKey
	files                 map[u64]ProjectPath
	primary               SelectionState
	focused               SelectionState
	excerpt               ?TextRange
	excerpts              []TextRange
	missing_anchor        bool
	buffer_missing        bool
	dirty_buffers         []u64
	is_new                bool = true
	make_nonempty         bool = true
	added_paths           []string
	added_ranges          [][]PointRange
	diff_points           []PointRange
	conflict_points       []PointRange
	selected              []MultiRange
	effect                ScrollEffect
	staged                []MultiRange
	stage_value           bool
	restored              []native.Entity
	restore_result        []native.Entity
	folded                []u64
	events                []string
	errors                []string
	emitted               []EditorEvent
	remote_available      bool
	project_path          ?string
	status                ?FileStatus
	items                 []ProjectItem
	next_id               u64 = 50000
}

fn (mut host FakeHost) next() native.Entity {
	host.next_id++
	return entity(host.next_id)
}

fn (mut host FakeHost) create_focus() native.Entity { return entity(4) }

fn (mut host FakeHost) create_multibuffer(capability Capability) native.Entity {
	host.events << 'multibuffer:${capability}'
	return entity(5)
}

fn (mut host FakeHost) expand_all_hunks(_ &native.Entity) { host.events << 'expand_all' }

fn (mut host FakeHost) editor_style() string { return 'split' }

fn (mut host FakeHost) create_editor(style string, buffer native.Entity, project native.Entity, workspace native.Entity) native.Entity {
	assert style == 'split' && buffer.id() == 5 && project.id() == 2 && workspace.id() == 3
	host.events << 'create_editor'
	return entity(7)
}

fn (mut host FakeHost) configure(_ &native.Entity, configuration native.Entity) {
	assert configuration.id() == 20
	host.events << 'configure'
}

fn (mut host FakeHost) show_review_button(_ &native.Entity, show bool) {
	assert show
	host.events << 'review_button'
}

fn (mut host FakeHost) primary_editor(_ &native.Entity) native.Entity { return entity(9) }

fn (mut host FakeHost) bind(binding Binding) native.Entity {
	host.bindings << binding
	return host.next()
}

fn (mut host FakeHost) bind_buffer(binding BufferBinding) native.Entity {
	host.buffer_bindings << binding
	subscription := host.next()
	host.subscription_weaks << subscription.downgrade()
	return subscription
}

fn (mut host FakeHost) join_subscriptions(subscriptions []native.Entity) native.Entity {
	host.subscriptions << subscriptions
	return host.next()
}

fn (mut host FakeHost) detach(subscription native.Entity) {
	assert subscription.id() > 0
	host.events << 'detach'
}

fn (mut host FakeHost) settings() Settings { return host.preferences }

fn (mut host FakeHost) spawn(work Work) native.Entity {
	host.works << work
	return host.next()
}

fn (mut host FakeHost) diff_base(branch &native.Entity) DiffBaseView {
	return diff_base_view(branch.clone(), DiffBase{ kind: .merge, base: 'base', name: 'main' })
}

fn (mut host FakeHost) repository(_ &native.Entity) ?native.Entity {
	return if host.repo_available { ?native.Entity(entity(10)) } else { none }
}

fn (mut host FakeHost) set_repository(_ &native.Entity, repo []native.Entity) {
	host.repo_available = repo.len > 0
}

fn (mut host FakeHost) buffer_state(buffer &native.Entity) BufferState {
	if buffer.id() == 5 { return host.state }
	return BufferState{ dirty: buffer.id() in host.dirty_buffers }
}

fn (mut host FakeHost) project_to_repo(_ &native.Entity, _ &ProjectPath) ?string {
	return host.project_path
}

fn (mut host FakeHost) status_for_path(_ &native.Entity, _ &string) ?FileStatus {
	return host.status
}

fn (mut host FakeHost) had_conflict(_ &native.Entity, path &string) bool {
	return *path in host.conflict_paths
}

fn (mut host FakeHost) location(_ &native.Entity, path &PathKey) ?MultiAnchor {
	return host.locations[path.identity()] or { none }
}

fn (mut host FakeHost) select(_ &native.Entity, ranges []MultiRange, effect ScrollEffect) {
	host.selected = ranges
	host.effect = effect
	host.events << 'select:${effect}'
}

fn (mut host FakeHost) autoscroll_fit(_ &native.Entity) { host.events << 'autoscroll' }

fn (mut host FakeHost) selections(_ &native.Entity, side Side) SelectionState {
	return if side == .primary { host.primary.clone() } else { host.focused.clone() }
}

fn (mut host FakeHost) editor_buffer(_ &native.Entity, side Side) native.Entity {
	host.events << 'buffer:${side}'
	return entity(if side == .primary { u64(5) } else { u64(11) })
}

fn (mut host FakeHost) snapshot(buffer &native.Entity) Snapshot {
	owner := entity(10000 + buffer.id())
	host.snapshot_weaks << owner.downgrade()
	return Snapshot{ owner: owner, buffer_paths: host.previous.clone(), excerpts: host.excerpts.clone() }
}

fn (mut host FakeHost) excerpt_containing(_ &Snapshot, _ MultiRange) ?TextRange {
	return host.excerpt
}

fn (mut host FakeHost) anchor_in_buffer(_ &Snapshot, anchor TextAnchor) ?MultiAnchor {
	if host.missing_anchor { return none }
	return MultiAnchor{ buffer_id: anchor.buffer_id, token: anchor.token }
}

fn (mut host FakeHost) anchor_to_buffer(_ &Snapshot, anchor MultiAnchor) ?TextAnchor {
	if host.missing_anchor { return none }
	return TextAnchor{ buffer_id: anchor.buffer_id, token: anchor.token }
}

fn (mut host FakeHost) path_for_buffer(_ &Snapshot, id u64) ?PathKey {
	return host.path_lookup[id] or { none }
}

fn (mut host FakeHost) buffer_for_id(_ &native.Entity, id u64) ?native.Entity {
	if host.buffer_missing { return none }
	return entity(1000 + id)
}

fn (mut host FakeHost) file_path(buffer &native.Entity) ?ProjectPath {
	return host.files[buffer.id()] or { none }
}

fn (mut host FakeHost) stage_hunks(_ &native.Entity, stage bool, ranges []MultiRange) {
	host.stage_value = stage
	host.staged = ranges
	host.events << 'stage'
}

fn (mut host FakeHost) restore_hunks(_ &native.Entity, ranges []MultiRange) []native.Entity {
	host.staged = ranges
	return host.restore_result.clone()
}

fn (mut host FakeHost) apply_restore(_ &native.Entity, hunks []native.Entity) {
	host.restored = hunks
	host.events << 'restore'
}

fn (mut host FakeHost) go_to_hunk(_ &native.Entity) { host.events << 'next_hunk' }

fn (mut host FakeHost) focus_state(_ &native.Entity, _ &native.Entity) FocusState {
	return host.focus_state_value
}

fn (mut host FakeHost) emit(event EditorEvent) { host.emitted << event }

fn (mut host FakeHost) select_git_panel_entry(_ &native.Entity, path ProjectPath) {
	host.events << 'panel:${path.worktree_id}:${path.path}'
}

fn (mut host FakeHost) focus_handle(handle &native.Entity) { host.events << 'focus:${handle.id()}' }

fn (mut host FakeHost) editor_focus(_ &native.Entity) native.Entity { return entity(90) }

fn (mut host FakeHost) buffer_snapshot(buffer &native.Entity) BufferSnapshot {
	owner := entity(buffer.id() + 10000)
	host.buffer_snapshot_weaks << owner.downgrade()
	return BufferSnapshot{ owner: owner, remote_id: buffer.id() - 1000 }
}

fn (mut host FakeHost) diff_ranges(_ &native.Entity, _ &BufferSnapshot) []PointRange {
	return host.diff_points.clone()
}

fn (mut host FakeHost) conflict_ranges(_ &native.Entity, _ &BufferSnapshot) []PointRange {
	return host.conflict_points.clone()
}

fn (mut host FakeHost) context_lines() u32 { return 3 }

fn (mut host FakeHost) update_excerpts(_ &native.Entity, path PathKey, buffer native.Entity, ranges []PointRange, context_lines u32, diff native.Entity) bool {
	assert buffer.id() >= 1000 && diff.id() >= 3000 && context_lines == 3
	host.added_paths << path.path.clone()
	host.added_ranges << ranges
	if host.make_nonempty { host.state = BufferState{ empty: false } }
	return host.is_new
}

fn (mut host FakeHost) conflict_ranges_updated(_ &native.Entity, conflicts native.Entity) {
	host.events << 'conflict:${conflicts.id()}'
}

fn (mut host FakeHost) remove_conflict_buffers(_ &native.Entity, ids []u64) {
	host.events << 'remove_conflict:${ids}'
}

fn (mut host FakeHost) remove_excerpts(_ &native.Entity, path PathKey) {
	host.events << 'remove:${path.path}'
}

fn (mut host FakeHost) remote_id(buffer &native.Entity) u64 { return buffer.id() - 1000 }

fn (mut host FakeHost) load_buffers(_ &native.Entity) LoadBatch {
	mut entries := []LoadEntry{}
	for host.load_entries.len > 0 { entries << host.load_entries.pop_left() }
	mut repositories := []native.Entity{}
	if host.repo_available {
		repo := entity(10)
		host.repo_weaks << repo.downgrade()
		repositories << repo
	}
	return LoadBatch{ repo: repositories, was_loading: host.awaiting, entries: entries }
}

fn (mut host FakeHost) poll_load(load &native.Entity) LoadPoll {
	id := load.id()
	if id !in host.started { host.started << id }
	if id in host.blocked { return LoadPoll{} }
	if id in host.failed { return LoadPoll{ state: .ready, error_message: '' } }
	loaded := load_data(id, id in host.with_conflicts)
	host.remember_loaded(&loaded)
	return LoadPoll{ state: .ready, loaded: [loaded] }
}

fn (mut host FakeHost) remember_loaded(loaded &LoadedBuffer) {
	host.loaded_weaks << loaded.display_buffer.downgrade()
	host.loaded_weaks << loaded.main_buffer.downgrade()
	host.loaded_weaks << loaded.diff.downgrade()
	for index in 0 .. loaded.conflict_set.len {
		host.loaded_weaks << loaded.conflict_set[index].downgrade()
	}
}

fn (mut host FakeHost) yield_now() native.Entity {
	host.yields++
	task := host.next()
	host.yield_weaks << task.downgrade()
	return task
}

fn (mut host FakeHost) poll_yield(_ &native.Entity) PollState {
	return if host.yield_ready { .ready } else { .pending }
}

fn (mut host FakeHost) window_available() bool { return host.window_open }

fn (mut host FakeHost) fold_buffers(_ &native.Entity, ids []u64) {
	host.folded = ids
	host.events << 'fold_buffers'
}

fn (mut host FakeHost) notify() { host.events << 'notify' }

fn (mut host FakeHost) log_error(message string) { host.errors << message }

fn (mut host FakeHost) added_to_workspace(_ &native.Entity, _ &native.Entity) {
	host.events << 'added'
}

fn (mut host FakeHost) deactivate(_ &native.Entity) { host.events << 'deactivate' }

fn (mut host FakeHost) navigate(_ &native.Entity, data native.Entity) bool {
	return data.id() == 42
}

fn (mut host FakeHost) set_nav_history(_ &native.Entity, history native.Entity) {
	host.events << 'history:${history.id()}'
}

fn (mut host FakeHost) project_items(_ &native.Entity) []ProjectItem {
	mut out := []ProjectItem{}
	for item in host.items { out << ProjectItem{ id: item.id, value: item.value.clone() } }
	return out
}

fn (mut host FakeHost) save(_ &native.Entity, options SaveOptions, project native.Entity) native.Entity {
	assert options.format && project.id() == 2
	host.events << 'save'
	return host.next()
}

fn (mut host FakeHost) reload(_ &native.Entity, project native.Entity) native.Entity {
	assert project.id() == 2
	host.events << 'reload'
	return host.next()
}

fn (mut host FakeHost) base_loading(_ &native.Entity) bool { return host.loading }

fn (mut host FakeHost) task_ready(_ &native.Entity) bool { return host.worker_ready }

fn (mut host FakeHost) remote_button(_ &native.Entity) ?RenderPlan {
	return if host.remote_available {
		?RenderPlan(RenderPlan{ kind: 'remote_button' })
	} else {
		none
	}
}

fn (mut host FakeHost) close_keybinding(_ &native.Entity) string { return 'ctrl-w' }

fn (mut host FakeHost) dispatch_close() { host.events << 'close' }

fn add_load(mut host FakeHost, id u64, path string, status FileStatus) {
	load := entity(id)
	host.load_weaks << load.downgrade()
	host.load_entries << LoadEntry{ repo_path: path, status: status, load: load }
}

fn expired(weak &native.WeakEntity) bool {
	if live := weak.upgrade() {
		mut owner := live
		owner.release()
		return false
	}
	return true
}

fn test_status_predicates_preserve_added_after_deleted_exception() {
	assert FileStatus{ kind: .untracked }.is_created()
	assert !FileStatus{ kind: .unmerged }.is_deleted()
	assert FileStatus{ index: .deleted }.is_deleted()
	assert !FileStatus{ index: .deleted, worktree: .added }.is_deleted()
	assert FileStatus{ index: .added, worktree: .deleted }.is_created()
	assert FileStatus{ index: .added, worktree: .deleted }.is_deleted()
}

fn test_stable_path_keys_status_grouping_and_component_order() {
	path := 'src/z/a.rs'.to_owned()
	assert name_sort_path(&path) == 'a.rs/src/z/a.rs'
	assert tree_sort_path(&path) == '\x00src/\x00z/a.rs'
	assert project_diff_sort_path(&path, true, .name) == tree_sort_path(&path)
	settings := Settings{ group_by: .status }
	assert path_key_for(settings, true, &path, FileStatus{ kind: .untracked }).sort_prefix == ?u64(1)
	assert path_key_for(settings, false, &path, FileStatus{ kind: .untracked }).sort_prefix == ?u64(3)
	assert path_key_for(Settings{}, true, &path, FileStatus{}).sort_prefix == ?u64(2)
	a := 'a/b'.to_owned()
	b := 'a!'.to_owned()
	assert compare_path(&a, &b) < 0
	directory := make_path_key('\x00a/z')
	file := make_path_key('a')
	assert directory.cmp(&file) < 0
	assert (PathKey{ path: 'z' }).cmp(&file) < 0
}

fn test_constructor_subscriptions_configuration_and_settings_refresh() {
	identity := entity(1)
	workspace := entity(3)
	mut host := FakeHost{}
	mut view := new_view(entity(6), .read_only, 'Empty', entity(20), entity(2), workspace.clone(), &identity, mut host)
	assert host.events[..5] == ['multibuffer:read_only', 'expand_all', 'create_editor', 'configure',
		'review_button']
	assert host.bindings.len == 4 && host.bindings[3].kind == .settings && host.bindings[3].target.len == 0
	assert host.subscriptions.len == 2 && host.works.len == 1
	view.settings_changed(mut host)
	assert host.works.len == 1
	host.preferences = Settings{ collapse_untracked_diff: true }
	view.settings_changed(mut host)
	assert host.works.len == 2
	view.settings_changed(mut host)
	assert host.works.len == 2
	view.pending_scroll = make_path_key('pending')
	view.branch_changed(.file_list_changed, mut host)
	assert view.pending_scroll != none
	view.branch_changed(.diff_base_changed, mut host)
	assert view.pending_scroll == none
	view.review_comments_changed(&EditorEvent{ kind: .review_comments_changed, total_count: 8 }, mut host)
	assert view.total_review_comment_count() == 8
}

fn test_move_to_path_pending_retention_repo_and_untracked_default() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	mut host := FakeHost{ project_path: 'b.rs', preferences: Settings{ group_by: .status } }
	view.move_to_project_path(&ProjectPath{ path: 'b.rs' }, mut host)
	pending := view.pending_scroll or { panic('pending') }
	assert pending.sort_prefix == ?u64(3) && pending.path == 'b.rs'
	host.locations[pending.identity()] = MultiAnchor{ buffer_id: 1, token: 3 }
	view.move_to_path(pending.clone(), mut host)
	assert host.selected == [range_at(3, 3)] && host.effect == .focused
	assert view.pending_scroll != none
	view.move_to_beginning(mut host)
	assert host.selected[0].start.kind == .minimum && host.effect == .default_effect
	view.set_repo([], mut host)
	view.move_to_entry(StatusEntry{ repo_path: 'never' }, mut host)
	assert view.pending_scroll == ?PathKey(pending)
}

fn test_selection_fallback_and_hunk_toolbar_stays_at_cursor() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	cursor := range_at(4, 4)
	mut host := FakeHost{ primary: SelectionState{ ranges: [cursor], head: cursor.start }, excerpt: TextRange{ start: TextAnchor{ buffer_id: 1, token: 0 }, end: TextAnchor{ buffer_id: 1, token: 10 } } }
	selected := view.selected_ranges(mut host)
	assert !selected.has_selection && selected.ranges == [range_at(0, 10)]
	view.stage_or_unstage_selected_hunks(true, true, mut host)
	assert host.staged == [cursor] && host.stage_value && host.events == ['stage', 'next_hunk']
	view.restore_selected_hunks(true, mut host)
	assert host.restored.len == 0 && host.events.last() == 'next_hunk'
	host.restore_result = [entity(90)]
	view.restore_selected_hunks(false, mut host)
	assert host.restored.len == 1
	host.missing_anchor = true
	assert view.selected_ranges(mut host).ranges.len == 0
	host.primary = SelectionState{ ranges: [range_at(1, 7)] }
	assert view.selected_ranges(mut host).has_selection
}

fn test_register_conflict_precedence_initial_selection_folding_and_focus() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	view.pending_scroll = make_path_key('a')
	conflicts := [PointRange{ start: Point{ row: 2 }, end: Point{ row: 4 } }]
	mut host := FakeHost{
		state:             BufferState{ empty: true }
		focus_state_value: FocusState{ view_focused: true }
		conflict_points:   conflicts.clone()
		diff_points:       [PointRange{}]
		locations:         {
			make_path_key('a').identity(): MultiAnchor{ buffer_id: 1, token: 2 }
		}
	}
	fold := view.register_buffer('a', make_path_key('a'), FileStatus{ index: .deleted }, load_data(1, true), mut host) or { panic('fold') }
	assert fold == 1 && host.added_ranges[0] == conflicts
	assert host.buffer_bindings.len == 2 && view.buffer_subscriptions.len == 1
	assert host.events.contains('select:no_scroll') && host.events.contains('conflict:4001') && host.events.contains('focus:90')
	assert host.effect == .focused && host.selected == [range_at(2, 2)]
	host.conflict_points.clear()
	host.is_new = false
	assert view.register_buffer('b', make_path_key('b'), FileStatus{ index: .deleted }, load_data(2, true), mut host) == none
	assert host.added_ranges.last() == host.diff_points
}

fn test_pending_navigation_survives_unrelated_registration_and_matching_scroll() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	view.pending_scroll = make_path_key('later')
	target := make_path_key('later')
	mut host := FakeHost{
		is_new:    false
		locations: {
			make_path_key('later').identity(): MultiAnchor{ buffer_id: 2, token: 8 }
		}
	}
	assert view.register_buffer('earlier', make_path_key('earlier'), FileStatus{}, load_data(1, false), mut host) == none
	assert view.pending_path_matches(&target)
	assert host.selected.len == 0
	assert view.register_buffer('later', make_path_key('later'), FileStatus{}, load_data(2, false), mut host) == none
	assert host.effect == .focused && host.selected[0].start.buffer_id == 2 && host.selected[0].start.token == 8
	// Rust retains the target after this borrowed comparison. The completed
	// refresh, or a diff-base change, is responsible for clearing it.
	assert view.pending_path_matches(&target)
}

fn test_registered_and_dirty_input_owners_release_after_consumption() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	mut host := FakeHost{}
	loaded := load_data(1, true)
	main := loaded.main_buffer.downgrade()
	_ := view.register_buffer('a', make_path_key('a'), FileStatus{}, loaded, mut host)
	assert !expired(&main)
	assert expired(&host.buffer_snapshot_weaks[0])
	host.buffer_bindings.clear()
	view.buffer_subscriptions.clear()
	assert expired(&main)
	for index in 0 .. host.subscription_weaks.len {
		assert expired(&host.subscription_weaks[index])
	}
	mut dirty_host := FakeHost{ dirty_buffers: [u64(1002)] }
	dirty := load_data(2, true)
	dirty_host.remember_loaded(&dirty)
	view.buffer_ranges_changed('dirty', make_path_key('dirty'), FileStatus{}, dirty, mut dirty_host)
	assert dirty_host.buffer_bindings.len == 0
	for index in 0 .. dirty_host.loaded_weaks.len {
		assert expired(&dirty_host.loaded_weaks[index])
	}
}

fn test_buffer_callback_dirty_guard_base_event_and_weak_expiry() {
	mut identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	mut host := FakeHost{ dirty_buffers: [u64(1001)] }
	_ := view.register_buffer('a', make_path_key('a'), FileStatus{}, load_data(1, false), mut host)
	callback := host.buffer_bindings[0].clone()
	assert !callback.invoke(.base_text_changed, mut view, mut host)
	assert callback.invoke(.diff_changed, mut view, mut host)
	assert host.added_paths.len == 1
	host.dirty_buffers.clear()
	assert callback.invoke(.diff_changed, mut view, mut host)
	assert host.added_paths.len == 2
	identity.release()
	assert !callback.invoke(.diff_changed, mut view, mut host)
}

fn test_refresh_orders_twenty_lazy_loads_bounds_concurrency_and_yields() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	mut host := FakeHost{ blocked: [u64(1)], yield_ready: false, preferences: Settings{ collapse_untracked_diff: true } }
	for id := 20; id > 0; id-- {
		add_load(mut host, u64(id), 'file_${id:02}.rs', FileStatus{ kind: .untracked })
	}
	mut work := refresh(identity.downgrade())
	assert work.poll(mut view, mut host) == .pending
	assert host.started.len == 16 && u64(17) !in host.started && host.added_paths.len == 0
	assert expired(&host.load_weaks[18])
	assert !expired(&host.load_weaks[19])
	host.blocked.clear()
	assert work.poll(mut view, mut host) == .pending && host.yields == 1
	assert work.poll(mut view, mut host) == .pending && host.added_paths.len == 0
	host.yield_ready = true
	assert work.poll(mut view, mut host) == .pending
	assert host.added_paths == ['file_01.rs'] && host.started.len == 17
	for !work.done { _ := work.poll(mut view, mut host) }
	assert host.added_paths.len == 20 && host.added_paths.last() == 'file_20.rs' && host.yields == 20
	assert host.folded.len == 20 && work.error_message == ''
	for weak in host.load_weaks {
		assert expired(&weak)
	}
}

fn test_refresh_removes_old_paths_subscriptions_and_logs_empty_load_errors() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	mut host := FakeHost{ previous: [BufferPath{ path: make_path_key('old'), buffer_id: 7 }], failed: [u64(1)] }
	_ := view.register_buffer('old', make_path_key('old'), FileStatus{}, load_data(7, false), mut host)
	view.pending_scroll = make_path_key('new')
	add_load(mut host, 1, 'a', FileStatus{})
	add_load(mut host, 2, 'b', FileStatus{})
	mut work := refresh(identity.downgrade())
	for !work.done { _ := work.poll(mut view, mut host) }
	assert host.events.contains('remove_conflict:[7]') && host.events.contains('remove:old')
	assert 'old' !in view.buffer_subscriptions && 'b' in view.buffer_subscriptions
	assert host.errors == [''] && host.added_paths == ['old', 'b']
	assert view.pending_scroll == none
}

fn test_refresh_loading_preserves_pending_then_clears_and_weak_cancel() {
	mut identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	view.pending_scroll = make_path_key('later')
	mut host := FakeHost{ awaiting: true }
	mut waiting := refresh(identity.downgrade())
	assert waiting.poll(mut view, mut host) == .ready && view.pending_scroll != none
	host.awaiting = false
	mut complete := refresh(identity.downgrade())
	assert complete.poll(mut view, mut host) == .ready && view.pending_scroll == none
	add_load(mut host, 1, 'a', FileStatus{})
	host.blocked = [u64(1)]
	mut cancelled := refresh(identity.downgrade())
	assert cancelled.poll(mut view, mut host) == .pending
	identity.release()
	host.blocked.clear()
	for !cancelled.done { _ := cancelled.poll(mut view, mut host) }
	assert cancelled.error_message == 'diff multibuffer was released' && host.added_paths.len == 0
	for index in 0 .. host.loaded_weaks.len {
		assert expired(&host.loaded_weaks[index])
	}
	for index in 0 .. host.yield_weaks.len {
		assert expired(&host.yield_weaks[index])
	}
}

fn test_refresh_releases_discarded_loaded_buffers_on_identity_mismatch() {
	mut identity := entity(1)
	other_identity := entity(2)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	mut other_view := make_view(&other_identity, &workspace)
	mut host := FakeHost{ with_conflicts: [u64(1)] }
	add_load(mut host, 1, 'a', FileStatus{})
	mut work := refresh(identity.downgrade())
	assert work.poll(mut view, mut host) == .pending
	assert work.poll(mut other_view, mut host) == .ready
	assert work.error_message == 'diff multibuffer identity mismatch'
	assert host.added_paths.len == 0
	for index in 0 .. host.loaded_weaks.len {
		assert expired(&host.loaded_weaks[index])
	}
	for index in 0 .. host.yield_weaks.len {
		assert expired(&host.yield_weaks[index])
	}
	identity.release()
	assert expired(&work.view)
}

fn test_refresh_removal_drops_subscription_tokens_and_prepare_guards() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	mut host := FakeHost{ previous: [BufferPath{ path: make_path_key('old'), buffer_id: 1 }] }
	_ := view.register_buffer('old', make_path_key('old'), FileStatus{}, load_data(1, true), mut host)
	assert host.subscription_weaks.len == 2
	mut work := refresh(identity.downgrade())
	assert work.poll(mut view, mut host) == .ready
	assert view.buffer_subscriptions.len == 0
	for index in 0 .. host.subscription_weaks.len {
		assert expired(&host.subscription_weaks[index])
	}
	for index in 0 .. host.repo_weaks.len {
		assert expired(&host.repo_weaks[index])
	}
	for index in 0 .. host.snapshot_weaks.len {
		assert expired(&host.snapshot_weaks[index])
	}
	for index in 0 .. host.buffer_snapshot_weaks.len {
		assert expired(&host.buffer_snapshot_weaks[index])
	}
}

fn test_refresh_without_repository_discards_unpolled_native_loads() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	mut host := FakeHost{ repo_available: false }
	add_load(mut host, 1, 'a', FileStatus{})
	add_load(mut host, 2, 'b', FileStatus{})
	mut work := refresh(identity.downgrade())
	assert work.poll(mut view, mut host) == .ready
	assert host.started.len == 0
	for index in 0 .. host.load_weaks.len {
		assert expired(&host.load_weaks[index])
	}
	for index in 0 .. host.snapshot_weaks.len {
		assert expired(&host.snapshot_weaks[index])
	}
}

fn test_refresh_window_failure_and_no_repository_removal() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	mut host := FakeHost{ window_open: false }
	add_load(mut host, 1, 'a', FileStatus{})
	mut work := refresh(identity.downgrade())
	assert work.poll(mut view, mut host) == .pending
	assert work.poll(mut view, mut host) == .ready && work.error_message == 'window was released'
	for index in 0 .. host.loaded_weaks.len {
		assert expired(&host.loaded_weaks[index])
	}
	for index in 0 .. host.yield_weaks.len {
		assert expired(&host.yield_weaks[index])
	}
	host.repo_available = false
	host.previous = [BufferPath{ path: make_path_key('old'), buffer_id: 3 }]
	mut no_repo := refresh(identity.downgrade())
	assert no_repo.poll(mut view, mut host) == .ready
	assert host.events.contains('remove:old')
}

fn test_active_project_path_uses_focused_side_and_actual_file() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	path := make_path_key('\x00dir/file')
	mut host := FakeHost{
		focused:           SelectionState{ head: MultiAnchor{ buffer_id: 8 } }
		path_lookup:       {
			u64(8): path.clone()
		}
		locations:         {
			path.identity(): MultiAnchor{ buffer_id: 2 }
		}
		files:             {
			u64(1002): ProjectPath{ worktree_id: 9, path: 'real/file' }
		}
		focus_state_value: FocusState{ editor_contains_focused: true }
	}
	active := view.active_project_path(mut host) or { panic('active') }
	assert active.path == 'real/file' && active.worktree_id == 9
	view.handle_editor_event(&EditorEvent{ kind: .selections_changed, local: true }, mut host)
	assert host.emitted.len == 1 && host.events.contains('panel:9:real/file')
	host.focus_state_value = FocusState{}
	view.handle_editor_event(&EditorEvent{ kind: .selections_changed, local: true }, mut host)
	assert host.emitted.len == 1
	view.handle_editor_event(&EditorEvent{ kind: .saved }, mut host)
	assert host.works.len == 1
}

fn test_empty_render_loading_remote_fallback_close_and_nonempty_editor() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	mut host := FakeHost{ state: BufferState{ empty: true }, loading: true }
	spinner := view.render(mut host)
	assert spinner.key_context == 'EmptyPane' && spinner.children[0].rotation_seconds == 3
	host.loading = false
	empty := view.render(mut host)
	assert empty.children[0].children[1].children[0].text == 'Remote up to date'
	close := &empty.children[0].children[2].children[0]
	assert close.key_binding == 'ctrl-w'
	close.close_clicked(mut host)
	assert host.events == ['focus:4', 'close']
	host.remote_available = true
	remote := view.render(mut host)
	assert remote.children[0].children[1].children[0].kind == 'remote_button'
	host.state = BufferState{}
	full := view.render(mut host)
	assert full.key_context == 'GitDiff' && full.children[0].owners[0].id() == 7
	assert view.focus_handle(mut host).id() == 90
}

struct Visitor {
mut:
	ids []u64
}

fn (mut visitor Visitor) visit(id u64, item &native.Entity) {
	assert item.id() > 0
	visitor.ids << id
}

fn test_item_proxies_borrowed_accessors_counts_and_test_paths() {
	identity := entity(1)
	workspace := entity(3)
	mut view := make_view(&identity, &workspace)
	mut host := FakeHost{
		state:       BufferState{ dirty: true, has_conflict: true, added_lines: 8, deleted_lines: 3 }
		items:       [ProjectItem{ id: 6, value: entity(60) }]
		excerpts:    [
			TextRange{ start: TextAnchor{ buffer_id: 1 } },
			TextRange{ start: TextAnchor{ buffer_id: 1 } },
			TextRange{ start: TextAnchor{ buffer_id: 2 } },
		]
		path_lookup: {
			u64(1): make_path_key('fake1')
			u64(2): make_path_key('fake2')
		}
		files:       {
			u64(1001): ProjectPath{ path: 'real1' }
			u64(1002): ProjectPath{ path: 'real2' }
		}
	}
	assert view.branch_diff().id() == 6 && view.multibuffer().id() == 5 && view.editor().id() == 7
	base := view.diff_base(mut host)
	assert base.get().name == 'main'
	assert view.is_dirty(mut host) && view.has_conflict(mut host)
	added, deleted := view.calculate_changed_lines(mut host)
	assert added == 8 && deleted == 3
	assert view.excerpt_paths(mut host) == ['fake1', 'fake1', 'fake2']
	assert view.excerpt_file_paths(mut host) == ['real1', 'real2']
	mut visitor := Visitor{}
	view.for_each_project_item(mut visitor, mut host)
	assert visitor.ids == [u64(6)]
	view.added_to_workspace(&workspace, mut host)
	view.deactivated(mut host)
	assert view.navigate(entity(42), mut host)
	view.set_nav_history(entity(43), mut host)
	assert view.save(SaveOptions{}, entity(2), mut host).id() > 0
	assert view.reload(entity(2), mut host).id() > 0
	view.autoscroll(mut host)
	assert host.events.contains('save') && host.events.contains('reload') && host.events.contains('autoscroll')
}
