// SPDX-License-Identifier: GPL-3.0-or-later
module lsplocations

import sync.arc

struct BufferFixture implements IClone {
	id     u64
	text   string
	paths  []ProjectPath
	chunks []Chunk
}

struct QueryFixture implements IClone {
	id        u64
	status    PollStatus
	locations []Location
	message   string
mut:
	pending int
}

struct ModalRecord implements IClone {
	kind    PickerKind
	matches []LocationMatch
	origin  []NavigationEntry
	project arc.Arc[NativeEntity]
	editor  arc.Weak[NativeEntity]
}

struct OpenRecord implements IClone {
	editor   u64
	location Location
	split    bool
	hover    bool
	origin   []NavigationEntry
}

struct LspFixture {
mut:
	full               bool          = true
	lsp                bool          = true
	resolvable         bool          = true
	setting            OpenResultsIn = .picker
	fallback           bool
	workspace          []arc.Arc[NativeEntity]
	project            []arc.Arc[NativeEntity]
	buffers            []BufferFixture
	queries            []QueryFixture
	no_query           bool
	open_tasks         []OpenTask
	modal              []ModalRecord
	opens              []OpenRecord
	open_pending       int
	open_failure       bool
	registered         []PickerKind
	registered_editors []arc.Weak[NativeEntity]
	detached           []arc.Arc[NativeEntity]
	observed           int
	renderers          int
	listeners          int
	propagated         int
	dismissed          int
	notifications      int
	toasts             []string
	toast_ids          []string
	errors             []string
	logs               []string
	unavailable        []string
	query_calls        []DefinitionKind
	reference_calls    int
	fuzzy_candidates   []arc.Arc[CandidateSet]
	fuzzy_query        string
	fuzzy_pending      int
	fuzzy_indices      []int
	fuzzy_calls        int
	picker_delegates   []LspLocationsDelegate
	picker_previews    []arc.Arc[NativeEntity]
	icons              bool = true
	icon_calls         int
	styled_syntax      []StyledHighlight
	styled_overlay     []StyledHighlight
}

struct LspCounts {
mut:
	created  map[u64]int
	released map[u64]int
}

__global (
	lsp_fixture LspFixture
	lsp_counts  LspCounts
)

fn (mut value LspFixture) reset() {
	unsafe {
		value.open_tasks.free()
		value.detached.free()
		value.workspace.free()
		value.project.free()
		value.queries.free()
		value.modal.free()
		value.opens.free()
		value.registered_editors.free()
		value.picker_delegates.free()
		value.picker_previews.free()
		value.fuzzy_candidates.free()
		value.buffers.free()
		value.registered.free()
		value.toasts.free()
		value.toast_ids.free()
		value.errors.free()
		value.logs.free()
		value.unavailable.free()
		value.query_calls.free()
		value.fuzzy_query.free()
		value.fuzzy_indices.free()
		value.styled_syntax.free()
		value.styled_overlay.free()
	}
	value=LspFixture{}
}

fn (mut value LspCounts) reset() {unsafe {value.created.free();value.released.free()};value=LspCounts{}}

fn reset_case() {
	lsp_fixture.reset()
	lsp_counts.reset()
}

fn release_entity(id u64) {
	lsp_counts.released[id]++
	if id == 2000 { lsp_fixture.fuzzy_candidates.clear() }
	if id == 700 {
		lsp_fixture.picker_delegates.clear()
		lsp_fixture.picker_previews.clear()
	}
}

fn owned(id u64) arc.Arc[NativeEntity] {
	lsp_counts.created[id]++
	return entity(id, release_entity)
}

fn assert_released(name string) {
	lsp_fixture.reset()
	for id, count in lsp_counts.created {
		assert lsp_counts.released[id] == count, '${name}: resource ${id}: created ${count}, released ${lsp_counts.released[id]}'
	}
}

fn sample_path(worktree u64, path string) ProjectPath {
	return ProjectPath{ worktree_id: worktree, path: path }
}

fn sample_location(buffer &arc.Arc[NativeEntity], start u64, end u64) Location {
	return Location{ buffer: buffer.clone(), range: AnchorRange{Anchor{start}, Anchor{end}} }
}

fn sample_match(buffer &arc.Arc[NativeEntity], path string, line u32, start u64, end u64) LocationMatch {
	return LocationMatch{ path: sample_path(1, path), buffer: buffer.clone(), anchor_range: AnchorRange{Anchor{start}, Anchor{end}}, range: ByteRange{start, end}, display_text: 'alpha beta', syntax_highlights: [
		SyntaxHighlight{ByteRange{0, 5}, 1},
		SyntaxHighlight{ByteRange{6, 10}, 999},
	], match_range: ByteRange{1, 4}, line_number: line }
}

fn buffer_fixture(id u64) &BufferFixture {
	for i in 0 .. lsp_fixture.buffers.len {
		if lsp_fixture.buffers[i].id == id { return &lsp_fixture.buffers[i] }
	}
	panic('unknown fixture buffer ${id}')
}

fn snapshot_buffer(snapshot u64) u64 { return snapshot - 100 }

fn row_starts(text &string) []u64 {
	mut starts := [u64(0)]
	for i, ch in text.bytes() { if ch == 10 { starts << u64(i + 1) } }
	return starts
}

struct MockHost {}

fn (mut _ MockHost) observe_new_editors() arc.Arc[NativeEntity] {
	lsp_fixture.observed++
	return owned(500)
}

fn (mut _ MockHost) detach(resource arc.Arc[NativeEntity]) {
	assert resource.strong_count() == 1
	lsp_fixture.detached << resource
}

fn (mut _ MockHost) editor_is_full(_ u64) bool { return lsp_fixture.full }

fn (mut _ MockHost) editor_lsp_enabled(_ u64) bool { return lsp_fixture.lsp }

fn (mut _ MockHost) register_action_renderer(_ u64) arc.Arc[NativeEntity] {
	lsp_fixture.renderers++
	return owned(501)
}

fn (mut _ MockHost) register_navigation(_ u64, kind PickerKind, handle arc.Weak[NativeEntity]) arc.Arc[NativeEntity] {
	lsp_fixture.registered << kind
	lsp_fixture.registered_editors << handle
	return owned(510 + u64(kind))
}

fn (mut _ MockHost) register_definition_listener(_ u64) { lsp_fixture.listeners++ }

fn (mut _ MockHost) propagate() { lsp_fixture.propagated++ }

fn (mut _ MockHost) open_results_setting() OpenResultsIn { return lsp_fixture.setting }

fn (mut _ MockHost) definition_fallback_references() bool { return lsp_fixture.fallback }

fn (mut _ MockHost) can_resolve(_ u64, _ Anchor) bool { return lsp_fixture.resolvable }

fn (mut _ MockHost) workspace(_ u64) []arc.Arc[NativeEntity] {
	return lsp_fixture.workspace.clone()
}

fn (mut _ MockHost) project(_ u64) arc.Arc[NativeEntity] { return lsp_fixture.project[0].clone() }

fn (mut _ MockHost) spawn_open(task OpenTask) { lsp_fixture.open_tasks << task }

fn (mut _ MockHost) toggle_modal(_ u64, kind PickerKind, matches []LocationMatch, project arc.Arc[NativeEntity], editor arc.Weak[NativeEntity], origin []NavigationEntry) {
	lsp_fixture.modal << ModalRecord{ kind: kind, matches: matches, project: project, editor: editor, origin: origin }
}

fn (mut _ MockHost) begin_references(_ u64, _ u64) []arc.Arc[NativeEntity] {
	lsp_fixture.reference_calls++
	if lsp_fixture.no_query { return []arc.Arc[NativeEntity]{} }
	return [owned(1000)]
}

fn (mut _ MockHost) begin_definition(_ u64, kind DefinitionKind) []arc.Arc[NativeEntity] {
	lsp_fixture.query_calls << kind
	if lsp_fixture.no_query { return []arc.Arc[NativeEntity]{} }
	return [owned(1001 + u64(kind))]
}

fn (mut _ MockHost) poll_locations(id u64) QueryPoll {
	for i in 0 .. lsp_fixture.queries.len {
		if lsp_fixture.queries[i].id == id {
			if lsp_fixture.queries[i].pending > 0 {
				lsp_fixture.queries[i].pending--
				return QueryPoll{}
			}
			return QueryPoll{ status: lsp_fixture.queries[i].status, locations: lsp_fixture.queries[i].locations.clone(), error_message: lsp_fixture.queries[i].message.clone() }
		}
	}
	return QueryPoll{ status: .ready }
}

fn (mut _ MockHost) log_error(message &string) { lsp_fixture.logs << message.clone() }

fn (mut _ MockHost) log_unavailable(kind &string) { lsp_fixture.unavailable << kind.clone() }

fn (mut _ MockHost) show_error(_ u64, message &string) { lsp_fixture.errors << message.clone() }

fn (mut _ MockHost) show_toast(_ u64, message &string, identity &string, autohide bool) {
	assert autohide
	lsp_fixture.toasts << message.clone()
	lsp_fixture.toast_ids << identity.clone()
}

fn (mut _ MockHost) open_location(editor u64, location Location, split bool) arc.Arc[NativeEntity] {
	lsp_fixture.opens << OpenRecord{ editor: editor, location: location, split: split }
	return owned(600)
}

fn (mut _ MockHost) navigate_hover_location(editor u64, location Location, origin NavigationEntry, split bool) arc.Arc[NativeEntity] {
	lsp_fixture.opens << OpenRecord{ editor: editor, location: location, split: split, hover: true, origin: [origin] }
	return owned(601)
}

fn (mut _ MockHost) detach_and_log_error(task arc.Arc[NativeEntity]) {
	lsp_fixture.detached << task
}

fn (mut _ MockHost) poll_open(_ u64) OpenPoll {
	if lsp_fixture.open_pending > 0 {
		lsp_fixture.open_pending--
		return OpenPoll{}
	}
	if lsp_fixture.open_failure { return OpenPoll{ status: .failed, error_message: 'open failed' } }
	return OpenPoll{ status: .ready }
}

fn (mut _ MockHost) create_preview(project arc.Arc[NativeEntity]) arc.Arc[NativeEntity] {
	drop_owned(project)
	return owned(702)
}

fn (mut _ MockHost) create_picker(delegate LspLocationsDelegate, preview arc.Arc[NativeEntity]) arc.Arc[NativeEntity] {
	lsp_fixture.picker_delegates << delegate
	lsp_fixture.picker_previews << preview
	return owned(700)
}

fn (mut _ MockHost) subscribe_dismiss(_ u64) arc.Arc[NativeEntity] { return owned(701) }

fn (mut _ MockHost) focus_handle(picker u64) arc.Arc[NativeEntity] {
	assert picker == 700
	return owned(703)
}

fn (mut _ MockHost) emit_dismiss() { lsp_fixture.dismissed++ }

fn (mut _ MockHost) snapshot(buffer u64) Snapshot {
	return Snapshot{ native: owned(100 + buffer), file: buffer_fixture(buffer).paths.clone() }
}

fn (mut _ MockHost) buffer_has_file(buffer u64) bool { return buffer_fixture(buffer).paths.len > 0 }

fn (mut _ MockHost) offset_for_anchor(_ u64, anchor Anchor) u64 { return anchor.id }

fn (mut _ MockHost) offset_to_point(snapshot u64, offset u64) Point {
	buffer := buffer_fixture(snapshot_buffer(snapshot))
	starts := row_starts(&buffer.text)
	mut row := 0
	for i, start in starts { if start <= offset { row = i } }
	return Point{ row: u32(row), column: u32(offset - starts[row]) }
}

fn (mut _ MockHost) point_to_offset(snapshot u64, point Point) u64 {
	buffer := buffer_fixture(snapshot_buffer(snapshot))
	starts := row_starts(&buffer.text)
	return starts[int(point.row)] + u64(point.column)
}

fn (mut _ MockHost) line_length(snapshot u64, row u32) u32 {
	return u32(buffer_fixture(snapshot_buffer(snapshot)).text.split('\n')[int(row)].len)
}

fn (mut _ MockHost) text_for_range(snapshot u64, range ByteRange) string {
	return buffer_fixture(snapshot_buffer(snapshot)).text[int(range.start)..int(range.end)].clone()
}

fn (mut host MockHost) chunks(snapshot u64, range ByteRange, tree_sitter bool, diagnostics bool) []Chunk {
	assert tree_sitter && !diagnostics
	buffer := buffer_fixture(snapshot_buffer(snapshot))
	if buffer.chunks.len > 0 { return buffer.chunks.clone() }
	return [Chunk{ text: host.text_for_range(snapshot, range), syntax_highlight_id: 1 }]
}

fn (mut _ MockHost) begin_fuzzy(candidates arc.Arc[CandidateSet], query string, smart_case bool, penalize_length bool, limit int) arc.Arc[NativeEntity] {
	assert !smart_case && penalize_length && limit == candidates.get().items.len
	lsp_fixture.fuzzy_calls++
	lsp_fixture.fuzzy_candidates << candidates
	lsp_fixture.fuzzy_query = query.clone()
	drop_owned(query)
	return owned(2000)
}

fn (mut _ MockHost) poll_fuzzy(_ u64) FuzzyPoll {
	if lsp_fixture.fuzzy_pending > 0 {
		lsp_fixture.fuzzy_pending--
		return FuzzyPoll{}
	}
	return FuzzyPoll{ ready: true, indices: lsp_fixture.fuzzy_indices.clone() }
}

fn (mut _ MockHost) notify() { lsp_fixture.notifications++ }

fn (mut _ MockHost) path_file_name(path &ProjectPath) string {
	return path.path.all_after_last('/').clone()
}

fn (mut _ MockHost) path_parent_display(_ u64, path &ProjectPath) string {
	return if path.path.contains('/') {
		path.path.all_before_last('/').clone()
	} else {
		''.to_owned()
	}
}

fn (mut _ MockHost) file_icons_enabled() bool { return lsp_fixture.icons }

fn (mut _ MockHost) file_icon(_ &ProjectPath) ?string {
	lsp_fixture.icon_calls++
	return 'rust.svg'.to_owned()
}

fn (mut _ MockHost) base_spacing_04_rems() f32 { return 0.4 }

fn (mut _ MockHost) base_spacing_06_rems() f32 { return 0.6 }

fn (mut _ MockHost) font_settings() FontSettings {
	return FontSettings{ family: 'Mono', features: ['liga'], fallbacks: ['Fallback'], size: 14, weight: 500 }
}

fn (mut _ MockHost) theme_colors() ThemeColors {
	return ThemeColors{ text: Color{ rgba: [f32(1), 1, 1, 1]! }, text_muted: Color{ rgba: [
		f32(0.1),
		0.2,
		0.3,
		0.8,
	]! }, search_match_background: Color{ rgba: [f32(0.3), 0.4, 0.5, 1]! } }
}

fn (mut _ MockHost) syntax_style(id u32) ?HighlightStyle {
	if id == 1 { return HighlightStyle{ native_style: 'keyword' } }
	return none
}

fn (mut _ MockHost) combine_highlights(syntax []StyledHighlight, overlay StyledHighlight) []StyledHighlight {
	lsp_fixture.styled_syntax = syntax.clone()
	lsp_fixture.styled_overlay = [overlay.clone()]
	mut values := syntax.clone()
	values << overlay
	drop_owned(syntax)
	return values
}

fn poll_open_task(mut task OpenTask, mut host MockHost) {
	for _ in 0 .. 20 { if task.poll(mut host) { return } }
	panic('open task did not finish')
}

fn test_registration_dispatch_and_default_navigation_setting() {
	reset_case()
	exercise_registration()
	assert_released('test_registration_dispatch_and_default_navigation_setting')
}

fn exercise_registration() {
	mut host := MockHost{}
	mut editor := owned(1)
	initialize(mut host)
	assert lsp_fixture.observed == 1
	lsp_fixture.full = false
	register(&editor, mut host)
	assert lsp_fixture.registered.len == 0
	lsp_fixture.full = true
	register(&editor, mut host)
	assert lsp_fixture.renderers == 1
	assert lsp_fixture.registered == [PickerKind.definition, .declaration, .implementation,
		.type_definition, .references]
	render_actions(&editor, mut host)
	lsp_fixture.lsp = false
	render_actions(&editor, mut host)
	assert lsp_fixture.listeners == 1
	weak := editor.downgrade()
	lsp_fixture.setting = .multibuffer
	handle_nav_action(none, .definition, &weak, mut host)
	assert lsp_fixture.propagated == 1
	handle_nav_action(.picker, .definition, &weak, mut host)
	assert lsp_fixture.open_tasks.len == 0
	editor.drop()
	assert lsp_fixture.registered_editors[0].upgrade() == none
}

fn test_build_matches_trimming_clamping_sorting_duplicates_and_snapshot_release() {
	reset_case()
	exercise_build_matches()
	assert_released('test_build_matches_trimming_clamping_sorting_duplicates_and_snapshot_release')
}

fn exercise_build_matches() {
	mut host := MockHost{}
	buffer := owned(10)
	other := owned(11)
	fileless := owned(12)
	lsp_fixture.buffers = [
		BufferFixture{ id: 10, text: '  alpha beta\nx', paths: [sample_path(2, 'b.rs')], chunks: [Chunk{ text: 'alpha', syntax_highlight_id: 1 },
			Chunk{ text: ' ' }, Chunk{ text: 'beta', syntax_highlight_id: 2 }] },
		BufferFixture{ id: 11, text: ' \u2003foo', paths: [sample_path(1, 'a.rs')] },
		BufferFixture{ id: 12, text: 'none' },
	]
	locations := [sample_location(&buffer, 3, 7), sample_location(&other, 0, 2),
		sample_location(&buffer, 3, 7), sample_location(&buffer, 8, 3), sample_location(&fileless, 0, 1),
		sample_location(&buffer, 13, 14)]
	matches := build_location_matches(&locations, mut host)
	assert matches.len == 4
	assert matches[0].path.path == 'a.rs' && matches[0].display_text == 'foo' && matches[0].match_range == ByteRange{0, 0}
	assert matches[1].display_text == 'alpha beta' && matches[1].match_range == ByteRange{1, 5}
	assert matches[1].syntax_highlights == [SyntaxHighlight{ByteRange{0, 5}, 1},
		SyntaxHighlight{ByteRange{6, 10}, 2}]
	assert matches[2].range == ByteRange{8, 3} && matches[2].match_range == ByteRange{1, 6}
	assert matches[3].line_number == 2
	for id in [u64(110), 111, 112] {
		assert lsp_counts.created[id] == 1 && lsp_counts.released[id] == 1
	}
	// Rust sorts by start only, then deduplicates adjacent equal ranges.
	adjacent := [sample_location(&buffer, 3, 4), sample_location(&buffer, 3, 5),
		sample_location(&buffer, 3, 4)]
	adjacent_matches:=build_location_matches(&adjacent, mut host)
	assert adjacent_matches.len == 3
	drop_owned(adjacent_matches)
}

fn test_delegate_grouped_rows_selection_preview_and_candidates() {
	reset_case()
	exercise_delegate()
	assert_released('test_delegate_grouped_rows_selection_preview_and_candidates')
}

fn exercise_delegate() {
	buffer := owned(10)
	project := owned(3)
	editor := owned(1)
	mut delegate := new_delegate(.references, [sample_match(&buffer, 'src/a.rs', 2, 1, 4),
		sample_match(&buffer, 'src/a.rs', 100, 6, 9), sample_match(&buffer, 'b.rs', 7, 11, 13)], project.clone(), editor.downgrade(), []NavigationEntry{})
	assert delegate_name() == 'lsp locations picker'
	assert delegate.placeholder_text() == 'Filter references…'
	assert delegate.match_count() == 6 && delegate.selected_index() == 1
	assert !delegate.select_on_hover()
	assert !delegate.can_select(0) && delegate.can_select(1) && !delegate.can_select(3)
	assert delegate.first_selectable_index() or { panic('first') } == 1
	assert delegate.max_line_number == 100
	assert delegate.candidates.get().items[0].text == 'alpha beta src/a.rs'
	preview := delegate.try_get_preview_data_for_match() or { panic('preview') }
	defer { drop_owned(preview) }
	assert preview.buffer.get().id == 10 && preview.range == ByteRange{1, 4}
	delegate.set_selected_index(0)
	assert delegate.selected_location_match() == none && delegate.try_get_preview_data_for_match() == none
	delegate.set_selected_index(99)
	assert delegate.selected_location_match() == none
	delegate.matches = []int{}
	delegate.rebuild_entries()
	assert delegate.match_count() == 0 && delegate.selected_index() == 0 && delegate.max_line_number == 0
}

fn test_filter_restores_group_order_trims_unicode_and_ignores_dead_picker() {
	reset_case()
	exercise_filter()
	assert_released('test_filter_restores_group_order_trims_unicode_and_ignores_dead_picker')
}

fn exercise_filter() {
	mut host := MockHost{}
	buffer := owned(10)
	project := owned(3)
	editor := owned(1)
	mut picker := owned(9)
	mut delegate := new_delegate(.definition, [sample_match(&buffer, 'a', 1, 0, 1),
		sample_match(&buffer, 'a', 2, 1, 2), sample_match(&buffer, 'b', 3, 2, 3)], project.clone(), editor.downgrade(), []NavigationEntry{})
	lsp_fixture.fuzzy_indices = [2, 0]
	lsp_fixture.fuzzy_pending = 1
	mut filter := delegate.update_matches('\u2003Alpha \u0085', picker.downgrade())
	assert !filter.poll(mut delegate, mut host)
	assert lsp_fixture.fuzzy_query == 'Alpha'
	assert delegate.candidates.strong_count() == 3
	assert filter.poll(mut delegate, mut host)
	assert delegate.matches == [0, 2] && delegate.selected_index() == 1
	assert delegate.candidates.strong_count() == 2
	assert lsp_counts.released[2000] == 1 && lsp_fixture.notifications == 1
	mut all := delegate.update_matches(' \u2003 ', picker.downgrade())
	assert all.poll(mut delegate, mut host)
	assert delegate.matches == [0, 1, 2] && lsp_fixture.fuzzy_calls == 1
	mut expired := delegate.update_matches('x', picker.downgrade())
	picker.drop()
	lsp_fixture.fuzzy_indices = [1]
	assert expired.poll(mut delegate, mut host)
	assert delegate.matches == [0, 1, 2] && lsp_fixture.notifications == 2
}

fn test_query_pending_errors_absent_and_editor_lifetime() {
	reset_case()
	exercise_query()
	assert_released('test_query_pending_errors_absent_and_editor_lifetime')
}

fn exercise_query() {
	mut host := MockHost{}
	mut editor := owned(1)
	mut workspace := owned(2)
	project := owned(3)
	buffer := owned(10)
	lsp_fixture.buffers = [BufferFixture{ id: 10, text: 'alpha', paths: [sample_path(1, 'a.rs')] }]
	lsp_fixture.queries = [QueryFixture{ id: 1004, status: .ready, locations: [sample_location(&buffer, 0, 3)], pending: 1 }]
	mut matches := run_picker_matches(.implementation, editor.downgrade(), workspace.downgrade(), project.clone())
	assert matches.poll(mut host) == .pending
	assert editor.strong_count() == 1 && workspace.strong_count() == 1
	assert matches.poll(mut host) == .ready && matches.matches.len == 1
	assert matches.poll(mut host) == .ready && lsp_fixture.query_calls == [DefinitionKind.implementation]
	assert lsp_counts.released[1004] == 1 && lsp_counts.released[110] == 1
	lsp_fixture.no_query = true
	mut absent := run_picker_query(.references, editor.downgrade(), workspace.downgrade(), project.clone())
	assert absent.poll(mut host) == .stopped && lsp_fixture.toasts.len == 0
	lsp_fixture.no_query = false
	lsp_fixture.queries = [QueryFixture{ id: 1003, status: .failed, message: 'server failed' }]
	mut failed := run_picker_query(.declaration, editor.downgrade(), workspace.downgrade(), project.clone())
	assert failed.poll(mut host) == .stopped
	assert lsp_fixture.errors == ['server failed']
	assert lsp_fixture.logs == ['LSP Declaration query failed: server failed']
	expired_workspace := workspace.downgrade()
	workspace.drop()
	mut unavailable := run_picker_query(.declaration, editor.downgrade(), expired_workspace, project.clone())
	assert unavailable.poll(mut host) == .stopped && lsp_fixture.unavailable == ['workspace']
	weak := editor.downgrade()
	editor.drop()
	mut dead := run_picker_query(.references, weak, arc.Weak[NativeEntity]{}, project.clone())
	assert dead.poll(mut host) == .stopped
	assert lsp_fixture.reference_calls == 1
}

fn test_open_fallback_counts_built_matches_and_awaits_single_jump() {
	reset_case()
	exercise_open_single()
	assert_released('test_open_fallback_counts_built_matches_and_awaits_single_jump')
}

fn exercise_open_single() {
	mut host := MockHost{}
	editor := owned(1)
	workspace := owned(2)
	project := owned(3)
	buffer := owned(10)
	fileless := owned(12)
	lsp_fixture.workspace = [workspace.clone()]
	lsp_fixture.project = [project.clone()]
	lsp_fixture.buffers = [
		BufferFixture{ id: 10, text: 'alpha', paths: [sample_path(1, 'a')] },
		BufferFixture{ id: 12, text: 'ghost' },
	]
	lsp_fixture.fallback = true
	lsp_fixture.open_pending = 1
	lsp_fixture.open_failure = true
	lsp_fixture.queries = [
		QueryFixture{ id: 1001, status: .ready, locations: [sample_location(&fileless, 0, 3)] },
		QueryFixture{ id: 1000, status: .ready, locations: [
			sample_location(&buffer, 0, 3),
			sample_location(&buffer, 0, 3),
		] },
	]
	open_for_editor(.definition, editor.downgrade(), mut host)
	assert lsp_fixture.open_tasks.len == 1
	mut task := lsp_fixture.open_tasks.pop()
	assert !task.poll(mut host)
	assert lsp_fixture.query_calls == [DefinitionKind.symbol] && lsp_fixture.reference_calls == 1
	assert lsp_fixture.opens.len == 1 && !lsp_fixture.opens[0].split && lsp_fixture.opens[0].location.range == AnchorRange{Anchor{0}, Anchor{3}}
	assert task.poll(mut host)
	assert lsp_fixture.logs == ['open failed']
	assert lsp_fixture.modal.len == 0 && lsp_fixture.toasts.len == 0
	assert lsp_counts.released[600] == 1
	assert task.poll(mut host) && lsp_fixture.opens.len == 1
}

fn test_empty_fallback_uses_invoked_message_and_errors_have_no_toast() {
	reset_case()
	exercise_empty_open()
	assert_released('test_empty_fallback_uses_invoked_message_and_errors_have_no_toast')
}

fn exercise_empty_open() {
	mut host := MockHost{}
	editor := owned(1)
	workspace := owned(2)
	project := owned(3)
	lsp_fixture.workspace = [workspace.clone()]
	lsp_fixture.project = [project.clone()]
	lsp_fixture.fallback = true
	open_for_editor(.definition, editor.downgrade(), mut host)
	mut empty := lsp_fixture.open_tasks.pop()
	poll_open_task(mut empty, mut host)
	assert lsp_fixture.toasts == ['No definitions found'] && lsp_fixture.toast_ids == ['NoLspResults']
	assert lsp_fixture.reference_calls == 1
	lsp_fixture.queries = [QueryFixture{ id: 1001, status: .failed, message: 'offline' }]
	open_for_editor(.definition, editor.downgrade(), mut host)
	mut failed := lsp_fixture.open_tasks.pop()
	poll_open_task(mut failed, mut host)
	assert lsp_fixture.toasts.len == 1 && lsp_fixture.errors == ['offline']
	lsp_fixture.no_query = true
	open_for_editor(.references, editor.downgrade(), mut host)
	mut absent := lsp_fixture.open_tasks.pop()
	poll_open_task(mut absent, mut host)
	assert lsp_fixture.toasts.len == 1
}

fn test_multi_location_modal_and_pending_workspace_editor_expiration() {
	reset_case()
	exercise_multi_open()
	assert_released('test_multi_location_modal_and_pending_workspace_editor_expiration')
}

fn exercise_multi_open() {
	mut host := MockHost{}
	mut editor := owned(1)
	mut workspace := owned(2)
	project := owned(3)
	buffer := owned(10)
	lsp_fixture.workspace = [workspace.clone()]
	lsp_fixture.project = [project.clone()]
	lsp_fixture.buffers = [BufferFixture{ id: 10, text: 'alpha beta', paths: [sample_path(1, 'a')] }]
	locations := [sample_location(&buffer, 0, 3), sample_location(&buffer, 6, 9)]
	lsp_fixture.queries = [QueryFixture{ id: 1002, status: .ready, locations: locations.clone() }]
	open_for_editor(.type_definition, editor.downgrade(), mut host)
	mut modal := lsp_fixture.open_tasks.pop()
	poll_open_task(mut modal, mut host)
	assert lsp_fixture.modal.len == 1 && lsp_fixture.modal[0].kind == .type_definition && lsp_fixture.modal[0].origin.len == 0
	assert lsp_fixture.modal[0].matches.len == 2
	lsp_fixture.queries = [QueryFixture{ id: 1002, status: .ready, locations: locations.clone(), pending: 1 }]
	open_for_editor(.type_definition, editor.downgrade(), mut host)
	mut missing_workspace := lsp_fixture.open_tasks.pop()
	assert !missing_workspace.poll(mut host)
	lsp_fixture.workspace.clear()
	workspace.drop()
	assert missing_workspace.poll(mut host) && lsp_fixture.unavailable == ['workspace']
	lsp_fixture.queries = [QueryFixture{ id: 1002, status: .ready, locations: locations.clone(), pending: 1 }]
	new_workspace := owned(4)
	open(.type_definition, editor.clone(), &new_workspace, mut host)
	mut missing_editor := lsp_fixture.open_tasks.pop()
	assert !missing_editor.poll(mut host)
	editor.drop()
	assert missing_editor.poll(mut host) && lsp_fixture.modal.len == 1
}

fn test_definition_action_guard_propagation_and_origin_forwarding() {
	reset_case()
	exercise_definition_action()
	assert_released('test_definition_action_guard_propagation_and_origin_forwarding')
}

fn exercise_definition_action() {
	mut host := MockHost{}
	editor := owned(1)
	workspace := owned(2)
	project := owned(3)
	buffer := owned(10)
	fileless := owned(12)
	lsp_fixture.project = [project.clone()]
	lsp_fixture.buffers = [
		BufferFixture{ id: 10, text: 'alpha beta', paths: [sample_path(1, 'a')] },
		BufferFixture{ id: 12, text: 'ghost' },
	]
	locations := [sample_location(&buffer, 0, 3), sample_location(&buffer, 6, 9)]
	action := DefinitionAction{ editor: editor.downgrade(), position: Anchor{0}, locations: locations.clone(), kind: .typ, origin: [NavigationEntry{ native: owned(20) }] }
	dispatch_definition_action(&action, .capture, mut host)
	assert lsp_fixture.propagated == 0 && lsp_fixture.modal.len == 0
	lsp_fixture.lsp = false
	dispatch_definition_action(&action, .bubble, mut host)
	lsp_fixture.lsp = true
	lsp_fixture.resolvable = false
	handle_definition_locations(&action, mut host)
	assert lsp_fixture.propagated == 0
	lsp_fixture.resolvable = true
	handle_definition_locations(&action, mut host)
	assert lsp_fixture.propagated == 1
	lsp_fixture.workspace = [workspace.clone()]
	lsp_fixture.setting = .multibuffer
	handle_definition_locations(&action, mut host)
	assert lsp_fixture.propagated == 2
	lsp_fixture.setting = .picker
	ghost := DefinitionAction{ editor: editor.downgrade(), locations: [
		sample_location(&buffer, 0, 3),
		sample_location(&fileless, 0, 3),
	] }
	handle_definition_locations(&ghost, mut host)
	assert lsp_fixture.propagated == 3
	duplicate := DefinitionAction{ editor: editor.downgrade(), locations: [
		sample_location(&buffer, 0, 3),
		sample_location(&buffer, 0, 3),
	] }
	handle_definition_locations(&duplicate, mut host)
	assert lsp_fixture.propagated == 4
	handle_definition_locations(&action, mut host)
	assert lsp_fixture.modal.len == 1 && lsp_fixture.modal[0].kind == .type_definition
	assert lsp_fixture.modal[0].origin.len == 1 && lsp_fixture.modal[0].origin[0].native.get().id == 20
	assert action.origin[0].native.strong_count() == 2
	assert editor.strong_count() == 1 && workspace.strong_count() == 2
}

fn test_confirm_uses_origin_once_preserves_split_and_dismisses() {
	reset_case()
	exercise_confirm()
	assert_released('test_confirm_uses_origin_once_preserves_split_and_dismisses')
}

fn exercise_confirm() {
	mut host := MockHost{}
	buffer := owned(10)
	project := owned(3)
	mut editor := owned(1)
	mut delegate := new_delegate(.references, [sample_match(&buffer, 'a', 1, 0, 3)], project.clone(), editor.downgrade(), [NavigationEntry{ native: owned(20) }])
	delegate.confirm(true, mut host)
	assert lsp_fixture.opens.len == 1 && lsp_fixture.opens[0].hover && lsp_fixture.opens[0].split
	assert delegate.origin.len == 0 && lsp_fixture.dismissed == 1
	delegate.confirm(false, mut host)
	assert lsp_fixture.opens.len == 2 && !lsp_fixture.opens[1].hover && !lsp_fixture.opens[1].split
	assert lsp_fixture.dismissed == 2
	delegate.set_selected_index(0)
	delegate.confirm(false, mut host)
	assert lsp_fixture.opens.len == 2
	delegate.set_selected_index(1)
	editor.drop()
	delegate.confirm(false, mut host)
	assert lsp_fixture.opens.len == 2 && lsp_fixture.dismissed == 2
	delegate.dismissed(mut host)
	assert lsp_fixture.dismissed == 3
}

fn test_render_header_separator_line_and_overlay_recipes() {
	reset_case()
	exercise_render()
	assert_released('test_render_header_separator_line_and_overlay_recipes')
}

fn exercise_render() {
	mut host := MockHost{}
	buffer := owned(10)
	project := owned(3)
	editor := owned(1)
	delegate := new_delegate(.definition, [sample_match(&buffer, 'src/a.rs', 2, 1, 4),
		sample_match(&buffer, 'src/a.rs', 100, 6, 9), sample_match(&buffer, 'b.rs', 7, 11, 13)], project.clone(), editor.downgrade(), []NavigationEntry{})
	header := delegate.render_match(0, false, mut host) or { panic('header') }
	assert header.kind == .header && header.file_name == 'a.rs' && header.directory == 'src'
	assert header.directory_visible && header.directory_muted && header.directory_truncate_start
	assert header.icon or { panic('icon') } == 'rust.svg'
	assert header.padding_horizontal_rems == 0.6 && header.padding_vertical_rems == 0.25 && header.gap_rems == 0.375 && header.header_label_gap_rems == 0.25
	assert header.icon_small && header.icon_muted && header.labels_small
	separator := delegate.render_match(3, false, mut host) or { panic('separator') }
	assert separator.divider_horizontal && separator.padding_vertical_rems == 0.4
	line := delegate.render_match(1, true, mut host) or { panic('line') }
	assert line.kind == .matched && line.selected && line.index == 1 && line.line_number == '2'
	assert line.line_number_width_rems == 1.5 && line.line_number_color.rgba[3] == 0.4
	assert line.line_number_align_end && line.line_flex_one && line.line_truncate && line.inset && line.list_spacing_sparse
	assert line.gap_rems == 0.625 && line.text_small
	assert line.line.text == 'alpha beta' && line.line.style.font.family == 'Mono' && line.line.style.font.size == 14 && line.line.style.line_height == 1
	assert lsp_fixture.styled_syntax.len == 1 && lsp_fixture.styled_syntax[0].style.native_style == 'keyword'
	assert lsp_fixture.styled_overlay[0].range == ByteRange{1, 4}
	assert lsp_fixture.styled_overlay[0].style.font_weight or { panic('bold') } == 700
	lsp_fixture.icons = false
	root := delegate.render_match(4, false, mut host) or { panic('root') }
	assert !root.directory_visible && root.icon == none && lsp_fixture.icon_calls == 1
	assert delegate.render_match(-1, false, mut host) == none && delegate.render_match(100, false, mut host) == none
}

fn test_picker_native_composition_focus_and_render_retention() {
	reset_case()
	exercise_picker()
	assert_released('test_picker_native_composition_focus_and_render_retention')
}

fn exercise_picker() {
	mut host := MockHost{}
	buffer := owned(10)
	project := owned(3)
	editor := owned(1)
	picker := new_picker(.implementation, [sample_match(&buffer, 'a', 4, 0, 3)], project.clone(), editor.downgrade(), []NavigationEntry{}, mut host)
	assert picker.picker.get().id == 700 && picker.subscription.get().id == 701
	assert lsp_fixture.picker_delegates.len == 1 && lsp_fixture.picker_delegates[0].kind == .implementation
	focus := picker.focus_handle(mut host)
	assert focus.get().id == 703
	render := picker.render()
	assert render.vertical_flex && render.child.get().id == 700 && picker.picker.strong_count() == 2
	picker_dismissed(mut host)
	assert lsp_fixture.dismissed == 1
}

fn test_cancelling_pending_query_filter_and_open_releases_resources() {
	reset_case()
	exercise_cancellation()
	assert_released('test_cancelling_pending_query_filter_and_open_releases_resources')
}

fn exercise_cancellation() {
	mut host := MockHost{}
	editor := owned(1)
	workspace := owned(2)
	project := owned(3)
	buffer := owned(10)
	picker := owned(9)
	lsp_fixture.workspace = [workspace.clone()]
	lsp_fixture.project = [project.clone()]
	lsp_fixture.queries = [QueryFixture{ id: 1001, status: .ready, pending: 50 }]
	open_for_editor(.definition, editor.downgrade(), mut host)
	mut task := lsp_fixture.open_tasks.pop()
	assert !task.poll(mut host)
	drop_owned(task)
	assert lsp_counts.released[1001] == 1
	mut delegate := new_delegate(.definition, [sample_match(&buffer, 'a', 1, 0, 1)], project.clone(), editor.downgrade(), []NavigationEntry{})
	lsp_fixture.fuzzy_pending = 50
	mut filter := delegate.update_matches('query', picker.downgrade())
	assert !filter.poll(mut delegate, mut host)
	assert delegate.candidates.strong_count() == 3
	drop_owned(filter)
	assert lsp_counts.released[2000] == 1 && delegate.candidates.strong_count() == 1
	assert lsp_fixture.notifications == 0
}
