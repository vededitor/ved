// vtest vflags: -ownership
module mousecontextmenu

fn release(_ u64) {}

struct Host {
mut:
	focused        bool
	menu_focus     bool
	move_count     int
	notifications  int
	focus_queue    int
	snapshot_value Snapshot
	last_labels    []string
	last_disabled  []string
}

fn (mut host Host) is_editor_focused() bool { return host.focused }

fn (mut host Host) focus_editor() { host.focused = true }

fn (mut host Host) snapshot() !Snapshot { return host.snapshot_value.clone() }

fn (mut host Host) source_anchor(point DisplayPoint) u64 {
	return u64(point.row * 100 + point.column)
}

fn (mut host Host) pixel_point(source u64) ?Point { return Point{20, 30} }

fn (mut host Host) focused() ?u64 { return u64(4) }

fn (mut host Host) menu_contains_focused(menu &Resource) bool { return host.menu_focus }

fn (mut host Host) focus_menu_after_two_frames(menu Resource) { host.focus_queue++ }

fn (mut host Host) subscribe(menu &Resource, kind SubscriptionKind) !Resource {
	return resource(10 + u64(kind), release)
}

fn (mut host Host) build_menu(presentation MenuPresentation) !Resource {
	for ix in 0 .. presentation.items.len {
		item := &presentation.items[ix]
		host.last_labels << item.label.clone()
		if item.disabled { host.last_disabled << item.label.clone() }
	}
	assert presentation.on_blur_subscription && (presentation.focus or { return error('missing focus') }) == 4
	return resource(3, release)
}

fn (mut host Host) custom_menu(point DisplayPoint) !OptionalResource {
	return OptionalResource{[resource(9, release)]}
}

fn (mut host Host) move_cursor_without_scroll(point DisplayPoint) { host.move_count++ }

fn (mut host Host) notify() { host.notifications++ }

fn test_menu_action_policy_order_and_disabled_states() {
	items := default_items(&Snapshot{ has_selections: true, evaluate_selection: true, run_to_cursor: true, format_selections: true, markdown: true, svg: true, reveal_label: 'Reveal in Files' })
	assert items[0].label == 'Run to Cursor' && items[1].label == 'Evaluate Selection' && items[2].separator
	labels := items.map(it.label)
	assert labels.contains('Add to Agent Thread') && labels.contains('Open Markdown Preview') && labels.contains('Open SVG Preview')
	assert items[items.len - 1].disabled && items[items.len - 2].disabled
	no_ai := default_items(&Snapshot{ has_selections: true, disable_ai: true })
	assert !no_ai.map(it.label).contains('Add to Agent Thread')
}

fn test_pinning_and_dismissal_restore_focus_only_when_needed() {
	mut host := Host{ menu_focus: true, snapshot_value: Snapshot{ last_origin: Point{5, 7}, gutter_width: 4 } }
	snapshot := host.snapshot()!
	pinned := pinned_to_editor(1, Point{50, 60}, resource(1, release), &snapshot, mut host)!
	menu := pinned.values[0].clone()
	assert menu.position.offset == Point{21, 23} && host.focus_queue == 1
	mut editor := Editor{ menu: [menu] }
	dismiss(mut editor, mut host)
	assert editor.menu.len == 0 && host.focused
}

fn test_default_gates_and_custom_menu_bypasses_them() {
	mut host := Host{ snapshot_value: Snapshot{ em_width: 8, line_height: 16 } }
	mut editor := Editor{ full_mode: false, has_project: false }
	deploy_context_menu(mut editor, none, DisplayPoint{}, mut host)!
	assert host.focused && editor.menu.len == 0 && host.notifications == 0
	mut custom := Editor{ full_mode: false, has_custom_menu: true }
	deploy_context_menu(mut custom, none, DisplayPoint{2, 4}, mut host)!
	assert custom.menu[0].position.source == 204
	assert custom.menu[0].position.offset == Point{8, 16}
	assert host.notifications == 1
}

fn test_half_open_selection_range_and_pending_selection_are_respected() {
	range := DisplayRange{DisplayPoint{1, 0}, DisplayPoint{1, 5}}
	mut host := Host{ snapshot_value: Snapshot{ selections: Selections{ pending: range, newest: range }, em_width: 8, line_height: 16 } }
	mut editor := Editor{ has_project: true }
	deploy_context_menu(mut editor, none, DisplayPoint{1, 4}, mut host)!
	assert host.move_count == 0
	on_selection_changed(mut editor, .remote_selections_changed, DisplayRange{}, mut host)
	assert editor.menu.len == 1
	on_selection_changed(mut editor, .local_selections_changed, range, mut host)
	assert editor.menu.len == 1
	on_selection_changed(mut editor, .local_selections_changed, DisplayRange{}, mut host)
	assert editor.menu.len == 0
	deploy_context_menu(mut editor, none, DisplayPoint{1, 5}, mut host)!
	assert host.move_count == 1
}
