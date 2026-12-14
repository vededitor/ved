// SPDX-License-Identifier: GPL-3.0-or-later
module diagnosticsview

import modules.project.lsplogstore as native

fn release_test_native(_ u64) {}

fn entity(id u64) native.Entity { return native.new_entity(id, release_test_native) }

fn make_snapshot(id u64, entries []DiagnosticEntry) BufferSnapshot {
	return BufferSnapshot{ owner: entity(1000 + id), buffer_id: id, max_point: Point{ row: 20, column: 10 }, diagnostics: entries }
}

fn anchor_at(id u64, row u32, column u32) Anchor {
	return Anchor{ buffer_id: id, token: u64(row) * 100 + column }
}

fn entry(id u64, group u64, severity Severity, start u32, end u32, message string) DiagnosticEntry {
	return DiagnosticEntry{ range: AnchorRange{ start: anchor_at(id, start, 0), end: anchor_at(id, end, 1) }, diagnostic: Diagnostic{ group_id: group, severity: severity, is_primary: true, message: message } }
}

fn make_view(identity &native.Entity) DiagnosticsView {
	return DiagnosticsView{ identity: identity.downgrade(), project: entity(2), workspace: entity(3).downgrade(), focus: entity(4), editor: entity(5), multibuffer: entity(6), subscription: entity(7) }
}

struct FakeHost {
	Adapter
mut:
	next_id            u64 = 100
	state              EditorState
	project            ProjectState
	warnings           ?bool
	snapshots          map[u64]BufferSnapshot
	dirty_ids          []u64
	missing_ids        []u64
	nodes              map[u64]SyntaxNode
	ancestor           ?u64
	outline            ?PointRange
	blank_rows         []u32
	indents            map[u32]u32
	default_indent     u32 = 8
	works              []Work
	polls              []NativePoll
	timers             []u64
	paths              []ProjectPath
	commands           []EditorCommand
	removed            []u64
	ranges             []PointExcerptRange
	inserted           []EditorBlock
	groups             [][]PointDiagnosticEntry
	context            u32 = 2
	notifications      int
	events             []EditorEvent
	errors             []string
	infos              []string
	registrations      []string
	bindings           []Binding
	created            []CreateKind
	options            []CreateOptions
	detached           []native.Entity
	workspace_existing []native.Entity
	workspace_active   ?u64
	activated          []bool
	added              []SplitView
}

fn (mut host FakeHost) next() native.Entity {
	host.next_id++
	return entity(host.next_id)
}

fn (mut host FakeHost) install_renderer() { host.registrations << 'renderer' }

fn (mut host FakeHost) observe_new(kind string) { host.registrations << kind }

fn (mut host FakeHost) register_action(action Action) { host.registrations << action.str() }

fn (mut host FakeHost) create(kind CreateKind, _ []native.Entity, options CreateOptions) native.Entity {
	host.created << kind
	host.options << options
	return host.next()
}

fn (mut host FakeHost) bind(binding Binding) native.Entity {
	host.bindings << binding
	return host.next()
}

fn (mut host FakeHost) detach(token native.Entity) { host.detached << token }

fn (mut host FakeHost) project_state(_ &native.Entity) ProjectState { return host.project.clone() }

fn (mut host FakeHost) editor_state(_ &native.Entity, _ &native.Entity, _ &native.Entity) EditorState {
	return host.state.clone()
}

fn (mut host FakeHost) buffer_for_id(_ &native.Entity, id u64) ?native.Entity {
	if id in host.missing_ids { return none }
	return entity(id)
}

fn (mut host FakeHost) buffer_dirty(buffer &native.Entity) bool {
	return buffer.id() in host.dirty_ids
}

fn (mut host FakeHost) buffer_snapshot(buffer &native.Entity) BufferSnapshot {
	if value := host.snapshots[buffer.id()] { return value.clone() }
	return make_snapshot(buffer.id(), []DiagnosticEntry{})
}

fn (mut host FakeHost) path_key(buffer &native.Entity) ProjectPath {
	return ProjectPath{ worktree_id: 1, path: buffer.id().str() }
}

fn (mut host FakeHost) clip_point(snap &BufferSnapshot, point Point, _ Bias) Point {
	return if point.row > snap.max_point.row {
		snap.max_point
	} else {
		Point{ row: point.row, column: if point.column > 10 { u32(10) } else { point.column } }
	}
}

fn (mut host FakeHost) outline_range(_ &BufferSnapshot, _ PointRange) ?PointRange {
	return host.outline
}

fn (mut host FakeHost) syntax_ancestor(_ &BufferSnapshot, _ PointRange) ?u64 {
	return host.ancestor
}

fn (mut host FakeHost) syntax_node(_ &BufferSnapshot, id u64) SyntaxNode {
	return (host.nodes[id] or { panic('missing node') }).clone()
}

fn (mut host FakeHost) line_indent(_ &BufferSnapshot, row u32) LineIndent {
	return LineIndent{ blank: row in host.blank_rows, spaces: host.indents[row] or { host.default_indent } }
}

fn (mut host FakeHost) tab_size(_ &BufferSnapshot, _ Point) u32 { return 4 }

fn (mut host FakeHost) row_count(snap &BufferSnapshot) u32 { return snap.max_point.row + 1 }

fn (mut host FakeHost) anchor(snap &BufferSnapshot, point Point, bias Bias) Anchor {
	return Anchor{ buffer_id: snap.buffer_id, token: u64(point.row) * 100 + point.column, bias: bias }
}

fn (mut host FakeHost) point(_ &BufferSnapshot, value Anchor) Point {
	return Point{ row: u32(value.token / 100), column: u32(value.token % 100) }
}

fn (mut host FakeHost) offset(_ &BufferSnapshot, value Anchor) u64 { return value.token }

fn (mut host FakeHost) diagnostic_blocks(entries []PointDiagnosticEntry, _ &BufferSnapshot, _ Toolbar, _ &native.Entity) []DiagnosticBlock {
	host.groups << entries.clone()
	return [DiagnosticBlock{ initial_range: entries[0].range, markdown: host.next() }]
}

fn (mut host FakeHost) context_lines() u32 { return host.context }

fn (mut host FakeHost) remove_blocks(_ &native.Entity, ids []u64) { host.removed << ids }

fn (mut host FakeHost) set_excerpt_ranges(_ &native.Entity, _ ProjectPath, _ native.Entity, _ &BufferSnapshot, ranges []PointExcerptRange) {
	host.ranges = ranges
}

fn (mut host FakeHost) anchor_in_multibuffer(_ &native.Entity, value Anchor) ?MultiAnchor {
	return MultiAnchor{ excerpt_id: 1, anchor: value }
}

fn (mut host FakeHost) insert_blocks(_ &native.Entity, blocks []EditorBlock) []u64 {
	mut ids := []u64{}
	for i in 0 .. blocks.len { ids << u64(100 + i) }
	host.inserted = blocks
	return ids
}

fn (mut host FakeHost) command(_ &native.Entity, command EditorCommand) CommandResult {
	kind := command.kind
	host.commands << command
	return if kind in [.save, .reload] {
		CommandResult{ success: true, owners: [host.next()] }
	} else {
		CommandResult{ success: true }
	}
}

fn (mut host FakeHost) spawn(work Work) native.Entity {
	host.works << work
	return host.next()
}

fn (mut host FakeHost) timer(milliseconds u64) native.Entity {
	host.timers << milliseconds
	return host.next()
}

fn (mut host FakeHost) open_buffer(_ &native.Entity, path ProjectPath) native.Entity {
	host.paths << path
	return host.next()
}

fn (mut host FakeHost) poll_native(_ &native.Entity) NativePoll {
	if host.polls.len > 0 { return host.polls.pop_left() }
	return NativePoll{ state: .ready }
}

fn (mut host FakeHost) global_warnings() ?bool { return host.warnings }

fn (mut host FakeHost) set_global_warnings(value bool) { host.warnings = value }

fn (mut host FakeHost) workspace_state(_ &native.Entity) WorkspaceState {
	return WorkspaceState{ existing: host.workspace_existing.clone(), active_id: host.workspace_active, project: entity(2), configured_warnings: true }
}

fn (mut host FakeHost) activate_item(_ &native.Entity, _ native.Entity, focus bool, activate bool) {
	host.activated = [focus, activate]
}

fn (mut host FakeHost) add_view(_ &native.Entity, identity native.Entity, view DiagnosticsView) {
	host.added << SplitView{ identity: identity, value: view }
}

fn (mut host FakeHost) item_events(event &EditorEvent) []ItemEvent {
	return [ItemEvent{ kind: event.kind.str(), payload: event.payload.clone() }]
}

fn (mut host FakeHost) project_items(_ &native.Entity) []native.Entity { return [entity(8)] }

fn (mut host FakeHost) active_project_path(_ &native.Entity) ?ProjectPath {
	return ProjectPath{ worktree_id: 1, path: 'main.v' }
}

fn (mut host FakeHost) emit(event EditorEvent) { host.events << event }

fn (mut host FakeHost) notify() { host.notifications++ }

fn (mut host FakeHost) log_error(message string) { host.errors << message }

fn (mut host FakeHost) log_info(message string) { host.infos << message }

fn (mut host FakeHost) log_debug(_ string) {}

fn test_context_padding_anchor_bias_and_clipping() {
	mut host := FakeHost{}
	mut task := context_range_for_entry(PointRange{ start: Point{ row: 4 }, end: Point{ row: 5 } }, 3, make_snapshot(1, []DiagnosticEntry{}))
	result := task.poll(mut host)
	assert result.ready && result.range.start.token == 100 && result.range.end.token == 710
	assert result.range.start.bias == .right && result.range.end.bias == .left
	assert task.poll(mut host).range == result.range
}

fn test_outline_trimming_uses_trimmed_size_but_returns_original_range() {
	mut host := FakeHost{
		outline:    PointRange{ start: Point{ row: 2 }, end: Point{ row: 8 } }
		blank_rows: [
			u32(2),
			3,
			4,
			6,
			7,
			8,
		]
	}
	mut task := heuristic_syntactic_expand(PointRange{ start: Point{ row: 5 }, end: Point{ row: 5 } }, 1, make_snapshot(1, []DiagnosticEntry{}))
	result := task.poll(mut host)
	assert result.ready && result.range == ?RowRange(RowRange{ start: 2, end: 8 })
}

fn test_large_input_and_missing_syntax_fall_back() {
	mut host := FakeHost{}
	mut long := heuristic_syntactic_expand(PointRange{ start: Point{}, end: Point{ row: 10 } }, 2, make_snapshot(1, []DiagnosticEntry{}))
	assert long.poll(mut host).range == none
	mut missing := heuristic_syntactic_expand(PointRange{}, 2, make_snapshot(1, []DiagnosticEntry{}))
	assert missing.poll(mut host).range == none
}

fn test_syntax_ancestor_yields_and_snapshot_is_owned() {
	mut host := FakeHost{
		ancestor: 1
		nodes:    {
			u64(1): SyntaxNode{ id: 1, grammar_name: 'expression', parent: 2 }
			u64(2): SyntaxNode{ id: 2, start: Point{ row: 1 }, end: Point{ row: 4 }, grammar_name: 'statement_block' }
		}
	}
	mut owner := entity(10)
	weak := owner.downgrade()
	mut task := heuristic_syntactic_expand(PointRange{}, 10, BufferSnapshot{ owner: owner.clone(), buffer_id: 1, max_point: Point{ row: 20, column: 10 } })
	owner.release()
	assert !task.poll(mut host).ready
	if alive := weak.upgrade() {
		assert alive.id() == 10
	} else {
		assert false
	}
	assert task.poll(mut host).range == ?RowRange(RowRange{ start: 1, end: 4 })
}

fn test_oversized_syntax_uses_child_intervals() {
	mut host := FakeHost{
		ancestor: 1
		nodes:    {
			u64(1): SyntaxNode{ id: 1, end: Point{ row: 40 }, children: [u64(2), 3, 4] }
			u64(2): SyntaxNode{ id: 2, end: Point{ row: 4 } }
			u64(3): SyntaxNode{ id: 3, end: Point{ row: 8 } }
			u64(4): SyntaxNode{ id: 4, end: Point{ row: 40 } }
		}
	}
	mut task := heuristic_syntactic_expand(PointRange{ start: Point{ row: 5 }, end: Point{ row: 6 } }, 10, make_snapshot(1, []DiagnosticEntry{}))
	assert task.poll(mut host).range == ?RowRange(RowRange{ start: 4, end: 8 })
}

fn test_statement_expansion_requires_boundaries_on_both_sides() {
	mut host := FakeHost{
		ancestor:   1
		nodes:      {
			u64(1): SyntaxNode{ id: 1, start: Point{ row: 5 }, end: Point{ row: 6 }, grammar_name: 'expression_statement' }
		}
		indents:    {
			u32(3): u32(0)
		}
		blank_rows: [u32(8)]
	}
	mut task := heuristic_syntactic_expand(PointRange{ start: Point{ row: 5 }, end: Point{ row: 6 } }, 6, make_snapshot(1, []DiagnosticEntry{}))
	assert task.poll(mut host).range == ?RowRange(RowRange{ start: 3, end: 8 })
	mut limited := heuristic_syntactic_expand(PointRange{ start: Point{ row: 5 }, end: Point{ row: 6 } }, 2, make_snapshot(1, []DiagnosticEntry{}))
	assert limited.poll(mut host).range == ?RowRange(RowRange{ start: 5, end: 6 })
}

fn test_empty_render_warning_button_and_tab_counts() {
	identity := entity(1)
	mut view := make_view(&identity)
	view.summary = Summary{ warning_count: 2 }
	mut host := FakeHost{ state: EditorState{ empty: true, multibuffer_empty: true } }
	plan := view.render(mut host)
	assert plan.key_context == 'Diagnostics' && plan.children[0].key_context == 'EmptyPane'
	assert plan.children[0].children[0].text == 'No errors in workspace'
	assert plan.children[0].children[1].text == 'Show 2 warnings'
	view.warning_button_clicked(mut host)
	assert host.warnings == ?bool(true) && host.notifications == 1
	view.include_warnings = true
	assert view.render(mut host).children[0].owners.len == 1
	assert view.tab_content('muted').children[0].children[1].text == '2'
}

fn test_close_diagnosticless_respects_selection_dirty_and_missing() {
	identity := entity(1)
	mut view := make_view(&identity)
	view.blocks[4] = [u64(9)]
	mut host := FakeHost{
		state:       EditorState{
			selected_buffer_ids: [u64(1)]
			excerpts:            [
				Excerpt{ buffer_id: 1 },
				Excerpt{ buffer_id: 2 },
				Excerpt{ buffer_id: 3 },
				Excerpt{ buffer_id: 4 },
				Excerpt{ buffer_id: 5 },
				Excerpt{ buffer_id: 5 },
			]
		}
		dirty_ids:   [u64(2)]
		missing_ids: [u64(3)]
	}
	view.close_diagnosticless_buffers(true, mut host)
	assert host.commands.len == 1 && host.commands[0].path.path == '5'
	view.close_diagnosticless_buffers(false, mut host)
	assert host.commands.len == 3 && host.commands[1].path.path == '1'
}

fn test_unchanged_diagnostics_ignore_group_ids_and_replace_only_changed() {
	identity := entity(1)
	view := make_view(&identity)
	mut host := FakeHost{}
	a := [entry(9, 1, .error, 2, 2, 'bad')]
	b := [entry(9, 2, .error, 2, 2, 'bad')]
	snap := make_snapshot(9, []DiagnosticEntry{})
	assert view.diagnostics_are_unchanged(&a, &b, &snap, mut host)
	c := [entry(9, 2, .warning, 2, 2, 'bad')]
	assert !view.diagnostics_are_unchanged(&a, &c, &snap, mut host)
}

fn test_excerpt_group_filter_sort_initial_selection_and_blocks() {
	identity := entity(1)
	mut view := make_view(&identity)
	view.blocks[9] = [u64(33)]
	mut host := FakeHost{
		state:     EditorState{ empty: true, multibuffer_empty: true, focus_is_focused: true }
		snapshots: {
			u64(9): make_snapshot(9, [entry(9, 1, .warning, 2, 2, 'warn'),
				entry(9, 2, .error, 8, 8, 'later'), entry(9, 3, .error, 4, 4, 'first')])
		}
	}
	mut task := view.update_excerpts(entity(9), .dirty, mut host)
	assert task.poll(mut view, mut host) == .ready
	assert host.groups.len == 2 && host.removed == [u64(33)]
	assert host.ranges.len == 2 && host.ranges[0].primary.start.row == 4
	assert host.inserted.len == 2 && host.inserted[0].height == 1 && host.inserted[0].priority == 1
	assert host.commands[0].kind == .select_anchor_range && host.commands[1].kind == .focus
	assert view.diagnostics[9].len == 3 && view.blocks[9] == [u64(100), 101]
	mut unchanged := view.update_excerpts(entity(9), .all, mut host)
	assert unchanged.poll(mut view, mut host) == .ready && host.groups.len == 2
}

fn test_retained_excerpts_keep_slots_without_diagnostic_blocks() {
	identity := entity(1)
	mut view := make_view(&identity)
	range := ExcerptRange{ context: AnchorRange{ start: anchor_at(9, 1, 0), end: anchor_at(9, 3, 10) }, primary: AnchorRange{ start: anchor_at(9, 2, 0), end: anchor_at(9, 2, 1) } }
	mut host := FakeHost{
		state:     EditorState{ excerpts: [Excerpt{ buffer_id: 9, range: range }] }
		snapshots: {
			u64(9): make_snapshot(9, [entry(9, 1, .error, 8, 8, 'bad')])
		}
	}
	mut task := view.update_excerpts(entity(9), .all, mut host)
	assert task.poll(mut view, mut host) == .ready
	assert host.ranges.len == 2 && host.inserted.len == 1
}

fn test_stale_worker_debounce_sorted_paths_error_continue_and_clear() {
	identity := entity(1)
	mut view := make_view(&identity)
	view.insert_path(ProjectPath{ worktree_id: 2, path: 'b' })
	view.insert_path(ProjectPath{ worktree_id: 1, path: 'a' })
	view.insert_path(ProjectPath{ worktree_id: 1, path: 'a' })
	mut host := FakeHost{
		polls: [NativePoll{ state: .ready }, NativePoll{ state: .ready, error_message: 'cannot open' },
			NativePoll{ state: .ready, owners: [entity(9)] }]
	}
	view.update_stale_excerpts(mut host)
	view.update_stale_excerpts(mut host)
	assert host.works.len == 1
	mut work := host.works.pop()
	assert work.poll(mut view, mut host) == .ready
	assert host.timers == [u64(50)] && host.paths.len == 2 && host.paths[0].worktree_id == 1
	assert host.errors == ['cannot open'] && view.update_excerpts_task.len == 0
}

fn test_summary_event_and_toolbar_cancellation() {
	mut identity := entity(1)
	mut view := make_view(&identity)
	mut host := FakeHost{ project: ProjectState{ summary: Summary{ error_count: 4 } } }
	view.project_event(ProjectEvent{ kind: .diagnostics_updated, paths: [ProjectPath{ path: 'a' }] }, mut host)
	assert host.works.len == 2
	mut summary := host.works.pop_left()
	assert summary.poll(mut view, mut host) == .ready
	assert host.timers[0] == 30 && view.summary.error_count == 4 && host.events[0].kind == .title_changed
	toolbar := Toolbar{ view: identity.downgrade() }
	assert toolbar.is_updating(&view, mut host)
	toolbar.stop_updating(mut view, mut host)
	assert view.update_excerpts_task.len == 0
	identity.release()
	assert !toolbar.include_warnings(&view)
	assert toolbar.get_diagnostics_for_buffer(&view, 9).len == 0
}

fn test_pending_worker_and_toolbar_upgrades_release_native_owner() {
	mut identity := entity(41)
	weak := identity.downgrade()
	mut view := make_view(&identity)
	view.include_warnings = true
	mut host := FakeHost{ polls: [NativePoll{ state: .pending }] }
	mut task := Work{ kind: .summary, view: identity.downgrade(), project: entity(2) }
	assert task.poll(mut view, mut host) == .pending
	toolbar := Toolbar{ view: identity.downgrade() }
	assert toolbar.include_warnings(&view)
	assert !toolbar.is_updating(&view, mut host)
	identity.release()
	if retained := weak.upgrade() {
		mut leaked_owner := retained
		leaked_owner.release()
		assert false, 'completed borrow scopes must not retain the diagnostics entity'
	}
	assert task.poll(mut view, mut host) == .ready
	assert task.error_message == 'diagnostics view was released'
	assert !toolbar.include_warnings(&view)
}

fn test_initialization_deploy_activate_and_item_adapters() {
	mut host := FakeHost{ workspace_existing: [entity(10)], workspace_active: 10 }
	init(mut host)
	register(mut host)
	assert host.registrations.len == 4
	workspace := entity(3)
	deploy(&workspace, mut host)
	assert host.activated == [true, false]
	host.workspace_existing = []native.Entity{}
	deploy(&workspace, mut host)
	assert host.added.len == 1 && host.added[0].value.include_warnings
	assert host.options.last().max_severity == .warning && host.options.last().vertical_scroll_margin == 5
	identity := entity(1)
	mut view := make_view(&identity)
	assert view.tab_tooltip_text()? == 'Project Diagnostics' && view.can_save() && view.can_split()
	assert view.navigate(entity(12), mut host)
	_ := view.save('all', entity(2), mut host)
	_ := view.reload(entity(2), mut host)
	assert view.act_as_type(.editor, &identity)?.id() == 5 && view.act_as_type(.other, &identity) == none
}
