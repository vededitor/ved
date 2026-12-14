// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/benchmarks/benches/display_map.rs.
module displaymapbench

import strings
import sync.arc

pub struct Point implements Copy {
pub:
	row u32
	column u32
}
pub struct OffsetRange implements Copy {
pub:
	start int
	end int
}
pub struct RowRange implements Copy {
pub:
	start u32
	end u32
}
pub struct RandomInput {
pub:
	text string
	offset int
}
pub struct DisplayStyle {
pub:
	font_family string = 'Courier'
	font_size f32 = 16
	line_height int = 1
	tab_size int = 1
	warning_diagnostics bool = true
}

// A snapshot lease retains the native UI2/editor object for all benchmark
// iterations and releases it exactly once when the final Arc leaves scope.
pub struct Snapshot implements Drop {
pub:
	id u64
	release fn (u64) = no_release
}
fn no_release(_ u64) {}
fn (mut snapshot Snapshot) drop() { snapshot.release(snapshot.id) }
pub struct TabInput {
pub:
	snapshot arc.Arc[Snapshot]
	fold_point Point
}

pub struct ChunkIterator implements Drop {
pub:
	id u64
	release fn (u64) = no_release
}
fn (mut iterator ChunkIterator) drop() { iterator.release(iterator.id) }

pub enum Operation { to_tab_point to_fold_point highlight_endpoints highlighted_chunks }
pub struct BenchmarkCase implements Drop {
pub:
	name string
	parameter string
	operation Operation
	snapshot arc.Arc[Snapshot]
	point Point
	rows RowRange
}
fn (mut benchmark BenchmarkCase) drop() {
	benchmark.snapshot.drop()
	unsafe { benchmark.name.free(); benchmark.parameter.free() }
}
pub struct BenchmarkGroup implements Drop {
pub:
	name string
	sample_size int
	measurement_seconds int
	cases []BenchmarkCase
}
fn (mut group BenchmarkGroup) drop() {
	for mut item in group.cases { item.drop() }
	unsafe { group.cases.free(); group.name.free() }
}

// Placeholders for existing sibling editor data structures and Criterion's
// harness. The host creates real UI2-backed snapshots; the workload generation,
// ranges, repeated operations and consumed byte counts stay in this module.
pub interface Ui2BenchmarkHost {
mut:
	build_test_context(seed u64, initialize_settings bool)
	random_input(seed u64, length int) RandomInput
	tab_map(input RandomInput, tab_size u32) TabInput
	fold_point_to_tab_point(snapshot &Snapshot, point Point) Point
	tab_point_to_fold_point(snapshot &Snapshot, point Point, bias_left bool) Point
	display_map(text string, style &DisplayStyle) arc.Arc[Snapshot]
	highlight_text(snapshot &Snapshot, ranges []OffsetRange, blue bool, apply_to_inlays bool)
	chunks(snapshot &Snapshot, rows RowRange, tree_sitter bool, diagnostics bool) arc.Arc[ChunkIterator]
	highlighted_chunks(snapshot &Snapshot, rows RowRange, tree_sitter bool, diagnostics bool) arc.Arc[ChunkIterator]
	next_chunk_text_length(iterator &ChunkIterator) ?u64
	black_box_iterator(iterator &ChunkIterator)
	black_box_count(value u64)
}

pub fn to_tab_point_benchmark(mut host Ui2BenchmarkHost) BenchmarkGroup {
	host.build_test_context(1, false)
	input := host.random_input(1, 1024)
	prepared := host.tab_map(input, 4)
	return BenchmarkGroup{name: 'To tab point'.to_owned(), cases: [BenchmarkCase{
		name: 'to_tab_point'.to_owned(), parameter: '1024'.to_owned(), operation: .to_tab_point,
		snapshot: prepared.snapshot.clone(), point: prepared.fold_point}]}
}

pub fn to_fold_point_benchmark(mut host Ui2BenchmarkHost) BenchmarkGroup {
	host.build_test_context(1, false)
	input := host.random_input(1, 1024)
	prepared := host.tab_map(input, 4)
	point := host.fold_point_to_tab_point(prepared.snapshot.get(), prepared.fold_point)
	return BenchmarkGroup{name: 'To fold point'.to_owned(), cases: [BenchmarkCase{
		name: 'to_fold_point'.to_owned(), parameter: '1024'.to_owned(), operation: .to_fold_point,
		// Retain an independent Arc before the borrowed preparation object
		// leaves scope; the native snapshot allocation remains shared.
		snapshot: prepared.snapshot.clone(), point: point}]}
}

pub struct HighlightInput {
pub:
	text string
	ranges []OffsetRange
}

// Byte offsets match Rust String::len and MultiBufferOffset even when the
// adapter's editor uses a different coordinate representation internally.
pub fn highlight_input(line_count int) HighlightInput {
	mut text := strings.new_builder(line_count * 96)
	mut ranges := []OffsetRange{cap: line_count * 4}
	for line in 0 .. line_count {
		text.write_string('fn item_${line:05}() { ')
		for index, word in ['alpha_highlight', 'beta_highlight', 'gamma_highlight', 'delta_highlight'] {
			if index > 0 { text.write_string(' + ') }
			start := text.len
			text.write_string(word)
			ranges << OffsetRange{start, text.len}
		}
		text.write_string('; }\n')
	}
	return HighlightInput{text.str(), ranges}
}

pub fn create_highlight_endpoints_benchmark(mut host Ui2BenchmarkHost) BenchmarkGroup {
	host.build_test_context(1, true)
	input := highlight_input(20_000)
	style := DisplayStyle{}
	snapshot := host.display_map(input.text, &style)
	host.highlight_text(snapshot.get(), input.ranges, true, false)
	return BenchmarkGroup{name: 'Create highlight endpoints'.to_owned(), sample_size: 10,
		measurement_seconds: 10, cases: [BenchmarkCase{
			name: 'text_highlights'.to_owned(), parameter: '100'.to_owned(), operation: .highlight_endpoints,
			snapshot: snapshot, rows: RowRange{400, 500}}]}
}

pub struct Corpus {
pub:
	name string
	line string
}

pub fn corpora() []Corpus {
	return [
		Corpus{'ascii', '    let chunks = snapshot.highlighted_chunks(rows.clone(), language_aware, style);'},
		Corpus{'unicode', 'の設定を変更する — émojis 🧑\u200d✈\ufe0f und Ümläute überall, здесь тоже текст'},
		Corpus{'sparse_invisibles', 'normal text here\u200band some more text that goes on for a while without issues'},
		Corpus{'dense_invisibles', 'a\u200bb\u00adc\u2060d\ufeffe\u200bf\u00adg\u2060h'},
	]
}

pub fn highlighted_chunks_benchmark(mut host Ui2BenchmarkHost) BenchmarkGroup {
	host.build_test_context(1, true)
	mut cases := []BenchmarkCase{}
	for corpus in corpora() {
		lines := []string{len: 500, init: corpus.line.clone()}
		text := lines.join('\n')
		style := DisplayStyle{}
		snapshot := host.display_map(text, &style)
		cases << BenchmarkCase{name: 'highlighted_chunks'.to_owned(), parameter: corpus.name.clone(),
			operation: .highlighted_chunks, snapshot: snapshot, rows: RowRange{0, 500}}
	}
	return BenchmarkGroup{name: 'Highlighted chunks'.to_owned(), cases: cases}
}

// Criterion repeatedly invokes the selected closure. This borrowed operation
// can be scheduled by a V benchmark harness without moving its snapshot.
pub fn (benchmark &BenchmarkCase) run_iteration(mut host Ui2BenchmarkHost) {
	match benchmark.operation {
		.to_tab_point { host.fold_point_to_tab_point(benchmark.snapshot.get(), benchmark.point) }
		.to_fold_point { host.tab_point_to_fold_point(benchmark.snapshot.get(), benchmark.point, true) }
		.highlight_endpoints {
			chunks := host.chunks(benchmark.snapshot.get(), benchmark.rows, false, false)
			// Black-box iterator creation without walking or materializing it.
			host.black_box_iterator(chunks.get())
		}
		.highlighted_chunks {
			chunks := host.highlighted_chunks(benchmark.snapshot.get(), benchmark.rows, false, false)
			mut total_len := u64(0)
			for {
				length := host.next_chunk_text_length(chunks.get()) or { break }
				total_len += length
			}
			host.black_box_count(total_len)
		}
	}
}
