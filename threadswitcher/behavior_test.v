module threadswitcher

import sync.arc

struct TestThreadMetadata {
	id string
}

fn (meta &TestThreadMetadata) id_debug() string { return meta.id.clone() }

struct TestTerminalMetadata {
	id   string
	text string
}

fn (meta &TestTerminalMetadata) id_text() string { return meta.id.clone() }

fn (meta &TestTerminalMetadata) display_title() !arc.Arc[string] {
	return arc.new(meta.text.clone())
}

fn make_thread(id string) Entry {
	return ThreadEntry{ title_value: arc.new(id.clone()), icon_value: IconName{ kind: .native, native_id: 42 }, metadata: arc.new[ThreadMetadata](TestThreadMetadata{ id: id }), workspace: arc.new(Workspace{ id: 1 }), timestamp_value: arc.new('now'.to_owned()) }
}

fn make_terminal() Entry {
	return TerminalEntry{ metadata: arc.new[TerminalMetadata](TestTerminalMetadata{ id: 'terminal-7', text: 'Terminal Title' }), workspace: arc.new(Workspace{ id: 2 }), timestamp_value: arc.new('then'.to_owned()) }
}

fn make_view() ThreadSwitcher {
	return new_thread_switcher([make_thread('a'), make_thread('b'), make_terminal()], false, Modifiers{}, arc.new(FocusState{ id: 7 }))
}

fn test_initial_selection_and_empty_boundaries() {
	view := make_view()
	assert view.selected_index() == 1
	effects := view.take_effects()
	assert effects.len == 1 && effects[0].kind == .preview
	assert (view.selected_entry() or { panic('entry') }).element_id() == 'thread-switcher-thread-b'
	last := new_thread_switcher([make_thread('a'), make_thread('b')], true, Modifiers{}, arc.new(FocusState{ id: 1 }))
	assert last.selected_index() == 1
	empty := new_thread_switcher([]Entry{}, false, Modifiers{}, arc.new(FocusState{ id: 2 }))
	assert empty.selected_entry() == none
	empty.select_next()
	empty.select_previous()
	empty.select_first()
	empty.select_last()
	assert empty.take_effects().len == 0
	one := new_thread_switcher([make_thread('only')], false, Modifiers{}, arc.new(FocusState{ id: 3 }))
	assert one.selected_index() == 0
}

fn test_navigation_wraps_and_emits_in_source_order() {
	view := make_view()
	drop_owned(view.take_effects())
	view.select_first()
	effects := view.take_effects()
	assert effects.len == 2 && effects[0].kind == .preview && effects[1].kind == .notify
	assert view.core.get().scroll.get().calls.load() == 3
	view.select_previous()
	assert view.selected_index() == 2
	view.select_next()
	assert view.selected_index() == 0
	drop_owned(view.take_effects())
	view.select_index(0)
	view.select_index(99)
	assert view.take_effects().len == 0
	view.toggle(true)
	assert view.selected_index() == 2
	view.toggle(false)
	assert view.selected_index() == 0
}

fn test_confirmation_cancel_and_focus_out_are_distinct() {
	view := make_view()
	drop_owned(view.take_effects())
	view.select_and_confirm(99)
	assert view.take_effects().len == 0
	view.select_and_confirm(2)
	confirmed := view.take_effects()
	assert confirmed.len == 2 && confirmed[0].kind == .confirmed && confirmed[1].kind == .dismiss_event
	view.cancel()
	cancelled := view.take_effects()
	assert cancelled[0].kind == .dismissed && cancelled[1].kind == .dismiss_event
	tree := view.render(&Theme{}) or { panic(err) }
	assert tree.focus_out.invoke()
	focused_out := view.take_effects()
	assert focused_out[0].kind == .dismissed && focused_out[1].kind == .dismiss_event
}

fn test_modifier_release_dispatches_confirm_once() {
	view := new_thread_switcher([make_thread('a')], false, Modifiers{ bits: 3 }, arc.new(FocusState{ id: 1 }))
	drop_owned(view.take_effects())
	view.handle_modifiers_changed(Modifiers{ bits: 7 })
	assert view.take_effects().len == 0
	view.handle_modifiers_changed(Modifiers{ bits: 1 })
	effects := view.take_effects()
	assert effects.len == 1 && effects[0].kind == .dispatch_confirm
	view.handle_modifiers_changed(Modifiers{})
	assert view.take_effects().len == 0
	empty := new_thread_switcher([]Entry{}, false, Modifiers{ bits: 1 }, arc.new(FocusState{ id: 2 }))
	empty.handle_modifiers_changed(Modifiers{})
	assert empty.take_effects()[0].kind == .dismiss_event
	unmodified := make_view()
	drop_owned(unmodified.take_effects())
	unmodified.handle_modifiers_changed(Modifiers{})
	assert unmodified.take_effects().len == 0
}

fn test_entry_variants_and_row_rendering() {
	draft := Entry(ThreadEntry{ title_value: arc.new('Draft'.to_owned()), icon_value: IconName{ kind: .native, native_id: 42 }, external_svg: [arc.new('icon.svg'.to_owned())], status_value: .running, metadata: arc.new[ThreadMetadata](TestThreadMetadata{ id: 'd' }), workspace: arc.new(Workspace{ id: 1 }), project: [arc.new('Project'.to_owned())], stats: DiffStats{ lines_added: 4, lines_removed: 0 }, draft: true, title_generating: true, notified_value: true, timestamp_value: arc.new('now'.to_owned()) })
	assert draft.icon().kind == .circle && draft.icon_from_external_svg() == none
	assert draft.is_draft() && draft.is_title_generating() && draft.notified()
	copy := draft.clone()
	assert copy.element_id() == 'thread-switcher-thread-d'
	terminal := make_terminal()
	assert terminal.icon().kind == .terminal && terminal.status() == .completed
	assert !terminal.is_draft() && !terminal.is_title_generating()
	assert terminal.diff_stats().lines_added == 0
	view := new_thread_switcher([draft, terminal], false, Modifiers{}, arc.new(FocusState{ id: 4 }))
	tree := view.render(&Theme{ muted_icon_opacity: 0.5, elevated_surface_color: 10 }) or { panic(err) }
	assert tree.rows.len == 2 && tree.rows[1].selected
	assert (tree.rows[0].draft_icon_opacity or { panic('opacity') }) == f32(0.1)
	assert tree.rows[0].external_svg.len == 0
	assert *tree.rows[0].project[0].get() == 'Project'
	assert (tree.rows[0].added or { panic('added') }) == 4 && tree.rows[0].removed == none
	assert *tree.rows[1].title.get() == 'Terminal Title'
	drop_owned(view.take_effects())
	assert tree.rows[0].binding.hover(false)
	assert view.take_effects().len == 0
	assert tree.rows[0].binding.hover(true)
	assert view.selected_index() == 0
	assert tree.rows[1].binding.click()
	assert view.selected_index() == 1
}

fn test_render_callbacks_are_weak_and_focus_is_shared() {
	focus := arc.new(FocusState{ id: 8 })
	weak_focus := focus.downgrade()
	view := new_thread_switcher([make_thread('a')], false, Modifiers{}, focus)
	weak_view := view.core.downgrade()
	tree := view.render(&Theme{}) or { panic(err) }
	drop_owned(view)
	assert weak_view.upgrade() == none
	assert !tree.focus_out.invoke()
	assert !tree.rows[0].binding.click()
	retained := weak_focus.upgrade() or { panic('render tree retains focus') }
	assert retained.get().id == 8
	drop_owned(retained)
	drop_owned(tree)
	assert weak_focus.upgrade() == none
}

fn test_missing_terminal_title_adapter_reports_error() {
	terminal := Entry(TerminalEntry{ metadata: arc.new[TerminalMetadata](MissingTerminalMetadata{}), workspace: arc.new(Workspace{ id: 1 }), timestamp_value: arc.new('now'.to_owned()) })
	if _ := terminal.title() {
		assert false
	} else {
		assert err.msg().contains('unavailable')
	}
}
