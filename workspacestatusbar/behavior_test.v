module workspacestatusbar

import sync.arc

struct TestFs {}

fn (_ &TestFs) native_name() string { return 'test' }

struct TestSettings {
mut:
	hidden bool
}

fn (_ &TestSettings) kind() string { return 'test' }

struct TestHide {
	count arc.Atomic[int]
}

fn (hide &TestHide) apply(mut settings SettingsContent) ! {
	if mut settings is TestSettings {
		settings.hidden = true
		hide.count.add(1)
		return
	}
	return error('wrong settings type')
}

struct NativeItem implements Owned {
	id u64
}

fn (item &NativeItem) native_id() u64 { return item.id }

struct ItemState {
	type_id u64
	hide    bool
	counter arc.Atomic[int]
mut:
	seen []u64
}

struct TestItem implements Drop {
	state arc.Arc[ItemState]
}

fn (mut item TestItem) drop() { item.state.drop() }

fn (item &TestItem) type_id() u64 { return item.state.get().type_id }

fn (_ &TestItem) render() !Node { return Node{ kind: 'native_item' } }

fn (item &TestItem) hide_setting() !HideSetting {
	if !item.state.get().hide { return HideSetting{} }
	return HideSetting{ values: [new_hide_status_item(TestHide{ count: item.state.get().counter.clone() })] }
}

fn (mut item TestItem) set_active_pane_item(active &[]arc.Arc[ItemHandle]) ! {
	mut state := unsafe { item.state.get() }
	state.seen << if (*active).len > 0 { (*active)[0].get().native_id() } else { u64(0) }
}

struct Cancellation {
	count arc.Atomic[int]
}

fn (mut lease Cancellation) cancel() { lease.count.add(1) }

struct SettingsUpdate implements Drop {
	fs   arc.Arc[Fs]
	hide HideStatusItem
}

fn (mut update SettingsUpdate) drop() {
	update.fs.drop()
	update.hide.drop()
}

struct TestState implements Drop {
	cancelled arc.Atomic[int]
	root      arc.Arc[MultiWorkspace]
mut:
	observers     []PaneObserver
	updates       []SettingsUpdate
	notified      int
	stopped       int
	focused_index int
	controls      []arc.Arc[FocusHandle]
}

fn (mut state TestState) drop() {
	state.cancelled.drop()
	state.root.drop()
	for state.observers.len > 0 { drop_owned(state.observers.pop()) }
	for state.updates.len > 0 { drop_owned(state.updates.pop()) }
	for state.controls.len > 0 {
		mut owner := state.controls.pop()
		owner.drop()
	}
	unsafe {
		state.observers.free()
		state.updates.free()
		state.controls.free()
	}
}

struct TestHost {
	state arc.Arc[TestState]
}

fn new_host() TestHost {
	return TestHost{
		state: arc.new(TestState{
			cancelled: arc.new_atomic(0)
			root:      arc.new(MultiWorkspace{ enabled: true, side: .right })
			controls:  [
				arc.new(FocusHandle{ id: 10 }),
				arc.new(FocusHandle{ id: 11 }),
				arc.new(FocusHandle{ id: 99 }),
			]
		})
	}
}

fn (_ &TestHost) new_focus_handle() !arc.Arc[FocusHandle] { return arc.new(FocusHandle{ id: 9 }) }

fn (host &TestHost) observe_pane(_ &arc.Arc[Pane], listener PaneObserver) !Subscription {
	mut state := unsafe { host.state.get() }
	state.observers << listener
	return subscription(Cancellation{ count: state.cancelled.clone() })
}

fn (host &TestHost) notify(_ &arc.Arc[StatusBarState]) ! {
	mut state := unsafe { host.state.get() }
	state.notified++
}

fn (_ &TestHost) global_fs() !arc.Arc[Fs] { return arc.new(Fs(TestFs{})) }

fn (host &TestHost) update_settings_file(fs arc.Arc[Fs], hide HideStatusItem) ! {
	mut state := unsafe { host.state.get() }
	state.updates << SettingsUpdate{ fs: fs, hide: hide }
}

fn (host &TestHost) focused() !FocusSnapshot {
	state := host.state.get()
	if state.focused_index < 0 || state.focused_index >= state.controls.len {
		return FocusSnapshot{}
	}
	return FocusSnapshot{ values: [state.controls[state.focused_index].clone()] }
}

fn (host &TestHost) focus_next() ! {
	mut state := unsafe { host.state.get() }
	state.focused_index++
}

fn (host &TestHost) focus_previous() ! {
	mut state := unsafe { host.state.get() }
	state.focused_index--
}

fn (_ &TestHost) focus_contains(parent &arc.Arc[FocusHandle], child &arc.Arc[FocusHandle]) !bool {
	return parent.get().id == 9 && child.get().id >= 10 && child.get().id < 20
}

fn (host &TestHost) focus(handle &arc.Arc[FocusHandle]) ! {
	mut state := unsafe { host.state.get() }
	for i in 0 .. state.controls.len {
		if state.controls[i].get().id == handle.get().id {
			state.focused_index = i
			return
		}
	}
}

fn (host &TestHost) stop_propagation() ! {
	mut state := unsafe { host.state.get() }
	state.stopped++
}

fn (host &TestHost) root_multi_workspace() !MultiWorkspaceOption {
	return MultiWorkspaceOption{ values: [host.state.get().root.clone()] }
}

fn (_ &TestHost) toggle_sidebar(workspace &arc.Arc[MultiWorkspace]) ! {
	mut state := unsafe { workspace.get() }
	state.sidebar_open = !state.sidebar_open
}

fn (_ &TestHost) render(_ RenderTree) ! {}

fn item_state(id u64, hide bool) arc.Arc[ItemState] {
	return arc.new(ItemState{ type_id: id, hide: hide, counter: arc.new_atomic(0) })
}

fn new_bar(host &TestHost) StatusBar {
	pane := arc.new(Pane{})
	return new_status_bar(&pane, []arc.Weak[MultiWorkspace]{}, host) or { panic(err) }
}

fn test_items_receive_initial_and_changed_pane_items_and_type_search() {
	host := new_host()
	native := arc.new(ItemHandle(NativeItem{ id: 42 }))
	pane := arc.new(Pane{ active_items: [native] })
	items_bar := new_status_bar(&pane, []arc.Weak[MultiWorkspace]{}, &host) or { panic(err) }
	left := item_state(1, true)
	right := item_state(2, false)
	items_bar.add_left_item(status_item(TestItem{ state: left.clone() }), &host) or { panic(err) }
	items_bar.add_right_item(status_item(TestItem{ state: right.clone() }), &host) or { panic(err) }
	assert left.get().seen == [u64(42)] && right.get().seen == [u64(42)]
	found := items_bar.item_of_type(2) or { panic('missing type') }
	assert found.read().type_id() == 2
	assert items_bar.item_of_type(3) == none
	empty_pane := arc.new(Pane{})
	items_bar.set_active_pane(&empty_pane, &host) or { panic(err) }
	assert left.get().seen == [u64(42), 0] && right.get().seen == [u64(42), 0]
	assert host.state.get().cancelled.load() == 1
	assert host.state.get().observers[1].invoke() or { panic(err) }
	assert left.get().seen.len == 3
	drop_owned(items_bar)
	assert host.state.get().cancelled.load() == 2
	assert !(host.state.get().observers[1].invoke() or { panic(err) })
}

fn test_hideable_menus_reverse_right_order_and_settings_action() {
	host := new_host()
	menus_bar := new_bar(&host)
	left := item_state(1, true)
	right1 := item_state(2, false)
	right2 := item_state(3, true)
	menus_bar.add_left_item(status_item(TestItem{ state: left.clone() }), &host) or { panic(err) }
	menus_bar.add_right_item(status_item(TestItem{ state: right1.clone() }), &host) or { panic(err) }
	menus_bar.add_right_item(status_item(TestItem{ state: right2.clone() }), &host) or { panic(err) }
	tree := menus_bar.render(&Window{}, &Theme{}) or { panic(err) }
	assert tree.left.children[0].hide_menus[0].id == 'status-bar-left-item-menu-0'
	assert tree.right.children[0].hide_menus[0].id == 'status-bar-right-item-menu-1'
	assert tree.right.children[1].views[0].read().type_id() == 2
	menu := tree.left.children[0].hide_menus[0].build()
	assert menu.entries.len == 1 && menu.entries[0].label == 'Hide Button' && !menu.entries[0].checked && menu.entries[0].icon_position == 'start'
	menu.entries[0].invoke(&host) or { panic(err) }
	assert host.state.get().updates.len == 1 && left.get().counter.load() == 0
	mut settings := TestSettings{}
	host.state.get().updates[0].hide.update(mut settings) or { panic(err) }
	assert settings.hidden && left.get().counter.load() == 1
}

fn test_sidebar_weak_status_toggle_order_and_native_root_target() {
	host := new_host()
	sidebar_bar := new_bar(&host)
	workspace := arc.new(MultiWorkspace{ enabled: true, side: .left, has_notifications: true })
	sidebar_bar.set_multi_workspace(workspace.downgrade(), &host) or { panic(err) }
	tree := sidebar_bar.render(&Window{}, &Theme{ background: 44 }) or { panic(err) }
	toggle := &tree.left.children[0].toggles[0]
	assert toggle.icon == 'threads_sidebar_left_closed' && toggle.anchor == 'bottom_left' && toggle.attach == 'top_left'
	assert toggle.divider_after && !toggle.divider_before && toggle.indicator && toggle.indicator_border == 44
	toggle.click(&host) or { panic(err) }
	assert host.state.get().root.get().sidebar_open && !workspace.get().sidebar_open
	mut state := unsafe { workspace.get() }
	state.sidebar_open = true
	assert (sidebar_bar.render(&Window{}, &Theme{}) or { panic(err) }).left.children.len == 0
	drop_owned(workspace)
	assert (sidebar_bar.render(&Window{}, &Theme{}) or { panic(err) }).left.children.len == 0
}

fn test_client_decorations_rounding_wayland_gap_and_accessibility() {
	host := new_host()
	decorations_bar := new_bar(&host)
	workspace := arc.new(MultiWorkspace{ enabled: true, side: .right, sidebar_open: true })
	decorations_bar.set_multi_workspace(workspace.downgrade(), &host) or { panic(err) }
	tree := decorations_bar.render(&Window{ decorations: .client, platform: .linux, wayland: true, scale_factor: 1.25 }, &Theme{ rounding: 8, background: 10, base08_rem: 0.5, base04_rem: 0.25 }) or { panic(err) }
	assert tree.rounded_bottom_left == 8 && tree.rounded_bottom_right == 0
	assert tree.margin_top == -1 && tree.margin_bottom == -1 && tree.border_bottom == 1 && tree.border_color == 10
	assert tree.role == 'toolbar' && tree.aria_label == 'Status bar' && tree.tab_group && tree.key_context == 'StatusBar'
	assert tree.gap_rem == 0.5 && tree.padding_rem == 0.25
	server := decorations_bar.render(&Window{ decorations: .server }, &Theme{ rounding: 8 }) or { panic(err) }
	assert server.border_bottom == 0 && server.margin_top == 0 && server.rounded_bottom_left == 0
	tiled := decorations_bar.render(&Window{ decorations: .client, platform: .windows, tiled_bottom: true }, &Theme{ rounding: 8 }) or { panic(err) }
	assert tiled.rounded_bottom_left == 0 && tiled.rounded_bottom_right == 0 && tiled.margin_top == 0
}

fn test_arrow_focus_clamps_at_both_ends_and_ignores_modified_keys() {
	host := new_host()
	focus_bar := new_bar(&host)
	tree := focus_bar.render(&Window{}, &Theme{}) or { panic(err) }
	assert !(tree.binding.invoke('right', true, &host) or { panic(err) })
	assert !(tree.binding.invoke('tab', false, &host) or { panic(err) })
	assert tree.binding.invoke('right', false, &host) or { panic(err) }
	assert host.state.get().focused_index == 1
	assert tree.binding.invoke('right', false, &host) or { panic(err) }
	assert host.state.get().focused_index == 1
	assert tree.binding.invoke('left', false, &host) or { panic(err) }
	assert tree.binding.invoke('left', false, &host) or { panic(err) }
	assert host.state.get().focused_index == 0 && host.state.get().stopped == 4
	drop_owned(focus_bar)
	assert !(tree.binding.invoke('right', false, &host) or { panic(err) })
}

fn test_render_tree_and_any_view_retain_and_release_actual_item_owner() {
	host := new_host()
	lifetime_bar := new_bar(&host)
	state := item_state(1, false)
	weak := state.downgrade()
	lifetime_bar.add_left_item(status_item(TestItem{ state: state }), &host) or { panic(err) }
	mut tree := lifetime_bar.render(&Window{}, &Theme{}) or { panic(err) }
	drop_owned(lifetime_bar)
	assert tree.left.children[0].views[0].read().type_id() == 1
	tree.drop()
	assert weak.upgrade() == none
}

fn test_unavailable_settings_service_does_not_fake_persistence() {
	host := MissingHost{}
	hide := new_hide_status_item(TestHide{ count: arc.new_atomic(0) })
	if _ := hide.apply(&host) {
		assert false
	} else {
		assert err.msg().contains('unavailable')
	}
}
