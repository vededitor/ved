module workspacedock

struct FixturePanel {
mut:
	position       DockPosition
	valid          u8  = 7
	size           f32 = 100
	min            ?f32
	initial        PanelSizeState
	flexible       bool
	supports       bool = true
	zoomed         bool
	active         bool
	starts_open    bool
	enabled        bool = true
	priority       u32
	state_changes  int
	custom_focus   bool = true
	icon           bool = true
	tooltip        bool = true
	hidden_setting bool = true
}

struct Fixture {
mut:
	live           [4096]int
	allocations    int
	releases       int
	next           int = 1000
	panels         [8]FixturePanel
	notifications  int
	focus          u64
	contains_focus bool
	settings       WorkspaceSettings
	modal          bool
	zoom           ?u64
	zoom_position  ?DockPosition
	zoom_events    int
	serializes     int
	followers      int
	dismissals     int
	persists       int
	persisted      [8]PanelSizeState
	tasks          []PersistTask
	listeners      []DockListeners
	detached       []Subscription
	docks          []DockHandle
	actions        int
	last_action    string
	hide_calls     int
	flex_toggles   int
	errors         int
	database       ?i64 = i64(42)
	session        []string
	stored         string = '{"size":124.5,"flex":0.75}'
	no_stored      bool
	read_fails     bool
	expected_key   string = '42:panel-1'
}

__global (
	df_fixture Fixture
)

fn df_release(context voidptr, id u64) {
	assert df_fixture.live[int(id)] == 1
	df_fixture.live[int(id)] = 0
	df_fixture.releases++
	unsafe { free(context) }
}

fn df_resource(id u64) NativeResource {
	assert df_fixture.live[int(id)] == 0
	df_fixture.live[int(id)] = 1
	df_fixture.allocations++
	return NativeResource{ handle: id, context: unsafe { malloc(1) }, release: df_release }
}

fn df_next_resource() NativeResource {
	df_fixture.next++
	return df_resource(u64(df_fixture.next))
}

fn df_begin() {
	assert df_fixture.allocations == df_fixture.releases

	df_fixture.live = [4096]int{}
	df_fixture.allocations = 0
	df_fixture.releases = 0
	df_fixture.next = 1000
	df_fixture.notifications = 0
	df_fixture.focus = 0
	df_fixture.contains_focus = false
	df_fixture.settings = WorkspaceSettings{}
	df_fixture.modal = false
	df_fixture.zoom = none
	df_fixture.zoom_position = none
	df_fixture.zoom_events = 0
	df_fixture.serializes = 0
	df_fixture.followers = 0
	df_fixture.dismissals = 0
	df_fixture.persists = 0
	df_fixture.persisted = [8]PanelSizeState{}
	df_fixture.tasks = []PersistTask{}
	df_fixture.listeners = []DockListeners{}
	df_fixture.detached = []Subscription{}
	df_fixture.docks = []DockHandle{}
	df_fixture.actions = 0
	df_fixture.last_action = ''
	df_fixture.hide_calls = 0
	df_fixture.flex_toggles = 0
	df_fixture.errors = 0
	df_fixture.database = i64(42)
	df_fixture.session = []string{}
	df_fixture.stored = '{"size":124.5,"flex":0.75}'
	df_fixture.no_stored = false
	df_fixture.read_fails = false
	df_fixture.expected_key = '42:panel-1'

	for i in 0 .. 8 { df_fixture.panels[i] = FixturePanel{ priority: u32(i * 10) } }
}

fn df_finish() {
	for df_fixture.tasks.len > 0 {
		mut task := df_fixture.tasks.pop()
		task.drop()
	}
	for df_fixture.listeners.len > 0 {
		mut listeners := df_fixture.listeners.pop()
		listeners.drop()
	}
	for df_fixture.detached.len > 0 {
		mut sub := df_fixture.detached.pop()
		sub.drop()
	}
	for df_fixture.docks.len > 0 {
		mut dock := df_fixture.docks.pop()
		dock.drop()
	}
	unsafe {
		df_fixture.tasks.free()
		df_fixture.listeners.free()
		df_fixture.detached.free()
		df_fixture.docks.free()
	}
	if df_fixture.allocations != df_fixture.releases {
		for id, live in df_fixture.live { if live != 0 { eprintln('unreleased resource ${id}') } }
	}
	assert df_fixture.allocations == df_fixture.releases
	for live in df_fixture.live {
		assert live == 0
	}
}

fn df_run_tasks() {
	for df_fixture.tasks.len > 0 {
		task := df_fixture.tasks.pop()
		task.run()
	}
}

fn df_index(r &NativeResource) int { return int(r.handle) - 100 }

fn df_name(r &NativeResource) string { return 'panel-${df_index(r)}' }

fn df_position(r &NativeResource) DockPosition { return df_fixture.panels[df_index(r)].position }

fn df_valid(r &NativeResource, p DockPosition) bool {
	return (df_fixture.panels[df_index(r)].valid & (u8(1) << int(p))) != 0
}

fn df_set_position(r &NativeResource, p DockPosition) {
	df_fixture.panels[df_index(r)].position = p
}

fn df_size(r &NativeResource) f32 { return df_fixture.panels[df_index(r)].size }

fn df_initial(r &NativeResource) PanelSizeState { return df_fixture.panels[df_index(r)].initial }

fn df_state_changed(r &NativeResource) { df_fixture.panels[df_index(r)].state_changes++ }

fn df_supports(r &NativeResource) bool { return df_fixture.panels[df_index(r)].supports }

fn df_flexible(r &NativeResource) bool { return df_fixture.panels[df_index(r)].flexible }

fn df_set_flexible(r &NativeResource, b bool) { df_fixture.panels[df_index(r)].flexible = b }

fn df_icon(r &NativeResource) ?string {
	if !df_fixture.panels[df_index(r)].icon { return none }
	return 'terminal'
}

fn df_tooltip(r &NativeResource) ?string {
	if !df_fixture.panels[df_index(r)].tooltip { return none }
	return 'Toggle Panel'
}

fn df_action(r &NativeResource) Action { return Action{ name: 'TogglePanel${df_index(r)}' } }

fn df_label(_ &NativeResource) ?string { return '12' }

fn df_zoomed(r &NativeResource) bool { return df_fixture.panels[df_index(r)].zoomed }

fn df_starts_open(r &NativeResource) bool { return df_fixture.panels[df_index(r)].starts_open }

fn df_set_zoomed(r &NativeResource, b bool) { df_fixture.panels[df_index(r)].zoomed = b }

fn df_set_active(r &NativeResource, b bool) { df_fixture.panels[df_index(r)].active = b }

fn df_priority(r &NativeResource) u32 { return df_fixture.panels[df_index(r)].priority }

fn df_enabled(r &NativeResource) bool { return df_fixture.panels[df_index(r)].enabled }

fn df_focus_handle(r &NativeResource) FocusHandle {
	return FocusHandle{ id: u64(100 + df_index(r)) }
}

fn df_activation(r &NativeResource) ?FocusHandle {
	if !df_fixture.panels[df_index(r)].custom_focus { return none }
	return FocusHandle{ id: u64(200 + df_index(r)) }
}

fn df_remote_id(r &NativeResource) ?int { return df_index(r) }

fn df_hide(r &NativeResource) ?HideStatusItem {
	if !df_fixture.panels[df_index(r)].hidden_setting { return none }
	return HideStatusItem{ setting: 'panel.button', value: false }
}

fn df_panel(index int) PanelHandle {
	return new_panel(u64(index), 'type-${index}', PanelApi{
		persistent_name:         df_name
		panel_key:               df_name
		position:                df_position
		position_is_valid:       df_valid
		set_position:            df_set_position
		default_size:            df_size
		initial_size_state:      df_initial
		size_state_changed:      df_state_changed
		supports_flexible_size:  df_supports
		has_flexible_size:       df_flexible
		set_flexible_size:       df_set_flexible
		icon:                    df_icon
		icon_tooltip:            df_tooltip
		toggle_action:           df_action
		icon_label:              df_label
		is_zoomed:               df_zoomed
		starts_open:             df_starts_open
		set_zoomed:              df_set_zoomed
		set_active:              df_set_active
		activation_priority:     df_priority
		enabled:                 df_enabled
		focus_handle:            df_focus_handle
		activation_focus_handle: df_activation
		remote_id:               df_remote_id
		hide_button_setting:     df_hide
	}, df_resource(u64(100 + index)))
}

fn df_entity_id(_ &NativeResource) u64 {
	df_fixture.next++
	return u64(df_fixture.next)
}

fn df_root_focus(_ &NativeResource) FocusHandle { return FocusHandle{ id: 50 } }

fn df_notify(_ &NativeResource) { df_fixture.notifications++ }

fn df_focus(_ &NativeResource, h FocusHandle) { df_fixture.focus = h.id }

fn df_contains(_ &NativeResource, _ FocusHandle) bool { return df_fixture.contains_focus }

fn df_settings(_ &NativeResource) WorkspaceSettings { return df_fixture.settings }

fn df_modal(_ &NativeResource, _ u64) bool { return df_fixture.modal }

fn df_subscribe(_ &NativeResource, _ SubscriptionKind, _ u64) NativeResource {
	return df_next_resource()
}

fn df_bind(_ &NativeResource, listeners DockListeners) { df_fixture.listeners << listeners }

fn df_detach(_ &NativeResource, sub Subscription) { df_fixture.detached << sub }

fn df_defer(_ &NativeResource, task PersistTask) { df_fixture.tasks << task }

fn df_dispatch_action(_ &NativeResource, action &Action) {
	df_fixture.actions++
	df_fixture.last_action = action.name.clone()
}

fn df_log(_ &NativeResource, _ &string) { df_fixture.errors++ }

fn df_platform(_ &NativeResource) string { return 'linux' }

fn df_hide_button(_ &NativeResource, hide &HideStatusItem) {
	assert hide.setting == 'panel.button'
	df_fixture.hide_calls++
}

fn df_environment() Environment {
	return new_environment(df_resource(1), HostApi{
		entity_id:        df_entity_id
		focus_handle:     df_root_focus
		notify:           df_notify
		focus:            df_focus
		contains_focused: df_contains
		settings:         df_settings
		modal_active:     df_modal
		subscribe:        df_subscribe
		bind_dock:        df_bind
		detach:           df_detach
		defer_persist:    df_defer
		dispatch_action:  df_dispatch_action
		log_error:        df_log
		platform_os:      df_platform
		hide_button:      df_hide_button
	})
}

fn df_serialize(_ &NativeResource) { df_fixture.serializes++ }

fn df_set_zoom(_ &NativeResource, id ?u64, position ?DockPosition) {
	df_fixture.zoom = id
	df_fixture.zoom_position = position
}

fn df_set_zoom_position(_ &NativeResource, p DockPosition) { df_fixture.zoom_position = p }

fn df_zoom_position(_ &NativeResource) ?DockPosition { return df_fixture.zoom_position }

fn df_emit_zoom(_ &NativeResource) { df_fixture.zoom_events++ }

fn df_dismiss(_ &NativeResource, _ DockPosition) { df_fixture.dismissals++ }

fn df_followers(_ &NativeResource) { df_fixture.followers++ }

fn df_persist(r &NativeResource, key &string, state PanelSizeState) {
	assert df_fixture.live[int(r.handle)] == 1
	df_fixture.persists++
	index := key.all_after('panel-').int()
	df_fixture.persisted[index] = state
}

fn df_database(_ &NativeResource) ?i64 { return df_fixture.database }

fn df_session(_ &NativeResource) ?string {
	if df_fixture.session.len == 0 { return none }
	return df_fixture.session[0].clone()
}

fn df_read(_ &NativeResource, scope &string, key &string) !PersistedValue {
	assert *scope == panel_size_state_key
	assert *key == df_fixture.expected_key
	if df_fixture.read_fails { return error('database unavailable') }
	if df_fixture.no_stored { return PersistedValue{} }
	return PersistedValue{ values: [df_fixture.stored.clone()] }
}

fn df_get_dock(_ &NativeResource, position DockPosition) ?DockHandle {
	for i in 0 .. df_fixture.docks.len {
		if df_fixture.docks[i].owner.get().dock.position() == position {
			return df_fixture.docks[i].clone()
		}
	}
	return none
}

fn df_toggle_flex(_ &NativeResource, _ &DockHandle, _ &PanelHandle) { df_fixture.flex_toggles++ }

fn df_workspace() WorkspaceHandle {
	return new_workspace(df_resource(2), WorkspaceApi{
		serialize:                        df_serialize
		set_zoom:                         df_set_zoom
		set_zoom_position:                df_set_zoom_position
		zoomed_position:                  df_zoom_position
		emit_zoom_changed:                df_emit_zoom
		dismiss_zoomed_items_to_reveal:   df_dismiss
		update_active_view_for_followers: df_followers
		persist_panel_size_state:         df_persist
		database_id:                      df_database
		session_id:                       df_session
		read_persisted:                   df_read
		dock:                             df_get_dock
		toggle_panel_flexible:            df_toggle_flex
		hide_button:                      df_hide_button
	})
}

fn df_dock(p DockPosition, w &WorkspaceHandle, e &Environment) Dock {
	return new_dock_state(p, df_next_resource(), w, e.clone())
}

fn scenario_panel_defaults() {
	p := df_panel(1)
	assert p.panel_id() == 1 && p.persistent_name() == 'panel-1' && p.panel_key() == 'panel-1'
	assert p.min_size() == none && p.pane() == none && p.remote_id() == ?int(1)
	assert p.activation_focus_handle().id == 201
	df_fixture.panels[1].custom_focus = false
	assert p.activation_focus_handle().id == 101
	p.move_to_next_position()
	assert p.position() == .bottom
	p.move_to_next_position()
	assert p.position() == .right
	p.move_to_next_position()
	assert p.position() == .left
	df_fixture.panels[1].valid = 4
	p.move_to_next_position()
	assert p.position() == .left
	api := PanelApi{}
	empty := NativeResource{}
	assert api.min_size(&empty) == none && !api.supports_flexible_size(&empty) && !api.has_flexible_size(&empty)
	assert !api.is_zoomed(&empty) && !api.starts_open(&empty) && api.enabled(&empty)
	assert api.icon_label(&empty) == none && api.pane(&empty) == none && api.remote_id(&empty) == none && api.hide_button_setting(&empty) == none
	api.set_active(&empty, true)
	api.set_zoomed(&empty, true)
	api.set_flexible_size(&empty, true)
	api.size_state_changed(&empty)
	assert dock_position_from_settings(.left) == .left && dock_position_from_terminal(.right) == .right
	assert DockPosition.bottom.into_settings() == .bottom && DockPosition.right.axis() == .horizontal
	assert DockPosition.bottom.axis() == .vertical && DockPosition.right.label() == 'Right'
	view := p.view()
	assert view.handle().panel_id() == 1
	any := any_view_from_panel(&p)
	assert any.panel.panel_id() == 1
}

fn test_panel_defaults_position_cycle_and_borrows() {
	df_begin()
	scenario_panel_defaults()
	df_finish()
}

fn scenario_ordering() {
	type1 := 'type-1'
	type2 := 'type-2'
	name3 := 'panel-3'
	e := df_environment()
	w := df_workspace()
	mut d := df_dock(.left, &w, &e)
	p3 := df_panel(3)
	p1 := df_panel(1)
	p2 := df_panel(2)
	assert d.add_panel(p3.clone()) == 0
	d.activate_panel(0)
	d.set_open(true)
	assert d.add_panel(p1.clone()) == 0 && d.active_panel_index() == ?int(1)
	assert d.add_panel(p2.clone()) == 1 && d.active_panel_index() == ?int(2)
	assert d.panels_len() == 3 && (d.visible_panel() or { panic('missing value') }).panel_id() == 3
	assert d.panel_index_for_type(&type2) == ?int(1)
	assert d.panel_index_for_persistent_name(&name3) == ?int(2)
	assert d.panel_index_for_proto_id(1) == ?int(0)
	assert d.panel_for_id(9) == none
	selected := d.panel(&type1) or { panic('missing value') }
	assert selected.panel_id() == 1
	df_fixture.panels[1].enabled = false
	assert d.first_enabled_panel_idx() or { panic(err) } == 1
	assert d.remove_panel(1) && d.active_panel_index() == ?int(1)
	assert !d.remove_panel(7)
	assert d.remove_panel(3) && !d.is_open() && d.active_panel_index() == none
	d.activate_panel(99)
	assert d.active_panel() == none
}

fn test_ordering_selection_lookup_and_removal() {
	df_begin()
	scenario_ordering()
	df_finish()
}

fn scenario_restoration() {
	e := df_environment()
	w := df_workspace()
	mut d := df_dock(.left, &w, &e)
	d.restore_serialized_state(DockData{ visible: true, active_panel: ['panel-2'], zoom: true })
	assert d.is_open() && d.active_panel() == none && d.restoration.pending() != none
	d.add_panel(df_panel(1))
	assert d.active_panel() == none
	d.add_panel(df_panel(2))
	assert (d.active_panel() or { panic('missing value') }).panel_id() == 2 && df_fixture.panels[2].zoomed
	assert d.restoration.pending() == none
	d.restore_serialized_state(DockData{ visible: true, active_panel: ['panel-3'] })
	d.set_open(false)
	assert d.restoration.pending() == none
	df_fixture.panels[3].starts_open = true
	d.add_panel(df_panel(3))
	assert d.is_open() && (d.active_panel() or { panic('missing value') }).panel_id() == 3
	d.finish_restoration()
	d.restore_serialized_state(DockData{ visible: true, active_panel: ['missing'] })
	assert (d.active_panel() or { panic('missing value') }).panel_id() == 3
	d.restore_serialized_state(DockData{ visible: false, active_panel: ['missing'] })
	assert !d.is_open()
}

fn test_pending_restoration_late_panels_and_user_cancellation() {
	df_begin()
	scenario_restoration()
	df_finish()
}

fn scenario_events() {
	e := df_environment()
	w := df_workspace()
	mut d := df_dock(.left, &w, &e)
	d.add_panel(df_panel(1))
	d.add_panel(df_panel(2))
	d.on_panel_event(1, .activate)
	assert d.is_open() && df_fixture.focus == 201
	d.on_focus()
	assert df_fixture.focus == 201
	d.on_panel_event(1, .zoom_in)
	assert df_fixture.panels[1].zoomed && df_fixture.zoom == ?u64(1)
	d.on_panel_event(2, .zoom_in)
	assert !df_fixture.panels[1].zoomed && df_fixture.panels[2].zoomed
	d.on_panel_event(2, .activate)
	d.on_focus_in()
	assert df_fixture.zoom == ?u64(2) && df_fixture.followers == 1 && df_fixture.dismissals == 1
	assert d.panel_button_focus_handle().id == 102
	d.on_observed()
	assert df_fixture.zoom_position == ?DockPosition(.left)
	d.on_panel_event(2, .zoom_out)
	assert df_fixture.zoom == none
	assert d.panel_button_focus_handle().id == 50
	d.on_panel_event(1, .close)
	assert d.is_open()
	d.on_panel_event(2, .close)
	assert !d.is_open()
	df_fixture.zoom_position = DockPosition.left
	d.on_observed()
	assert df_fixture.zoom_position == none
	d.on_panel_event(7, .activate)
	d.zoom_out()
	assert !df_fixture.panels[1].zoomed && !df_fixture.panels[2].zoomed
}

fn test_focus_zoom_activation_close_and_workspace_observers() {
	df_begin()
	scenario_events()
	df_finish()
}

fn scenario_sizes() {
	e := df_environment()
	w := df_workspace()
	mut d := df_dock(.left, &w, &e)
	p1 := df_panel(1)
	p2 := df_panel(2)
	d.add_panel(p1.clone())
	d.add_panel(p2.clone())
	d.activate_panel(0)
	d.set_open(true)
	assert d.stored_active_panel_size() == ?f32(100)
	d.resize_panel_sizes(f32(2.4), f32(0.5))
	assert (d.active_panel_size() or { panic('missing value') }).size == ?f32(6)
	d.resize_panel_sizes(f32(83.8), none)
	assert d.stored_panel_size(&p1) == ?f32(84)
	d.clamp_panel_size(70)
	assert d.stored_panel_size(&p1) == ?f32(64) && d.stored_panel_size(&p2) == ?f32(64)
	d.clamp_panel_size(3)
	assert d.stored_panel_size(&p1) == ?f32(6)
	d.reset_panel_sizes()
	assert (d.stored_panel_size_state(&p1) or { panic('missing value') }).size == none
	d.toggle_panel_flexible_size(&p1, f32(90), f32(0.4))
	assert df_fixture.panels[1].flexible && (d.stored_panel_size_state(&p1) or { panic('missing value') }).flex == ?f32(0.4)
	d.resize_panel_sizes(f32(5), f32(0.7))
	assert (d.stored_panel_size_state(&p1) or { panic('missing value') }).flex == ?f32(0.7)
	d.clamp_panel_size(10)
	assert (d.stored_panel_size_state(&p1) or { panic('missing value') }).size == none
	d.toggle_panel_flexible_size(&p1, f32(123), f32(0.8))
	assert !df_fixture.panels[1].flexible && d.stored_panel_size(&p1) == ?f32(123)
	df_run_tasks()
	assert df_fixture.persists == 6
	d.set_open(false)
	assert d.active_panel_size() == none && d.stored_active_panel_size() == none
}

fn test_resize_round_clamp_reset_toggle_and_deferred_persistence() {
	df_begin()
	scenario_sizes()
	df_finish()
}

fn scenario_resize_all() {
	df_fixture.settings = WorkspaceSettings{ resize_all_panels_in_dock: [true, true, true]! }
	e := df_environment()
	w := df_workspace()
	mut d := df_dock(.left, &w, &e)
	df_fixture.panels[3].flexible = true
	p1 := df_panel(1)
	p2 := df_panel(2)
	p3 := df_panel(3)
	d.add_panel(p1.clone())
	d.add_panel(p2.clone())
	d.add_panel(p3.clone())
	d.activate_panel(0)
	d.resize_panel_sizes(f32(77.6), f32(0.4))
	assert (d.stored_panel_size_state(&p1) or { panic('missing value') }).size == ?f32(78) && (d.stored_panel_size_state(&p2) or { panic('missing value') }).size == ?f32(78)
	assert (d.stored_panel_size_state(&p3) or { panic('missing value') }).flex == none
	d.activate_panel(2)
	d.resize_panel_sizes(f32(2), f32(0.8))
	assert (d.stored_panel_size_state(&p3) or { panic('missing value') }).flex == ?f32(0.8)
	d.reset_panel_sizes()
	assert (d.stored_panel_size_state(&p3) or { panic('missing value') }).flex == none
	d.activate_panel(0)
	d.reset_panel_sizes()
	assert (d.stored_panel_size_state(&p2) or { panic('missing value') }).size == ?f32(100)
	d.dock_position = .bottom
	d.activate_panel(2)
	d.resize_panel_sizes(f32(33.6), f32(0.1))
	assert (d.stored_panel_size_state(&p1) or { panic('missing value') }).size == ?f32(34) && (d.stored_panel_size_state(&p3) or { panic('missing value') }).size == ?f32(34)
	df_run_tasks()
	assert df_fixture.persists == 9
}

fn test_resize_all_respects_mode_and_axis() {
	df_begin()
	scenario_resize_all()
	df_finish()
}

fn scenario_move_panels() {
	e := df_environment()
	w := df_workspace()
	mut left := df_dock(.left, &w, &e)
	mut right := df_dock(.right, &w, &e)
	mut bottom := df_dock(.bottom, &w, &e)
	panel := df_panel(1)
	left.add_panel(panel.clone())
	left.activate_panel(0)
	left.set_open(true)
	left.set_panel_size_state(&panel, PanelSizeState{ size: f32(88), flex: f32(0.4) })
	panel.set_position(.right)
	assert left.move_panel_to(1, mut right) && !left.is_open() && right.is_open()
	assert (right.stored_panel_size_state(&panel) or { panic('missing state') }).size == ?f32(88)
	panel.set_position(.bottom)
	assert right.move_panel_to(1, mut bottom) && !right.is_open() && bottom.is_open()
	assert (bottom.stored_panel_size_state(&panel) or { panic('missing state') }).size == none
	assert (bottom.stored_panel_size_state(&panel) or { panic('missing state') }).flex == none
	assert !right.move_panel_to(1, mut left)
	bottom.set_panel_size_state(&panel, PanelSizeState{ size: f32(70), flex: f32(0.2) })
	before := df_fixture.notifications
	bottom.on_panel_default_size_changed(1)
	assert df_fixture.notifications == before
	df_fixture.panels[1].size = 120
	bottom.on_panel_default_size_changed(1)
	assert (bottom.stored_panel_size_state(&panel) or { panic('missing state') }).size == none
	assert (bottom.stored_panel_size_state(&panel) or { panic('missing state') }).flex == ?f32(0.2)
	assert df_fixture.serializes == 2
}

fn test_panel_migration_preserves_same_axis_and_resets_cross_axis() {
	df_begin()
	scenario_move_panels()
	df_finish()
}

fn scenario_position_subscription() {
	e := df_environment()
	w := df_workspace()
	mut left := df_dock(.left, &w, &e)
	target := dock_handle(df_dock(.right, &w, &e))
	df_fixture.docks << target.clone()
	panel := df_panel(1)
	left.add_panel(panel.clone())
	left.activate_panel(0)
	left.set_open(true)
	df_fixture.panels[1].zoomed = true
	panel.set_position(.right)
	left.dispatch(DockSignal{ kind: .panel_position, panel_id: 1 })
	assert left.panels_len() == 0 && df_fixture.zoom_position == ?DockPosition(.right)
	view := target.view()
	assert view.dock().panels_len() == 1 && view.dock().is_open()
}

fn test_settings_subscription_resolves_target_dock() {
	df_begin()
	scenario_position_subscription()
	df_finish()
}

fn scenario_persisted_loading() {
	e := df_environment()
	w := df_workspace()
	key := 'panel-1'
	initial := load_persisted_size_state(&w, &key, &e) or { panic('missing stored state') }
	assert initial.size == ?f32(124.5) && initial.flex == ?f32(0.75)
	df_fixture.stored = '{"size":42}'
	legacy := load_persisted_size_state(&w, &key, &e) or { panic('missing legacy state') }
	assert legacy.size == ?f32(42) && legacy.flex == none
	df_fixture.database = none
	df_fixture.session = ['session']
	df_fixture.expected_key = 'session:panel-1'
	session_state := load_persisted_size_state(&w, &key, &e)
	assert session_state != none
	df_fixture.stored = 'invalid json'
	load_result1 := load_persisted_size_state(&w, &key, &e)
	assert load_result1 == none
	assert df_fixture.errors == 1
	df_fixture.read_fails = true
	load_result2 := load_persisted_size_state(&w, &key, &e)
	assert load_result2 == none && df_fixture.errors == 2
	df_fixture.read_fails = false
	df_fixture.no_stored = true
	load_result3 := load_persisted_size_state(&w, &key, &e)
	assert load_result3 == none && df_fixture.errors == 2
	df_fixture.session = []string{}
	load_result4 := load_persisted_size_state(&w, &key, &e)
	assert load_result4 == none
}

fn test_persisted_json_legacy_flex_missing_and_failure_paths() {
	df_begin()
	scenario_persisted_loading()
	df_finish()
}

fn scenario_render() {
	e := df_environment()
	w := df_workspace()
	mut d := df_dock(.left, &w, &e)
	empty := d.render()
	assert !empty.visible && empty.panels.len == 0 && empty.context.identifiers == ['Dock']
	d.add_panel(df_panel(1))
	d.activate_panel(0)
	d.set_open(true)
	df_fixture.settings = WorkspaceSettings{ focus_follows_mouse: true }
	for position in [DockPosition.left, .bottom, .right] {
		d.dock_position = position
		plan := d.render()
		assert plan.visible && plan.fill_width && plan.fill_height && plan.child_cached && plan.child_vertical_flex
		assert plan.focus_follows_mouse && plan.background_role == 'panel_background' && plan.border_width == 1
		assert plan.panels.len == 1 && plan.resize_handles.len == 1
		assert plan.resize_handles[0].offset == -3 && plan.resize_handles[0].thickness == 6 && plan.resize_handles[0].stop_drag_propagation
		assert plan.border_side == if position == .left {
			'right'
		} else if position == .bottom {
			'top'
		} else {
			'left'
		}
		assert plan.resize_handles[0].cursor == if position == .bottom {
			'row-resize'
		} else {
			'col-resize'
		}
	}
	d.dispatch(DockSignal{ kind: .workspace_zoom, zoom_layer_open: true })
	assert df_render_handle_count(&d) == 0
	d.dispatch(DockSignal{ kind: .workspace_zoom, zoom_layer_open: false })
	df_fixture.modal = true
	assert df_render_handle_count(&d) == 0
	df_fixture.modal = false
	assert !d.dispatch(DockSignal{ kind: .resize_mouse_up, click_count: 1 })
	assert d.dispatch(DockSignal{ kind: .resize_mouse_up, click_count: 2 }) && df_fixture.serializes == 1
	df_run_tasks()
}

fn test_dock_render_geometry_focus_context_and_resize_events() {
	df_begin()
	scenario_render()
	df_finish()
}

fn scenario_buttons() {
	e := df_environment()
	w := df_workspace()
	mut d := df_dock(.right, &w, &e)
	p1 := df_panel(1)
	p2 := df_panel(2)
	p3 := df_panel(3)
	df_fixture.panels[1].position = .right
	df_fixture.panels[2].position = .right
	df_fixture.panels[3].tooltip = false
	d.add_panel(p1.clone())
	d.add_panel(p2.clone())
	d.add_panel(p3.clone())
	d.activate_panel(0)
	d.set_open(true)
	df_fixture.panels[1].zoomed = true
	handle := dock_handle(d)
	mut buttons := new_panel_buttons(handle.clone())
	buttons.set_active_pane_item(none)
	assert buttons.hide_setting() == none
	rendered := buttons.render()
	assert rendered.buttons.len == 2 && rendered.leading_divider && !rendered.trailing_divider && df_fixture.errors == 1
	assert rendered.buttons[0].name == 'panel-2' && rendered.buttons[1].name == 'panel-1'
	first := &rendered.buttons[0]
	active := &rendered.buttons[1]
	assert first.menu_anchor == .bottom_right && first.menu_attach == .top_right && !first.active
	assert active.active && active.tooltip == 'Close Right Dock' && active.focus.id == 101
	assert first.trigger(false).badge == ?u64(12) && !first.trigger(true).tooltip_enabled
	assert active.trigger(false).badge == none && active.trigger(false).id_active == 1
	first.click()
	assert df_fixture.focus == 101 && df_fixture.last_action == 'TogglePanel2'
	active.click()
	assert df_fixture.last_action == 'workspace::ToggleRightDock'
	menu := first.open_menu()
	assert menu.items.len == 8 && menu.items[0].label == 'Dock Left' && menu.items[1].checked && menu.items[3].kind == .separator
	menu.select(1)
	assert p2.position() == .right
	menu.select(0)
	assert p2.position() == .left
	menu.select(4)
	assert df_fixture.flex_toggles == 1
	menu.select(5)
	assert df_fixture.flex_toggles == 1
	menu.select(7)
	assert df_fixture.hide_calls == 1
	menu.select(3)
	menu.select(99)
}

fn test_button_order_cached_tooltips_badges_actions_and_menus() {
	df_begin()
	scenario_buttons()
	df_finish()
}

fn scenario_badges_and_empty_buttons() {
	assert df_badge('0') == ?u64(0) && df_badge('123') == ?u64(123)
	assert df_badge('') == none && df_badge('-1') == none && df_badge('12x') == none
	assert df_badge('18446744073709551616') == none
	e := df_environment()
	w := df_workspace()
	mut d := df_dock(.left, &w, &e)
	df_fixture.panels[1].icon = false
	d.add_panel(df_panel(1))
	buttons := new_panel_buttons(dock_handle(d))
	rendered := buttons.render()
	assert rendered.buttons.len == 0 && !rendered.leading_divider && !rendered.trailing_divider
}

fn test_badge_parse_and_empty_status_bar() {
	df_begin()
	scenario_badges_and_empty_buttons()
	df_finish()
}

fn scenario_weak_callbacks() {
	e := df_environment()
	mut w := df_workspace()
	mut handle := new_dock(.left, df_next_resource(), &w, e.clone())
	weak := handle.downgrade()
	assert df_fixture.listeners.len == 1
	{
		view := handle.view()
		assert view.dock().position() == .left && !view.dock().is_open()
	}
	handle.dispatch(DockSignal{ kind: .panel_observed })
	assert df_fixture.notifications == 1
	assert !df_fixture.listeners[0].dispatch(DockSignal{ kind: .panel_observed })
	assert df_fixture.notifications == 2 && handle.owner.strong_count() == 1
	handle.drop()
	assert weak.upgrade() == none
	assert !df_fixture.listeners[0].dispatch(DockSignal{ kind: .focus })
	task := PersistTask{ workspace: w.downgrade(), entries: [PersistEntry{ key: 'panel-1', state: PanelSizeState{ size: f32(20) } }] }
	df_fixture.tasks << task
	w.drop()
	df_run_tasks()
	assert df_fixture.persists == 0
}

fn test_detached_weak_callbacks_and_deferred_jobs_after_owner_drop() {
	df_begin()
	scenario_weak_callbacks()
	df_finish()
}

fn df_badge(value string) ?u64 { return parse_badge(&value) }

fn df_render_handle_count(d &Dock) int {
	plan := d.render()
	return plan.resize_handles.len
}
