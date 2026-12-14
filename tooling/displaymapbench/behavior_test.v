// vtest vflags: -ownership
module displaymapbench

import sync.arc

struct TestHost {
mut:
	contexts int
	tab_calls int
	fold_calls int
	texts []string
	highlights []OffsetRange
	total u64
	chunk_index int
	iterators_observed int
}
fn (mut host TestHost) build_test_context(seed u64, _ bool) { assert seed == 1; host.contexts++ }
fn (mut host TestHost) random_input(seed u64, length int) RandomInput {
	assert seed == 1 && length == 1024
	return RandomInput{'x'.repeat(length), 20}
}
fn (mut host TestHost) tab_map(input RandomInput, tab_size u32) TabInput {
	assert tab_size == 4 && input.offset == 20 && input.text.len == 1024
	return TabInput{arc.new(Snapshot{id: 1}), Point{2, 3}}
}
fn (mut host TestHost) fold_point_to_tab_point(_ &Snapshot, point Point) Point {
	host.tab_calls++
	return Point{point.row, point.column + 4}
}
fn (mut host TestHost) tab_point_to_fold_point(_ &Snapshot, point Point, bias_left bool) Point {
	assert bias_left
	host.fold_calls++
	return Point{point.row, point.column - 4}
}
fn (mut host TestHost) display_map(text string, style &DisplayStyle) arc.Arc[Snapshot] {
	assert style.font_family == 'Courier' && style.font_size == 16
	host.texts << text
	return arc.new(Snapshot{id: u64(host.texts.len)})
}
fn (mut host TestHost) highlight_text(_ &Snapshot, ranges []OffsetRange, blue bool, apply_to_inlays bool) {
	assert blue && !apply_to_inlays
	host.highlights = ranges
}
fn (mut host TestHost) chunks(_ &Snapshot, rows RowRange, tree_sitter bool, diagnostics bool) arc.Arc[ChunkIterator] {
	assert rows == RowRange{400, 500} && !tree_sitter && !diagnostics
	return arc.new(ChunkIterator{id: 1})
}
fn (mut host TestHost) highlighted_chunks(_ &Snapshot, rows RowRange, tree_sitter bool, diagnostics bool) arc.Arc[ChunkIterator] {
	assert rows == RowRange{0, 500} && !tree_sitter && !diagnostics
	host.chunk_index = 0
	return arc.new(ChunkIterator{id: 2})
}
fn (mut host TestHost) next_chunk_text_length(iterator &ChunkIterator) ?u64 {
	assert iterator.id == 2
	if host.chunk_index >= 2 { return none }
	length := if host.chunk_index == 0 { u64('é'.len) } else { u64('中'.len) }
	host.chunk_index++
	return length
}
fn (mut host TestHost) black_box_iterator(iterator &ChunkIterator) { assert iterator.id == 1; host.iterators_observed++ }
fn (mut host TestHost) black_box_count(value u64) { host.total = value }

fn test_tab_and_fold_benchmark_operations_reuse_snapshots() {
	mut host := TestHost{}
	tab := to_tab_point_benchmark(mut host)
	tab.cases[0].run_iteration(mut host)
	tab.cases[0].run_iteration(mut host)
	fold := to_fold_point_benchmark(mut host)
	assert fold.cases[0].point == Point{2, 7}
	fold.cases[0].run_iteration(mut host)
	assert host.tab_calls == 3 && host.fold_calls == 1 && host.contexts == 2
}

fn test_highlight_workload_exact_ranges_and_measurement_settings() {
	mut host := TestHost{}
	group := create_highlight_endpoints_benchmark(mut host)
	assert group.sample_size == 10 && group.measurement_seconds == 10
	assert host.highlights.len == 80_000
	first := host.highlights[0]
	assert host.texts[0][first.start..first.end] == 'alpha_highlight'
	last := host.highlights.last()
	assert host.texts[0][last.start..last.end] == 'delta_highlight'
	assert host.texts[0].starts_with('fn item_00000() { ')
	assert host.texts[0].contains('fn item_19999() { ')
	group.cases[0].run_iteration(mut host)
	assert host.iterators_observed == 1 && host.chunk_index == 0
}

fn test_four_corpora_and_utf8_byte_count() {
	mut host := TestHost{}
	group := highlighted_chunks_benchmark(mut host)
	assert group.cases.len == 4 && host.texts.len == 4
	for i in 0 .. group.cases.len {
		assert host.texts[i].count('\n') == 499
		group.cases[i].run_iteration(mut host)
		assert host.total == 5
	}
	assert host.texts[1].contains('🧑\u200d✈\ufe0f')
	assert host.texts[2].contains('\u200b')
	assert host.texts[3].contains('\ufeff')
}
