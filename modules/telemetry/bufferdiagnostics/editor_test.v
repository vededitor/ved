// vtest vflags: -ownership
module bufferdiagnostics

import sync.arc

struct FixtureHost {
mut:
	events         []Operation
	diagnostics    []DiagnosticEntry
	summary        Summary
	excerpts       []ExcerptRange
	block_texts    []string
	next_id        u64 = 10
	fail           ?Operation
	invalid_anchor bool
	disk_running   bool
}

fn (mut host FixtureHost) execute(command Command) !Reply {
	host.events << command.op
	if op := host.fail {
		if command.op == op { return error('fixture native failure') }
	}
	match command.op {
		.project_diagnostics_running { return Reply{ flag: host.disk_running } }
		.focus_handle, .create_multibuffer, .create_editor {
			host.next_id++
			return Reply{ id: host.next_id, identity_id: host.next_id + 100 }
		}
		.summary { return Reply{ summary: host.summary } }
		.snapshot {
			return Reply{ snapshot: Snapshot(arc.new(SnapshotData{ id: 1, remote_id: 5, max_point: Point{ row: 100 }, payload: 'buffer' })) }
		}
		.diagnostics { return Reply{ diagnostics: host.diagnostics.clone() } }
		.resolve_range {
			return Reply{ point_range: PointRange{ start: Point{ row: u32(command.range.start.id) }, end: Point{ row: u32(command.range.end.id) } } }
		}
		.message_equal { return Reply{ flag: command.data.trim_space() == command.path.trim_space() } }
		.render_group {
			mut blocks := []DiagnosticBlock{}
			for entry in command.diagnostics {
				blocks << DiagnosticBlock{ initial_range: PointRange{ start: Point{ row: u32(entry.range.start.id) }, end: Point{ row: u32(entry.range.end.id) } }, markdown: entry.message.clone() }
			}
			return Reply{ diagnostic_blocks: blocks }
		}
		.context_range {
			return Reply{ point_range: PointRange{ start: Point{ row: if int(command.point_range.start.row) > command.context_lines {
				command.point_range.start.row - u32(command.context_lines)
			} else {
				0
			} }, end: Point{ row: command.point_range.end.row + u32(command.context_lines) } } }
		}
		.set_excerpts { host.excerpts = command.excerpts.clone() }
		.anchor_in_buffer {
			if host.invalid_anchor { return Reply{} }
			return Reply{ anchor: Anchor{ id: command.point_range.start.row }, id: command.point_range.end.row }
		}
		.insert_blocks {
			mut ids := []u64{}
			for i in 0 .. command.blocks.len {
				block := &command.blocks[i]
				assert block.height == 1 && block.priority == 1 && block.style == 'Flex'
				assert block.editor.upgrade() != none
				host.block_texts << block.block.markdown.clone()
				ids << u64(i + 1)
			}
			return Reply{ block_ids: ids }
		}
		.flags { return Reply{ conflict: true, dirty: true, capability: .read_only } }
		.navigate { return Reply{ flag: true } }
		.item_events { return Reply{ data: ['item-change'] } }
		.project_items { return Reply{ project_items: [u64(5)] } }
		else {}
	}
	return Reply{}
}

fn fixture_editor(mut host FixtureHost, include bool) BufferDiagnosticsEditor {
	return new_editor('src/main.v', arc.new(EntityIdentity{ id: 1 }), [arc.new(EntityIdentity{ id: 5 })], include, mut host)
}

fn entry(start u64, end u64, group u64, severity Severity, message string) DiagnosticEntry {
	return DiagnosticEntry{ range: AnchorRange{ start: Anchor{ id: start }, end: Anchor{ id: end } }, group_id: group, severity: severity, is_primary: true, message: message }
}

fn test_constructor_configuration_debounce_and_stale_task_cancellation() {
	mut host := FixtureHost{}
	mut editor := fixture_editor(mut host, false)
	assert host.events == [Operation.subscribe_project, .focus_handle, .subscribe_focus, .summary,
		.create_multibuffer, .create_editor, .configure_editor, .subscribe_editor,
		.project_diagnostics_running, .schedule_update]
	assert editor.is_updating()
	old := editor.generation
	editor.update_all_excerpts(mut host)
	assert editor.generation == old
	editor.stop_updating(mut host)
	assert !editor.is_updating()
	editor.run_update(old, 2, mut host) or { panic(err) }
	assert Operation.snapshot !in host.events
	editor.refresh_diagnostics(mut host)
	assert editor.generation > old
}

fn test_group_severity_sorting_excerpts_and_first_focus() {
	mut host := FixtureHost{ diagnostics: [entry(5, 6, 1, .error, 'short'), entry(5, 9, 1, .hint, 'long'),
		entry(2, 3, 2, .warning, 'warning'), entry(1, 2, 3, .error, 'first')] }
	mut editor := fixture_editor(mut host, false)
	editor.container_focused = true
	editor.run_update(editor.generation, 1, mut host) or { panic(err) }
	assert host.block_texts == ['first', 'long', 'short']
	assert host.excerpts.len == 3
	assert host.excerpts[0].context.start.row == 0
	assert host.excerpts[1].primary.end.row == 6
	assert host.excerpts[2].primary.end.row == 9
	assert Operation.remove_blocks in host.events && Operation.select_anchor in host.events && Operation.focus_editor in host.events
	assert host.events.index(.remove_blocks) < host.events.index(.set_excerpts)
	assert host.events.index(.set_excerpts) < host.events.index(.insert_blocks)
	assert !editor.is_updating()
}

fn test_unchanged_comparison_uses_rendered_message_and_resolved_range_only() {
	mut host := FixtureHost{ diagnostics: [entry(2, 3, 1, .error, ' text ')] }
	mut editor := fixture_editor(mut host, false)
	editor.run_update(editor.generation, 0, mut host) or { panic(err) }
	host.events.clear()
	host.diagnostics = [entry(2, 3, 99, .error, 'text')]
	editor.update_excerpts(5, 0, mut host) or { panic(err) }
	assert Operation.set_excerpts !in host.events
	host.diagnostics = [entry(2, 4, 99, .error, 'text')]
	editor.update_excerpts(5, 0, mut host) or { panic(err) }
	assert Operation.set_excerpts in host.events
}

fn test_warning_toggle_clears_cache_and_includes_warnings() {
	mut host := FixtureHost{ diagnostics: [entry(1, 2, 1, .warning, 'warn')] }
	mut editor := fixture_editor(mut host, false)
	editor.run_update(editor.generation, 0, mut host) or { panic(err) }
	assert host.block_texts.len == 0
	editor.toggle_warnings(mut host)
	assert editor.include_warnings() && editor.diagnostics.len == 0
	editor.run_update(editor.generation, 0, mut host) or { panic(err) }
	assert host.block_texts == ['warn']
}

fn test_project_events_ignore_other_paths_and_defer_while_focused() {
	mut host := FixtureHost{}
	mut editor := fixture_editor(mut host, false)
	editor.stop_updating(mut host)
	host.events.clear()
	editor.project_event(.diagnostics_updated, &['other.v'], mut host)
	assert host.events.len == 0
	editor.container_focused = true
	editor.project_event(.diagnostics_updated, &['src/main.v'], mut host)
	assert host.events == [Operation.summary]
	editor.focus_out(false, false, mut host)
	assert editor.is_updating()
	editor.stop_updating(mut host)
	host.disk_running = true
	editor.project_event(.disk_started, &[]string{}, mut host)
	assert editor.is_updating()
	host.disk_running = false
	editor.project_event(.disk_finished, &[]string{}, mut host)
	assert editor.update_tasks.len == 1
}

fn test_render_tab_warning_label_and_item_forwarding() {
	mut host := FixtureHost{ summary: Summary{ warning_count: 1 } }
	mut editor := fixture_editor(mut host, false)
	view := editor.render()
	assert view.empty && view.label == 'No problems in'
	assert view.warning_button or { '' } == 'Show 1 warning'
	assert editor.tab_content().label == 'main.v'
	assert editor.tab_content().warnings == 1
	assert editor.has_conflict(mut host) && editor.is_dirty(mut host) && !editor.has_deleted_file(mut host)
	assert editor.capability(mut host) == .read_only
	assert editor.can_save() && editor.can_split()
	assert editor.navigate('position', mut host)
	editor.reload(1, mut host) or { panic(err) }
	editor.save('format', 1, mut host) or { panic(err) }
	assert editor.to_item_events('change', mut host) == ['item-change']
	editor.open_file(mut host)
	assert host.events.last() == .open_path
}

fn expired_toolbar(mut host FixtureHost) WeakToolbar {
	editor := fixture_editor(mut host, false)
	return editor.weak()
}

fn test_weak_toolbar_lifetime_and_split_has_independent_state() {
	mut host := FixtureHost{}
	weak := expired_toolbar(mut host)
	assert !weak.alive()
	mut editor := fixture_editor(mut host, true)
	valid := editor.weak()
	assert valid.alive() && valid.include_warnings(&editor)
	other := editor.clone_on_split(mut host)
	assert !valid.include_warnings(&other)
	assert other.project.strong_count() == 2
	valid.stop_updating(mut editor, mut host)
	assert !editor.is_updating()
}

fn test_errors_propagate_and_failed_update_remains_pending_like_source() {
	mut host := FixtureHost{ diagnostics: [entry(1, 2, 1, .error, 'bad')] }
	mut editor := fixture_editor(mut host, false)
	host.fail = .snapshot
	editor.run_update(editor.generation, 0, mut host) or { assert err.msg() == 'fixture native failure' }
	assert editor.is_updating()
	host.fail = .save
	editor.save('', 1, mut host) or {
		assert err.msg() == 'fixture native failure'
		return
	}
	assert false
}

fn test_missing_anchor_filters_block_placement() {
	mut host := FixtureHost{ diagnostics: [entry(1, 2, 1, .error, 'bad')], invalid_anchor: true }
	mut editor := fixture_editor(mut host, false)
	editor.run_update(editor.generation, 0, mut host) or { panic(err) }
	assert host.excerpts.len == 1
	assert host.block_texts.len == 0
	assert Operation.select_anchor !in host.events
}

fn test_deploy_reuses_existing_tab_and_without_active_path_is_noop() {
	mut host := FixtureHost{}
	state := WorkspaceState{ active_path: 'src/main.v', project: arc.new(EntityIdentity{ id: 1 }), existing_paths: ['src/main.v'], existing_ids: [u64(90)] }
	assert deploy(&state, mut host) == none
	assert host.events == [Operation.activate_item]
	mut empty_host := FixtureHost{}
	empty := WorkspaceState{ project: arc.new(EntityIdentity{}) }
	assert deploy(&empty, mut empty_host) == none
	assert empty_host.events.len == 0
}
