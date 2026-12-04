// vtest vflags: -ownership
module documentsymbols

import sync.arc

struct TestData {
	source string
	search string
	chunks []Chunk
	boundaries []Range[int]
	missing_anchors []u64
	missing_buffer bool
	missing_cursor bool
	hidden bool
	visible_delta int
	no_highlights bool
	visible_buffers []u64 = [u64(1)]
	disabled []u64
	irrelevant []u64
	lsp_off bool
	language ?Language = Language{ id: 7 }
	symbols SymbolItems
}

struct TestControl implements Drop {
	timer_ready arc.Atomic[bool]
	request_ready arc.Atomic[bool]
	background_ready arc.Atomic[bool]
	start_count arc.Atomic[int]
	fetch_count arc.Atomic[int]
	notify_count arc.Atomic[int]
	timer_drops arc.Atomic[int]
	request_drops arc.Atomic[int]
	background_drops arc.Atomic[int]
	fail_fetch arc.Atomic[bool]
}

fn new_control() arc.Arc[TestControl] {
	return arc.new(TestControl{
		timer_ready: arc.new_atomic(false), request_ready: arc.new_atomic(false), background_ready: arc.new_atomic(false)
		start_count: arc.new_atomic(0), fetch_count: arc.new_atomic(0), notify_count: arc.new_atomic(0)
		timer_drops: arc.new_atomic(0), request_drops: arc.new_atomic(0), background_drops: arc.new_atomic(0)
		fail_fetch: arc.new_atomic(false)
	})
}

@[markused]
fn (mut control TestControl) drop() {
	control.timer_ready.drop(); control.request_ready.drop(); control.background_ready.drop()
	control.start_count.drop(); control.fetch_count.drop(); control.notify_count.drop()
	control.timer_drops.drop(); control.request_drops.drop(); control.background_drops.drop()
	control.fail_fetch.drop()
}

struct TestBuffer implements Drop { mut: data arc.Arc[TestData] }
fn (buffer &TestBuffer) text_for_range(_ Range[TextAnchor]) string { return buffer.data.get().source.clone() }
fn (buffer &TestBuffer) chunks(_ Range[TextAnchor], styling LanguageAwareStyling) []Chunk {
	assert styling.tree_sitter && !styling.diagnostics
	mut result := []Chunk{}
	for index in 0 .. buffer.data.get().chunks.len {
		chunk := &buffer.data.get().chunks[index]
		result << Chunk{ text: chunk.text.clone(), syntax_highlight_id: chunk.syntax_highlight_id }
	}
	return result
}
@[markused]
fn (mut buffer TestBuffer) drop() { buffer.data.drop() }

struct TestSnapshot implements Drop { mut: data arc.Arc[TestData] }
fn (snapshot &TestSnapshot) anchor_to_buffer_anchor(cursor Anchor) ?CursorBuffer {
	if snapshot.data.get().missing_cursor { return none }
	return CursorBuffer{ anchor: TextAnchor{ buffer_id: 1, token: cursor.token }, remote_id: 77 }
}
fn (_ &TestSnapshot) compare_text_anchors(a TextAnchor, b TextAnchor) int {
	return if a.token < b.token { -1 } else if a.token > b.token { 1 } else { 0 }
}
fn (snapshot &TestSnapshot) anchor_in_buffer(anchor TextAnchor) ?Anchor {
	if anchor.token in snapshot.data.get().missing_anchors { return none }
	return Anchor{ token: anchor.token + 100 }
}
fn (snapshot &TestSnapshot) text_anchors_to_visible_anchors(range Range[TextAnchor]) []?Anchor {
	if snapshot.data.get().hidden { return [?Anchor(none), ?Anchor(none)] }
	return [?Anchor(Anchor{ token: range.start.token + 100 }), ?Anchor(Anchor{ token: range.end.token + 100 })]
}
fn (snapshot &TestSnapshot) buffer_for_id(_ u64) ?BufferSnapshot {
	if snapshot.data.get().missing_buffer { return none }
	return TestBuffer{ data: snapshot.data.clone() }
}
fn (snapshot &TestSnapshot) buffer_anchor_range_to_anchor_range(range Range[TextAnchor]) ?Range[Anchor] {
	return Range[Anchor]{ start: Anchor{ token: range.start.token + 100 }, end: Anchor{ token: u64(int(range.end.token) + 100 + snapshot.data.get().visible_delta) } }
}
fn (_ &TestSnapshot) anchor_to_offset(anchor Anchor) int { return int(anchor.token) }
fn (_ &TestSnapshot) anchor_to_point(anchor Anchor) Point { return Point{ row: 0, column: int(anchor.token) } }
fn (_ &TestSnapshot) point_to_offset(point Point) int { return 1000 + point.column }
fn (snapshot &TestSnapshot) line_len(_ int) int { return snapshot.data.get().search.len }
fn (snapshot &TestSnapshot) text_for_points(range Range[Point]) string {
	assert range.start.column == 0 && range.end.column == snapshot.data.get().search.len
	return snapshot.data.get().search.clone()
}
@[markused]
fn (mut snapshot TestSnapshot) drop() { snapshot.data.drop() }

struct TestDisplay implements Drop {
mut:
	snapshots []MultiBufferSnapshot
	data arc.Arc[TestData]
}
fn display_for(data &arc.Arc[TestData]) DisplaySnapshot {
	return TestDisplay{ snapshots: [MultiBufferSnapshot(TestSnapshot{ data: data.clone() })], data: data.clone() }
}
fn (display &TestDisplay) buffer() &MultiBufferSnapshot { return &display.snapshots[0] }
fn (display &TestDisplay) combined_highlights(range Range[int], _ &SyntaxTheme) []Highlight {
	if display.data.get().no_highlights { return []Highlight{} }
	return [Highlight{ range: Range[int]{ start: 0, end: range.end - range.start }, style: HighlightStyle{ id: u64(range.start + 1000) } }]
}
@[markused]
fn (mut display TestDisplay) drop() {
	for display.snapshots.len > 0 { drop_owned(display.snapshots.pop()) }
	unsafe { display.snapshots.free() }
	display.data.drop()
}

struct TestWords { data arc.Arc[TestData] }
fn (words &TestWords) word_boundaries(_ &string) []Range[int] { return words.data.get().boundaries.clone() }

struct TestTimer implements Drop { mut: control arc.Arc[TestControl] }
fn (mut timer TestTimer) poll() bool { return timer.control.get().timer_ready.load() }
@[markused]
fn (mut timer TestTimer) drop() { timer.control.get().timer_drops.add(1); timer.control.drop() }

struct TestRequest implements Drop {
mut:
	control arc.Arc[TestControl]
	results []SymbolItems
}
fn (mut request TestRequest) poll() ?SymbolItems {
	if !request.control.get().request_ready.load() || request.results.len == 0 { return none }
	return request.results.pop()
}
@[markused]
fn (mut request TestRequest) drop() {
	request.control.get().request_drops.add(1)
	for request.results.len > 0 { drop_owned(request.results.pop()) }
	unsafe { request.results.free() }
	request.control.drop()
}

struct TestOutline implements Drop {
mut:
	control arc.Arc[TestControl]
	snapshots []BufferSnapshot
	syntax SyntaxTheme
	results []SymbolItems
}
fn (mut request TestOutline) poll() ?SymbolItems {
	if !request.control.get().background_ready.load() || request.results.len == 0 { return none }
	return request.results.pop()
}
@[markused]
fn (mut request TestOutline) drop() {
	request.control.get().background_drops.add(1)
	for request.results.len > 0 { drop_owned(request.results.pop()) }
	for request.snapshots.len > 0 { drop_owned(request.snapshots.pop()) }
	unsafe { request.results.free(); request.snapshots.free(); request.syntax.styles.free() }
	request.control.drop()
}

struct TestHost implements Drop {
	data arc.Arc[TestData]
	control arc.Arc[TestControl]
mut:
	batches []TaskBatch
}
fn (host &TestHost) lsp_data_enabled(_ u64) bool { return !host.data.get().lsp_off }
fn (host &TestHost) visible_buffers(_ u64) []u64 { return host.data.get().visible_buffers.clone() }
fn (host &TestHost) is_lsp_relevant(id u64) bool { return id !in host.data.get().irrelevant }
fn (host &TestHost) document_symbols_lsp_enabled(id u64) bool { return id !in host.data.get().disabled }
fn (host &TestHost) buffer_snapshot(_ &BufferIdentity) BufferSnapshot { return TestBuffer{ data: host.data.clone() } }
fn (_ &TestHost) syntax_theme() SyntaxTheme { return SyntaxTheme{ styles: {u64(1): HighlightStyle{ id: 9 }} } }
fn (mut host TestHost) spawn_outline(snapshot BufferSnapshot, syntax SyntaxTheme) OutlineRequest {
	return TestOutline{ control: host.control.clone(), snapshots: [snapshot], syntax: syntax, results: [host.data.get().symbols.clone()] }
}
fn (mut host TestHost) spawn_lsp_data_tasks(editor_id u64, kind LspDataKind, _ ?u64, batch TaskBatch) {
	assert editor_id == 10 && kind == .document_symbols
	host.batches << batch
}
fn (mut host TestHost) refresh_outline_symbols_at_cursor(editor_id u64) {
	assert editor_id == 10
	host.control.get().notify_count.add(1)
}
fn (host &TestHost) display_snapshot(_ u64) DisplaySnapshot { return display_for(&host.data) }
fn (host &TestHost) buffer_language(_ u64) ?Language { return host.data.get().language }
fn (_ &TestHost) highlight_ranges_from_text(text &string, language Language, _ &SyntaxTheme) []Highlight {
	return [Highlight{ range: Range[int]{ start: 0, end: text.len }, style: HighlightStyle{ id: 700 + language.id } }]
}
fn (host &TestHost) word_boundaries(_ &string) []Range[int] { return host.data.get().boundaries.clone() }
fn (mut host TestHost) start_timer(milliseconds u64) Timer {
	assert milliseconds == 50
	host.control.get().start_count.add(1)
	return TestTimer{ control: host.control.clone() }
}
fn (mut host TestHost) fetch_document_symbols(project &ProjectIdentity, buffer &BufferIdentity) !SymbolRequest {
	assert project.id == 20 && buffer.id > 0
	host.control.get().fetch_count.add(1)
	if host.control.get().fail_fetch.load() { return error('closed project update') }
	return TestRequest{ control: host.control.clone(), results: [host.data.get().symbols.clone()] }
}
@[markused]
fn (mut host TestHost) drop() {
	for host.batches.len > 0 { drop_owned(host.batches.pop()) }
	unsafe { host.batches.free() }
	host.data.drop(); host.control.drop()
}

struct EmptyOwner implements Drop {}
fn (mut owner EmptyOwner) drop() {}

struct Capture implements Copy { id u64 }
struct CountedOwner implements Drop {
mut:
	capture arc.Arc[Capture]
	drops arc.Atomic[int]
	text string
}
@[markused]
fn (mut owner CountedOwner) drop() {
	owner.drops.add(1)
	owner.capture.drop(); owner.drops.drop()
	unsafe { owner.text.free() }
}

fn basic_editor() Editor {
	mut editor := new_editor(10)
	editor.set_project(new_project(20, EmptyOwner{}))
	editor.add_buffer(new_buffer(1, EmptyOwner{}))
	return editor
}

fn item(text string, depth usize) SymbolItem[TextAnchor] {
	length := u64(text.len)
	return SymbolItem[TextAnchor]{
		text: text, depth: depth
		range: Range[TextAnchor]{ start: TextAnchor{ buffer_id: 1, token: 0 }, end: TextAnchor{ buffer_id: 1, token: 100 } }
		selection_range: Range[TextAnchor]{ start: TextAnchor{ buffer_id: 1, token: 0 }, end: TextAnchor{ buffer_id: 1, token: length } }
		source_range_for_text: Range[TextAnchor]{ start: TextAnchor{ buffer_id: 1, token: 0 }, end: TextAnchor{ buffer_id: 1, token: length } }
		highlight_ranges: [Highlight{ range: Range[int]{ start: 0, end: int(length) }, style: HighlightStyle{ id: 456 } }]
		name_ranges: [Range[int]{ start: 0, end: int(length) }]
	}
}

fn take_task(mut host TestHost) RefreshTask { return host.batches[0].tasks.pop_left() }

fn weak_alive[T](weak &arc.Weak[T]) bool {
	owner := weak.upgrade() or { return false }
	drop_owned(owner)
	return true
}

fn test_ancestor_filter_is_inclusive_and_updates_previous_even_when_removed() {
	mut editor := basic_editor()
	editor.set_symbols(1, SymbolItems{ items: [item('outer', 0), item('inner', 3), item('sibling', 1), item('child', 2)] })
	data := arc.new(TestData{})
	snapshot := MultiBufferSnapshot(TestSnapshot{ data: data.clone() })
	result := editor.lsp_symbols_at_cursor(Anchor{ token: 100 }, &snapshot) or { panic('missing chain') }
	assert result.buffer_id == 77
	assert result.items.len == 3
	assert result.items[0].text == 'outer' && result.items[1].text == 'inner' && result.items[2].text == 'child'
	assert result.items[0].range.end.token == 200
	assert result.items[0].highlight_ranges[0].style.id == 456 && result.items[0].name_ranges.len == 1
	assert editor.lsp_symbols_at_cursor(Anchor{ token: 101 }, &snapshot) or { panic('must return Some empty') }.items.len == 0
}

fn test_mapping_required_ranges_drops_symbol_but_optional_ranges_do_not() {
	mut editor := basic_editor()
	base := item('abc', 0)
	value := SymbolItem[TextAnchor]{ depth: base.depth, range: base.range, selection_range: base.selection_range, source_range_for_text: base.source_range_for_text,
		text: base.text.clone(), name_ranges: base.name_ranges.clone(), highlight_ranges: base.highlight_ranges.clone(),
		body_range: Range[TextAnchor]{ start: TextAnchor{ token: 999 }, end: TextAnchor{ token: 1000 } }, annotation_range: Range[TextAnchor]{ start: TextAnchor{ token: 4 }, end: TextAnchor{ token: 5 } } }
	editor.set_symbols(1, SymbolItems{ items: [value, item('abcde', 1)] })
	data := arc.new(TestData{ missing_anchors: [u64(999), 5] })
	snapshot := MultiBufferSnapshot(TestSnapshot{ data: data.clone() })
	result := editor.lsp_symbols_at_cursor(Anchor{ token: 50 }, &snapshot) or { panic('missing result') }
	assert result.items.len == 1 && result.items[0].body_range == none && result.items[0].annotation_range == none
}

fn test_empty_or_unavailable_symbol_sources() {
	mut editor := basic_editor()
	data := arc.new(TestData{})
	snapshot := MultiBufferSnapshot(TestSnapshot{ data: data.clone() })
	assert editor.lsp_symbols_at_cursor(Anchor{}, &snapshot) == none
	editor.set_symbols(1, SymbolItems{})
	assert editor.lsp_symbols_at_cursor(Anchor{}, &snapshot) == none
	missing := arc.new(TestData{ missing_cursor: true })
	snapshot_missing := MultiBufferSnapshot(TestSnapshot{ data: missing.clone() })
	mut host := TestHost{ data: data.clone(), control: new_control() }
	assert !editor.uses_lsp_document_symbols(Anchor{}, &snapshot_missing, &host)
	assert editor.uses_lsp_document_symbols(Anchor{}, &snapshot, &host)
	editor.remove_buffer(1)
	assert !editor.uses_lsp_document_symbols(Anchor{}, &snapshot, &host)
}

fn test_exact_visible_text_uses_combined_highlights() {
	data := arc.new(TestData{ source: 'λabc' })
	display := display_for(&data)
	words := TestWords{ data: data.clone() }
	value := item('λabc'.to_owned(), 0)
	result := highlights_from_buffer(&display, &value, &SyntaxTheme{}, &words) or { panic('missing highlights') }
	assert result.len == 1 && result[0].range.end == 5 && result[0].style.id == 1100
}

fn test_hidden_or_noncontiguous_exact_text_uses_syntax_chunks() {
	for delta in [0, -9, 1] {
		data := arc.new(TestData{ source: 'abcde', hidden: delta == 0, visible_delta: delta, chunks: [Chunk{ text: 'a', syntax_highlight_id: none }, Chunk{ text: 'bc', syntax_highlight_id: 99 }, Chunk{ text: 'de', syntax_highlight_id: 1 }] })
		display := display_for(&data)
		words := TestWords{ data: data.clone() }
		value := item('abcde'.to_owned(), 0)
		theme := SyntaxTheme{ styles: {u64(1): HighlightStyle{ id: 42 }} }
		result := highlights_from_buffer(&display, &value, &theme, &words) or { panic('missing syntax highlights') }
		assert result.len == 1 && result[0].range.start == 3 && result[0].range.end == 5 && result[0].style.id == 42
	}
}

fn test_verbatim_search_uses_whole_surrounding_lines() {
	data := arc.new(TestData{ source: 'generic<T>', search: 'prefix impl Trait for Type suffix' })
	display := display_for(&data)
	words := TestWords{ data: data.clone() }
	value := item('impl Trait for Type'.to_owned(), 0)
	result := highlights_from_buffer(&display, &value, &SyntaxTheme{}, &words) or { panic('missing verbatim match') }
	assert result.len == 1 && result[0].range.start == 0 && result[0].range.end == value.text.len && result[0].style.id == 2007
}

fn test_unicode_boundaries_preserve_byte_offsets_and_first_match() {
	data := arc.new(TestData{ source: 'other', search: 'λ<T> x λ', boundaries: [Range[int]{ start: 0, end: 2 }, Range[int]{ start: 2, end: 3 }, Range[int]{ start: 3, end: 4 }] })
	display := display_for(&data)
	words := TestWords{ data: data.clone() }
	value := item('λ x'.to_owned(), 0)
	result := highlights_from_buffer(&display, &value, &SyntaxTheme{}, &words) or { panic('missing segmented match') }
	assert result.len == 3
	assert result[0].range.start == 0 && result[0].range.end == 2 && result[0].style.id == 2000
	assert result[1].range.start == 2 && result[1].range.end == 3 && result[1].style.id == 2005
	assert result[2].range.start == 3 && result[2].range.end == 4 && result[2].style.id == 2006
}

fn test_highlight_absence_branches_return_none() {
	for data in [TestData{ source: 'abc', no_highlights: true }, TestData{ source: 'other', hidden: true }, TestData{ missing_buffer: true }, TestData{ source: 'other', search: 'unrelated' }] {
		owner := arc.new(data)
		display := display_for(&owner)
		words := TestWords{ data: owner.clone() }
		value := item('abc'.to_owned(), 0)
		assert highlights_from_buffer(&display, &value, &SyntaxTheme{}, &words) == none
		empty := item(''.to_owned(), 0)
		assert highlights_from_buffer(&display, &empty, &SyntaxTheme{}, &words) == none
	}
}

fn test_refresh_filters_unique_buffers_and_cleans_stale_cache_first() {
	mut editor := basic_editor()
	for id in [u64(2), 3, 4] { editor.add_buffer(new_buffer(id, EmptyOwner{})) }
	editor.set_symbols(2, SymbolItems{ items: [item('disabled', 0)] })
	editor.set_symbols(9, SymbolItems{ items: [item('removed', 0)] })
	data := arc.new(TestData{ visible_buffers: [u64(1), 1, 2, 3, 4], disabled: [u64(2)], irrelevant: [u64(3)] })
	control := new_control()
	mut host := TestHost{ data: data.clone(), control: control.clone() }
	editor.refresh_document_symbols(1, mut host)
	assert host.batches.len == 1 && host.batches[0].tasks.len == 1
	assert editor.symbols_for(2).items.len == 0 && editor.symbols_for(9).items.len == 0
	assert control.get().notify_count.load() == 1 && control.get().start_count.load() == 0
}

fn test_refresh_early_returns_and_empty_batch_cleanup() {
	mut editor := basic_editor()
	data := arc.new(TestData{ visible_buffers: []u64{} })
	control := new_control()
	mut host := TestHost{ data: data.clone(), control: control.clone() }
	editor.set_symbols(9, SymbolItems{ items: [item('stale', 0)] })
	editor.refresh_document_symbols(none, mut host)
	assert host.batches.len == 0 && control.get().notify_count.load() == 1
	editor.clear_project()
	editor.set_symbols(9, SymbolItems{ items: [item('retained', 0)] })
	editor.refresh_document_symbols(none, mut host)
	assert editor.symbols_for(9).items.len == 1
	mut disabled_host := TestHost{ data: arc.new(TestData{ lsp_off: true }), control: control.clone() }
	editor.set_project(new_project(20, EmptyOwner{}))
	editor.refresh_document_symbols(none, mut disabled_host)
	assert disabled_host.batches.len == 0 && editor.symbols_for(9).items.len == 1
}

fn test_refresh_awaits_both_operations_and_applies_before_outline_completion() {
	mut editor := basic_editor()
	data := arc.new(TestData{ source: 'name', symbols: SymbolItems{ items: [item('name', 0)] } })
	control := new_control()
	mut host := TestHost{ data: data.clone(), control: control.clone() }
	editor.refresh_document_symbols(none, mut host)
	mut outline := editor.buffer_outline_items(1, mut host)
	mut task := take_task(mut host)
	assert outline.poll(&editor) == none
	assert task.poll(mut host) == none
	assert control.get().start_count.load() == 1 && control.get().fetch_count.load() == 0
	control.get().timer_ready.store(true)
	assert task.poll(mut host) == none
	assert control.get().timer_drops.load() == 1 && control.get().fetch_count.load() == 1
	assert editor.projects[0].strong_count() == 1
	control.get().request_ready.store(true)
	update := task.poll(mut host) or { panic('missing update') }
	assert task.is_done() && outline.poll(&editor) == none
	assert apply_refresh(update, mut editor, mut host)
	assert editor.identity.strong_count() == 1
	assert control.get().request_drops.load() == 1 && control.get().notify_count.load() == 1
	result := outline.poll(&editor) or { panic('refresh completion not signalled') }
	assert editor.identity.strong_count() == 1
	assert result.items.len == 1 && result.items[0].highlight_ranges[0].style.id == 1100
	assert outline.is_done() && outline.poll(&editor) == none
}

fn test_refresh_language_fallback_and_no_language_retains_original() {
	for language in [?Language(Language{ id: 3 }), ?Language(none)] {
		mut editor := basic_editor()
		data := arc.new(TestData{ source: 'name', no_highlights: true, language: language, symbols: SymbolItems{ items: [item('name', 0)] } })
		control := new_control()
		control.get().timer_ready.store(true); control.get().request_ready.store(true)
		mut host := TestHost{ data: data.clone(), control: control.clone() }
		editor.refresh_document_symbols(none, mut host)
		mut task := take_task(mut host)
		update := task.poll(mut host) or { panic('missing update') }
		assert apply_refresh(update, mut editor, mut host)
		result := editor.symbols_for(1)
		assert result.items[0].highlight_ranges[0].style.id == if language == none { u64(456) } else { u64(703) }
	}
}

fn test_missing_buffers_and_background_outline_are_owned_pending_jobs() {
	mut editor := basic_editor()
	data := arc.new(TestData{ disabled: [u64(1)], symbols: SymbolItems{ items: [item('tree', 0)] } })
	control := new_control()
	mut host := TestHost{ data: data.clone(), control: control.clone() }
	mut absent := editor.buffer_outline_items(9, mut host)
	assert absent.poll(none) or { panic('ready expected') }.items.len == 0
	mut background := editor.buffer_outline_items(1, mut host)
	assert background.poll(none) == none
	drop_owned(editor)
	control.get().background_ready.store(true)
	result := background.poll(none) or { panic('background result missing') }
	assert result.items[0].text == 'tree' && control.get().background_drops.load() == 1
	assert background.is_done()
}

fn test_cancelled_refresh_releases_native_capture_and_notifies_waiters() {
	drops := arc.new_atomic(0)
	capture := arc.new(Capture{ id: 31 })
	weak := capture.downgrade()
	buffer := new_buffer(1, CountedOwner{ capture: capture, drops: drops.clone(), text: 'owned capture'.to_owned() })
	buffer_weak := buffer.downgrade()
	mut editor := new_editor(10)
	editor.add_buffer(buffer)
	editor.set_project(new_project(20, EmptyOwner{}))
	data := arc.new(TestData{})
	control := new_control()
	mut host := TestHost{ data: data.clone(), control: control.clone() }
	editor.refresh_document_symbols(none, mut host)
	mut outline := editor.buffer_outline_items(1, mut host)
	mut task := take_task(mut host)
	assert task.poll(mut host) == none
	editor.remove_buffer(1)
	assert weak_alive(&weak) && weak_alive(&buffer_weak) && drops.load() == 0
	drop_owned(task)
	assert control.get().timer_drops.load() == 1
	assert weak.upgrade() == none && buffer_weak.upgrade() == none && drops.load() == 1
	assert outline.poll(&editor) or { panic('cancelled refresh should finish') }.items.len == 0
}

fn test_weak_project_failure_and_editor_destruction_do_not_resurrect_owners() {
	mut editor := basic_editor()
	editor_weak := editor.weak_identity()
	data := arc.new(TestData{})
	control := new_control()
	mut host := TestHost{ data: data.clone(), control: control.clone() }
	editor.refresh_document_symbols(none, mut host)
	mut outline := editor.buffer_outline_items(1, mut host)
	mut task := take_task(mut host)
	editor.clear_project()
	control.get().timer_ready.store(true)
	assert task.poll(mut host) == none && task.is_done()
	assert control.get().fetch_count.load() == 0
	drop_owned(editor)
	assert editor_weak.upgrade() == none
	assert outline.poll(none) or { panic('closed editor should return ready empty') }.items.len == 0
}

fn test_request_failure_and_fetch_cancellation_release_the_request() {
	mut editor := basic_editor()
	control := new_control()
	control.get().timer_ready.store(true); control.get().fail_fetch.store(true)
	mut host := TestHost{ data: arc.new(TestData{}), control: control.clone() }
	editor.refresh_document_symbols(none, mut host)
	mut failed := take_task(mut host)
	assert failed.poll(mut host) == none && failed.is_done()
	control.get().fail_fetch.store(false)
	editor.refresh_document_symbols(none, mut host)
	mut pending := host.batches[1].tasks.pop()
	assert pending.poll(mut host) == none && !pending.is_done()
	drop_owned(pending)
	assert control.get().request_drops.load() == 1 && control.get().timer_drops.load() == 2
}
