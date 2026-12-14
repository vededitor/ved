module editorfold

import modules.project.lsplogstore as native

fn release_test_entity(id u64) {
	assert id > 0
}

fn entity(id u64) native.Entity { return native.new_entity(id, release_test_entity) }

fn make_editor(owner &native.Entity, mode EditorMode) Editor {
	return new_editor(owner, entity(2), entity(3), mode)
}

fn point_range(start u32, end u32) PointRange {
	return PointRange{ start: Point{ row: start }, end: Point{ row: end, column: 2 } }
}

fn selection_at(start u32, end u32) Selection {
	range := point_range(start, end)
	return Selection{ start: range.start, end: range.end, display_range: range }
}

fn crease_at(start u32, end u32) CreaseAtRow {
	return CreaseAtRow{ row: start, crease: Crease{ range: point_range(start, end) } }
}

fn make_snapshot(text string, selections []Selection, singleton bool) Snapshot {
	lines := text.split('\n')
	newest := if selections.len > 0 { selections.last().clone() } else { Selection{} }
	return Snapshot{
		owner:          entity(10)
		text:           text
		max_point:      Point{ row: u32(lines.len - 1), column: u32(lines.last().len) }
		singleton:      singleton
		item_singleton: singleton
		selections:     selections.clone()
		adjusted:       selections
		newest:         newest
		all_buffer_ids: [
			u64(1),
			2,
			3,
		]
	}
}

struct FakeHost {
	Adapter
mut:
	state             Snapshot @[required]
	creases           []CreaseAtRow
	explicit_rows     []u32
	folded_rows       []u32
	indent_rows       []u32
	folds             []Fold
	folded_ids        []u64
	events            []string
	added             []Crease
	removed           []TextRange
	removed_type      string
	inclusive         bool
	selection_changed bool
	works             []Work
	newlines          []NewlineChanges
	newlines_pending  bool
	restore_disabled  bool = true
	workspace         ?i64
	path              ?string
	stored            []StoredFold
	saved             []StoredFold
	restoration       []PointRange
	timer_pending     bool
	db_error          string
	load_error        bool
	display_length    u32 = 99
	row_shift         u32
}

fn (mut host FakeHost) snapshot(_ &Editor, _ SnapshotKind) Snapshot {
	return host.state.clone()
}

fn (mut host FakeHost) crease(_ &Snapshot, row u32, explicit_only bool) ?Crease {
	if explicit_only && row !in host.explicit_rows { return none }
	for item in host.creases { if item.row == row { return item.crease.clone() } }
	return none
}

fn (mut host FakeHost) is_line_folded(_ &Snapshot, row u32) bool {
	return row in host.folded_rows
}

fn (mut host FakeHost) starts_indent(_ &Snapshot, row u32) bool {
	return row in host.indent_rows
}

fn (mut host FakeHost) line_length(snapshot &Snapshot, row u32, display bool) u32 {
	if display { return host.display_length }
	lines := snapshot.text.split('\n')
	return if int(row) < lines.len { u32(lines[int(row)].len) } else { u32(0) }
}

fn (mut host FakeHost) line_blank(snapshot &Snapshot, row u32) bool {
	lines := snapshot.text.split('\n')
	return lines[int(row)].trim_space().len == 0
}

fn (mut host FakeHost) raw_indent(snapshot &Snapshot, row u32) u32 {
	lines := snapshot.text.split('\n')
	mut count := u32(0)
	for byte in lines[int(row)] {
		if byte != ` ` && byte != `\t` { break }
		count++
	}
	return count
}

fn (mut host FakeHost) to_display(_ &Snapshot, point Point) Point { return point }

fn (mut host FakeHost) to_buffer(_ &Snapshot, point Point) Point {
	return Point{ row: point.row + host.row_shift, column: point.column }
}

fn offset_point(text &string, offset u64) Point {
	mut row := u32(0)
	mut column := u32(0)
	for i, byte in text {
		if u64(i) >= offset { break }
		if byte == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

fn point_offset(text &string, point Point) u64 {
	mut row := u32(0)
	mut start := u64(0)
	for i, byte in text {
		if row == point.row { return min_u64(start + point.column, u64(text.len)) }
		if byte == `\n` {
			row++
			start = u64(i + 1)
		}
	}
	return min_u64(start + point.column, u64(text.len))
}

fn (mut host FakeHost) range_to_points(snapshot &Snapshot, range TextRange) PointRange {
	return match range {
		PointRange { range }
		OffsetRange {
			PointRange{ start: offset_point(&snapshot.text, range.start), end: offset_point(&snapshot.text, range.end) }
		}
		AnchorRange {
			PointRange{ start: offset_point(&snapshot.text, range.start.token), end: offset_point(&snapshot.text, range.end.token) }
		}
	}
}

fn (mut host FakeHost) range_to_offsets(snapshot &Snapshot, range TextRange) OffsetRange {
	return match range {
		PointRange {
			OffsetRange{ start: point_offset(&snapshot.text, range.start), end: point_offset(&snapshot.text, range.end) }
		}
		OffsetRange { range }
		AnchorRange { OffsetRange{ start: range.start.token, end: range.end.token } }
	}
}

fn (mut host FakeHost) anchor(_ &Snapshot, offset u64, bias Bias) Anchor {
	return Anchor{ token: offset, buffer_id: 1, bias: bias }
}

fn (mut host FakeHost) buffer_ids_for_range(_ &Snapshot, range AnchorRange) []u64 {
	if range.start.buffer_id == range.end.buffer_id { return [range.start.buffer_id] }
	return [range.start.buffer_id, range.end.buffer_id]
}

fn (mut host FakeHost) folds_in_range(_ &Snapshot, _ TextRange) []Fold {
	return host.folds.clone()
}

fn (mut host FakeHost) folded_buffers(display &native.Entity) FoldedBuffers {
	return folded_buffer_view(display.clone(), host.folded_ids.clone())
}

fn (mut host FakeHost) map_fold(_ &native.Entity, creases []Crease) {
	host.events << 'fold'
	host.added = creases
}

fn (mut host FakeHost) map_unfold(_ &native.Entity, ranges []TextRange, inclusive bool) {
	host.events << 'unfold'
	host.removed = ranges
	host.inclusive = inclusive
}

fn (mut host FakeHost) map_remove_type(_ &native.Entity, ranges []TextRange, type_tag string) {
	host.events << 'remove_type'
	host.removed = ranges
	host.removed_type = type_tag
}

fn (mut host FakeHost) map_fold_buffers(_ &native.Entity, ids []u64) {
	for id in ids { if id !in host.folded_ids { host.folded_ids << id } }
	host.events << 'fold_buffers'
}

fn (mut host FakeHost) map_unfold_buffers(_ &native.Entity, ids []u64) {
	mut kept := []u64{}
	for id in host.folded_ids { if id !in ids { kept << id } }
	host.folded_ids = kept
	host.events << 'unfold_buffers'
}

fn (mut host FakeHost) remove_buffer_selections(_ &Editor, _ &Snapshot, _ &[]u64) bool {
	host.events << 'remove_selections'
	return host.selection_changed
}

fn (mut host FakeHost) invalidate_selection_goals(_ &Editor, _ &Snapshot) {
	host.events << 'invalidate_goals'
}

fn (mut host FakeHost) autoscroll_fit(_ &Editor) { host.events << 'autoscroll' }

fn (mut host FakeHost) update_data_on_scroll(_ &Editor, update bool) {
	assert !update
	host.events << 'update_scroll'
}

fn (mut host FakeHost) inlay_visibility_changed(_ &Editor) { host.events << 'inlay' }

fn (mut host FakeHost) emit(event BufferFoldEvent) { host.events << '${event.folded}:${event.ids}' }

fn (mut host FakeHost) notify() { host.events << 'notify' }

fn (mut host FakeHost) disable_header(_ &native.Entity, buffer_id u64) {
	host.events << 'disable:${buffer_id}'
}

fn (mut host FakeHost) update_widths(_ &native.Entity, widths []RendererWidth) bool {
	return widths.len > 0
}

fn (mut host FakeHost) placeholder(_ &native.Entity) Placeholder {
	return Placeholder{ collapsed_text: '...' }
}

fn (mut host FakeHost) insert_creases(_ &native.Entity, creases []Crease) []u64 {
	host.added = creases
	return [u64(7)]
}

fn (mut host FakeHost) remove_creases(_ &native.Entity, ids []u64) []RemovedCrease {
	return [RemovedCrease{ id: ids[0] }]
}

fn (mut host FakeHost) render_toggle(renderer &native.Entity, _ u32, _ bool, callback ToggleCallback) RenderPlan {
	return RenderPlan{ kind: 'custom', owners: [renderer.clone()], callbacks: [callback] }
}

fn (mut host FakeHost) render_trailer(renderer &native.Entity, _ u32, _ bool) RenderPlan {
	return RenderPlan{ kind: 'trailer', owners: [renderer.clone()] }
}

fn (mut host FakeHost) settings() Settings {
	return Settings{ restore_empty_tab: host.restore_disabled }
}

fn (mut host FakeHost) update_restoration(_ &Editor, ranges []PointRange) {
	host.restoration = ranges
	host.events << 'restore'
}

fn (mut host FakeHost) workspace_id(_ &Editor) ?i64 { return host.workspace }

fn (mut host FakeHost) file_path(_ &native.Entity) ?string { return host.path }

fn (mut host FakeHost) database() native.Entity { return entity(20) }

fn (mut host FakeHost) spawn(work Work) native.Entity {
	host.works << work
	return entity(u64(100 + host.works.len))
}

fn (mut host FakeHost) start_timer(ms u64) native.Entity {
	assert ms == 200
	host.events << 'timer'
	return entity(30)
}

fn (mut host FakeHost) delete_file_folds(db &native.Entity, workspace_id i64, file_path string) native.Entity {
	assert db.id() == 20
	host.events << 'delete:${workspace_id}:${file_path}'
	return entity(31)
}

fn (mut host FakeHost) save_file_folds(db &native.Entity, workspace_id i64, file_path string, folds []StoredFold) native.Entity {
	assert db.id() == 20
	host.saved = folds
	host.events << 'save:${workspace_id}:${file_path}'
	return entity(31)
}

fn (mut host FakeHost) get_file_folds(_ i64, _ &string) ![]StoredFold {
	if host.load_error { return error('db failed') }
	return host.stored.clone()
}

fn (mut host FakeHost) poll_native(task &native.Entity) NativePoll {
	return NativePoll{
		state:         if task.id() == 30 && host.timer_pending { .pending } else { .ready }
		error_message: if task.id() == 31 {
			host.db_error.clone()
		} else {
			''
		}
	}
}

fn (mut host FakeHost) start_newline_scan(scan NewlineScan) native.Entity {
	host.newlines << scan.run(mut host)
	return entity(40)
}

fn (mut host FakeHost) poll_newline_scan(_ &native.Entity) NewlinePoll {
	if host.newlines_pending { return NewlinePoll{} }
	return NewlinePoll{ state: .ready, values: [host.newlines.pop()] }
}

fn (mut host FakeHost) log_error(message string) { host.events << 'error:${message}' }

fn test_gutter_and_toggle_visibility_and_callback_ownership() {
	assert (GutterDimensions{ margin: 3, right_padding: 5 }).fold_area_width() == 8
	mut owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	mut host := FakeHost{ state: make_snapshot('a\nb\nc', [], true), creases: [crease_at(0, 2)], indent_rows: [u32(0)] }
	render_snapshot := host.state.clone()
	if _ := render_snapshot.render_crease_toggle(0, false, owner.clone(), mut host) {
		assert false
	}
	plan := render_snapshot.render_crease_toggle(0, true, owner.clone(), mut host) or { panic('missing disclosure') }
	assert plan.kind == 'disclosure' && plan.expanded && !plan.toggle_state
	assert plan.callbacks[0].strong.len == 0 && plan.callbacks[0].weak.len == 1
	assert plan.callbacks[0].invoke(false, mut editor, mut host)
	assert host.added.len == 1
	host.folded_rows = [u32(0)]
	folded := render_snapshot.render_crease_toggle(0, false, owner.clone(), mut host) or { panic('missing folded disclosure') }
	assert !folded.expanded && folded.toggle_state
	assert folded.callbacks[0].invoke(true, mut editor, mut host)
	assert host.events.contains('unfold')
	owner.release()
	assert !plan.callbacks[0].invoke(false, mut editor, mut host)
}

fn test_custom_renderer_strong_callback_and_inline_trailer() {
	owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	custom := Crease{ range: point_range(0, 2), render_toggle: [entity(51)], render_trailer: [entity(52)] }
	mut host := FakeHost{ state: make_snapshot('a\nb\nc', [], true), creases: [CreaseAtRow{ crease: custom }], explicit_rows: [u32(0)] }
	render_snapshot := host.state.clone()
	plan := render_snapshot.render_crease_toggle(0, false, owner.clone(), mut host) or { panic('custom') }
	assert plan.kind == 'custom' && plan.callbacks[0].strong.len == 1
	assert plan.callbacks[0].invoke(true, mut editor, mut host)
	assert host.events[0] == 'fold'
	assert plan.callbacks[0].invoke(false, mut editor, mut host)
	assert host.events.contains('unfold')
	trailer := render_snapshot.render_crease_trailer(0, mut host) or { panic('trailer') }
	assert trailer.kind == 'trailer'
	host.creases = [CreaseAtRow{ crease: Crease{ kind: .block, render_trailer: [entity(53)] } }]
	if _ := render_snapshot.render_crease_trailer(0, mut host) {
		assert false
	}
}

fn test_non_recursive_skips_nested_creases_and_recursive_includes_them() {
	owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	mut host := FakeHost{
		state:   make_snapshot('0\n1\n2\n3\n4\n5', [selection_at(0, 4)], true)
		creases: [
			crease_at(0, 4),
			crease_at(1, 3),
		]
	}
	editor.fold(mut host)
	assert host.added.len == 1
	assert host.added[0].range == TextRange(point_range(0, 4))
	editor.fold_recursive(mut host)
	assert host.added.len == 2
	host.state = make_snapshot('0\n1\n2\n3\n4\n5', [selection_at(2, 2)], true)
	editor.fold(mut host)
	assert host.added.len == 1 && host.added[0].range == TextRange(point_range(1, 3))
	editor.fold_recursive(mut host)
	assert host.added.len == 2
}

fn test_fold_at_and_unfold_at_use_strict_selection_overlap() {
	owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	mut host := FakeHost{ state: make_snapshot('abcd\nefgh\nijkl', [Selection{ start: Point{}, end: Point{} }], true), creases: [crease_at(0, 2)] }
	editor.fold_at(0, mut host)
	assert !host.events.contains('autoscroll')
	host.state = make_snapshot('abcd\nefgh\nijkl', [Selection{ start: Point{ column: 1 }, end: Point{ column: 1 } }], true)
	editor.unfold_at(0, mut host)
	assert host.events.contains('autoscroll') && host.inclusive
	assert host.removed[0] == TextRange(PointRange{ end: Point{ column: 4 } })
	assert editor.scrollbar_dirty && editor.indent_guides_dirty
}

fn test_unfold_line_and_recursive_display_coordinate_order() {
	owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	mut host := FakeHost{ state: make_snapshot('aaa\nbbbbb\nccccccc', [selection_at(0, 0)], true), row_shift: 1, display_length: 50 }
	editor.unfold_lines(mut host)
	assert host.removed[0] == TextRange(PointRange{ start: Point{ row: 1 }, end: Point{ row: 1, column: 5 } })
	editor.unfold_recursive(mut host)
	assert host.removed[0] == TextRange(PointRange{ start: Point{ row: 1 }, end: Point{ row: 1, column: 50 } })
}

fn test_buffer_folding_preserves_order_selection_invalidation_and_empty_guards() {
	owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	mut host := FakeHost{ state: make_snapshot('x', [], false), folded_ids: [u64(2)], selection_changed: true }
	editor.fold_buffers([u64(1), 2, 1], mut host)
	assert host.events == ['fold_buffers', 'remove_selections', 'invalidate_goals', 'true:[1, 1]',
		'inlay', 'notify']
	assert editor.has_any_buffer_folded(mut host)
	view := editor.folded_buffers(mut host)
	assert u64(1) in view.ids()
	editor.unfold_buffer(1, mut host)
	assert !editor.is_buffer_folded(1, mut host)
	before := host.events.len
	editor.unfold_buffer(1, mut host)
	assert host.events.len == before
	host.state = make_snapshot('x', [], true)
	editor.fold_buffer(3, mut host)
	assert host.events.len == before && !editor.has_any_buffer_folded(mut host)
}

fn test_multi_buffer_selection_toggle_and_pending_unfold() {
	owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	state := Snapshot{ owner: entity(10), text: 'x', disjoint_anchors: [AnchorRange{ start: Anchor{ buffer_id: 1 }, end: Anchor{ buffer_id: 2 } }], pending_anchors: [AnchorRange{ start: Anchor{ buffer_id: 3 }, end: Anchor{ buffer_id: 3 } }] }
	mut host := FakeHost{ state: state, folded_ids: [u64(1)] }
	editor.toggle_fold(mut host)
	assert host.folded_ids.len == 0
	editor.toggle_fold(mut host)
	assert host.folded_ids == [u64(1), 2]
	editor.fold_buffer(3, mut host)
	editor.unfold_buffers_with_selections(mut host)
	assert host.folded_ids.len == 0
}

fn test_async_fold_all_owned_tasks_and_weak_editor_cancellation() {
	mut owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	mut host := FakeHost{ state: make_snapshot('x', [], false) }
	editor.fold_all(mut host)
	assert host.folded_ids.len == 0 && host.works.len == 1
	mut work := host.works.pop()
	assert work.poll(mut editor, mut host) == .ready
	assert host.folded_ids == [u64(1), 2, 3]
	editor.unfold_all(mut host)
	mut unfold := host.works.pop()
	assert unfold.poll(mut editor, mut host) == .ready && host.folded_ids.len == 0
	editor.fold_all(mut host)
	mut cancelled := host.works.pop()
	owner.release()
	assert cancelled.poll(mut editor, mut host) == .ready && host.folded_ids.len == 0
}

fn test_level_traversal_skips_selection_and_reaches_nested_levels() {
	owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	mut host := FakeHost{
		state:   make_snapshot('a\nb\nc\nd\ne\nf\ng', [selection_at(2, 2)], true)
		creases: [
			crease_at(0, 3),
			crease_at(1, 2),
			crease_at(4, 5),
		]
	}
	editor.fold_at_level_1(mut host)
	assert host.added.len == 1 && host.added[0].range == TextRange(point_range(4, 5))
	host.state = make_snapshot('a\nb\nc\nd\ne\nf\ng', [], true)
	editor.fold_at_level_2(mut host)
	assert host.added.len == 1 && host.added[0].range == TextRange(point_range(1, 2))
	editor.fold_all(mut host)
	assert host.added.len == 3
}

fn test_current_indentation_level_blank_and_equal_end_indent_branches() {
	owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	mut host := FakeHost{
		state:   make_snapshot('root\n inner\n  tail\nnext\nx', [selection_at(2, 2)], true)
		creases: [
			crease_at(0, 2),
			crease_at(1, 2),
			crease_at(3, 4),
		]
	}
	editor.fold_at_current_indentation_level(mut host)
	assert host.added.len == 0
	host.state = make_snapshot('root\n inner\ntail\nnext\nx', [selection_at(2, 2)], true)
	editor.fold_at_current_indentation_level(mut host)
	assert host.added.len == 1 && host.added[0].range == TextRange(point_range(3, 4))
	host.state = make_snapshot('root\n \ntail', [selection_at(1, 1)], true)
	count := host.events.len
	editor.fold_at_current_indentation_level(mut host)
	assert host.events.len == count
}

fn test_fingerprints_stay_inside_fold_and_clip_multibyte_boundaries() {
	text := ('outside' + 'é'.repeat(20) + 'AFTER').to_owned()
	fold := fingerprint_fold(&text, OffsetRange{ start: 7, end: 47 })
	sfp := fold.start_fingerprint or { panic('sfp') }
	efp := fold.end_fingerprint or { panic('efp') }
	assert sfp == 'é'.repeat(16) && efp == 'é'.repeat(16)
	assert clip_offset(&text, 8, .left) == 7 && clip_offset(&text, 8, .right) == 9
	short := fingerprint_fold(&text, OffsetRange{ start: 7, end: 11 })
	assert short.start_fingerprint or { '' } == 'éé'
	assert short.end_fingerprint or { '' } == 'éé'
}

fn test_restore_folds_exact_relocated_sequential_missing_and_clipped() {
	text := 'prefix ABCD gap EFGH suffix ABCD gap EFGH'.to_owned()
	folds := [
		StoredFold{ start: 0, end: 13, start_fingerprint: 'ABCD', end_fingerprint: 'EFGH' },
		StoredFold{ start: 0, end: 13, start_fingerprint: 'ABCD', end_fingerprint: 'EFGH' },
		StoredFold{ start: 0, end: 4 },
		StoredFold{ start: 0, end: 3, start_fingerprint: 'missing', end_fingerprint: 'end' },
	]
	ranges := restore_fold_ranges(&text, &folds)
	assert ranges == [TextRange(OffsetRange{ start: 7, end: 20 }),
		TextRange(OffsetRange{ start: 28, end: 41 })]
	short_text := 'xxéab'.to_owned()
	shorts := [StoredFold{ start: 0, end: 100, start_fingerprint: 'é', end_fingerprint: 'é' }]
	assert restore_fold_ranges(&short_text, &shorts) == [TextRange(OffsetRange{ start: 2, end: 6 })]
	exact := [StoredFold{ start: 2, end: 4, start_fingerprint: 'é', end_fingerprint: 'é' }]
	assert restore_fold_ranges(&short_text, &exact) == [TextRange(OffsetRange{ start: 2, end: 4 })]
}

fn test_persistence_debounce_saves_or_deletes_with_context_and_no_live_editor() {
	mut owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	fold := Fold{ range: AnchorRange{ start: Anchor{ token: 2 }, end: Anchor{ token: 6 } } }
	mut host := FakeHost{ state: make_snapshot('xxBODYyy', [], true), folds: [fold], restore_disabled: false, workspace: i64(8), path: '/file.rs', timer_pending: true }
	editor.folds_did_change(mut host)
	assert host.restoration.len == 1 && host.works.len == 1
	mut work := host.works.pop()
	owner.release()
	assert work.poll_background(mut host) == .pending
	assert work.poll_background(mut host) == .pending && host.saved.len == 0
	host.timer_pending = false
	assert work.poll_background(mut host) == .pending
	assert host.saved[0].start_fingerprint or { '' } == 'BODY'
	host.db_error = 'disk'
	assert work.poll_background(mut host) == .ready
	assert host.events.contains('error:persisting file folds for workspace WorkspaceId(8): disk')
	host.folds.clear()
	editor.folds_did_change(mut host)
	mut empty := host.works.pop()
	assert empty.poll_background(mut host) == .pending
	assert empty.poll_background(mut host) == .pending
	assert empty.poll_background(mut host) == .ready
	assert host.events.contains('delete:8:/file.rs')
}

fn test_single_line_async_newlines_tag_and_unchanged_fast_path() {
	owner := entity(1)
	mut editor := make_editor(&owner, .single_line)
	mut host := FakeHost{ state: make_snapshot('é\na\n', [], true), newlines_pending: true }
	editor.refresh_single_line_folds(mut host)
	mut work := host.works.pop()
	assert work.poll(mut editor, mut host) == .pending
	host.newlines_pending = false
	assert work.poll(mut editor, mut host) == .ready
	assert host.events == ['remove_type', 'fold'] && host.added.len == 2
	first := host.added[0].range as AnchorRange
	assert first.start.token == 2 && first.end.token == 3 && first.start.bias == .right && first.end.bias == .left
	assert !host.added[0].placeholder.constrain_width && !host.added[0].placeholder.merge_adjacent
	assert host.added[0].placeholder.render_spec[0].text == '\\n'
	for crease in host.added {
		host.folds << Fold{ range: crease.range as AnchorRange, placeholder: crease.placeholder.clone() }
	}
	host.events.clear()
	editor.refresh_single_line_folds(mut host)
	mut same := host.works.pop()
	assert same.poll(mut editor, mut host) == .ready && host.events.len == 0
}

fn test_database_load_flags_error_and_fold_side_effects() {
	owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	mut host := FakeHost{ state: make_snapshot('xBODYz', [], true), restore_disabled: false, stored: [StoredFold{ start: 1, end: 5, start_fingerprint: 'BODY', end_fingerprint: 'BODY' }] }
	editor.load_folds_from_db(9, '/file', mut host)
	assert host.added.len == 1 && host.added[0].range == TextRange(OffsetRange{ start: 1, end: 5 })
	assert !host.events.contains('autoscroll')
	host.load_error = true
	editor.load_folds_from_db(9, '/file', mut host)
	assert host.events.contains('error:db failed')
	host.restore_disabled = true
	count := host.events.len
	editor.load_folds_from_db(9, '/file', mut host)
	assert host.events.len == count
}

fn test_map_wrappers_and_empty_unfold_visibility() {
	owner := entity(1)
	mut editor := make_editor(&owner, .normal)
	mut host := FakeHost{ state: make_snapshot('abc', [], true) }
	empty := []TextRange{}
	editor.unfold_ranges(&empty, true, true, mut host)
	assert host.events == ['inlay'] && !editor.scrollbar_dirty
	editor.disable_header_for_buffer(7, mut host)
	assert host.events[1..] == ['disable:7', 'notify']
	assert editor.update_renderer_widths([RendererWidth{ id: 2, width: 20 }], mut host)
	assert editor.default_fold_placeholder(mut host).collapsed_text or { '' } == '...'
	assert editor.insert_creases([Crease{}], mut host) == [u64(7)]
	assert editor.remove_creases([u64(7)], mut host)[0].id == 7
	ranges := [TextRange(OffsetRange{ end: 2 })]
	editor.remove_folds_with_type(&ranges, 'tag', false, mut host)
	assert host.removed_type == 'tag' && editor.indent_guides_dirty
}
