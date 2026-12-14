// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/streaming_diff/benches/streaming_diff.rs at 1ee5d079.
module streamingdiffbench

import modules.text.streamingdiff
import sync.arc

pub const seed = u64(0x5eed5eed)
pub const chunk_size = 512

// The immutable owner moves the existing allocation without copying it. Public
// accessors return scalar lengths or owned copies, never an unanchored reference.
@[heap]
pub struct Text implements IClone, Drop {
	value string
mut:
	disposed bool
}
pub fn text(value string) arc.Arc[Text] { return arc.new(Text{value: value}) }
pub fn (value &Text) len() int { return value.value.len }
pub fn (value &Text) copy_text() string { return value.value.clone() }
@[markused]
pub fn (mut value Text) drop() {
	if value.disposed { return }; value.disposed = true
	unsafe { value.value.free() }
}

pub struct EditFixture implements IClone {
pub:
	name string
	old_text arc.Arc[Text]
	new_text arc.Arc[Text]
}
pub fn (fixture &EditFixture) clone() EditFixture {
	return EditFixture{name: fixture.name.clone(), old_text: text(fixture.old_text.get().value.clone()), new_text: text(fixture.new_text.get().value.clone())}
}

pub enum PatternKind { localized_rewrite many_small_changes insert_helper_blocks }
pub struct EditPattern implements Copy {
pub:
	kind PatternKind
	start_line int
	line_count int
	every_nth_line int
}

// The selected Rust source uses rand::rngs::StdRng. Its exact version-dependent
// generator and uniform-range algorithm are injected, never replaced silently.
pub interface SeededRng {
mut:
	seed_from_u64(seed u64)
	random_range(start int, end int) int
}

// A Criterion adapter implements sample collection and optimization barriers.
// setup work remains outside begin_timed/end_timed, with SmallInput batching.
pub interface Criterion {
mut:
	begin_group(name &string, sample_size int)
	throughput(bytes u64)
	begin_case(name &string, old_text_bytes int, batch_size &string)
	iterations() int
	begin_timed()
	end_timed()
	black_box_operations(operations &[]streamingdiff.CharOperation)
	black_box_count(count int)
	end_case()
	finish_group()
}

pub fn streaming_diff_push_new(mut criterion Criterion, mut rng SeededRng) {
	inputs := fixtures(mut rng)
	benchmark_push_new(&inputs, mut criterion)
	drop_owned(inputs)
}

pub fn benchmark_push_new(inputs &[]EditFixture, mut criterion Criterion) {
	group := 'streaming_diff_push_new'
	batch := 'SmallInput'
	criterion.begin_group(&group, 10)
	for fixture in inputs {
		criterion.throughput(u64(fixture.new_text.get().value.len))
		criterion.begin_case(&fixture.name, fixture.old_text.get().value.len, &batch)
		for _ in 0 .. criterion.iterations() {
			mut diff := streamingdiff.new_diff(fixture.old_text.get().value.clone())
			criterion.begin_timed()
			mut operation_count := 0
			chunks := chunk_text(&fixture.new_text, chunk_size)
			for index in 0 .. chunks.len() {
				mut chunk := chunks.at(index)
				operations := chunk.push_new(mut diff)
				criterion.black_box_operations(&operations)
				operation_count += operations.len
				drop_owned(operations)
				chunk.drop()
			}
			drop_owned(chunks)
			criterion.black_box_count(operation_count)
			drop_owned(diff)
			criterion.end_timed()
		}
		criterion.end_case()
	}
	criterion.finish_group()
}

pub fn streaming_diff_finish(mut criterion Criterion, mut rng SeededRng) {
	inputs := fixtures(mut rng)
	benchmark_finish(&inputs, mut criterion)
	drop_owned(inputs)
}

pub fn benchmark_finish(inputs &[]EditFixture, mut criterion Criterion) {
	group := 'streaming_diff_finish'
	batch := 'SmallInput'
	criterion.begin_group(&group, 10)
	for fixture in inputs {
		criterion.throughput(u64(fixture.new_text.get().value.len))
		criterion.begin_case(&fixture.name, fixture.old_text.get().value.len, &batch)
		for _ in 0 .. criterion.iterations() {
			mut diff := streamingdiff.new_diff(fixture.old_text.get().value.clone())
			chunks := chunk_text(&fixture.new_text, chunk_size)
			for index in 0 .. chunks.len() {
				mut chunk := chunks.at(index)
				operations := chunk.push_new(mut diff)
				criterion.black_box_operations(&operations)
				drop_owned(operations)
				chunk.drop()
			}
			drop_owned(chunks)
			criterion.begin_timed()
			operations := diff.finish()
			criterion.black_box_operations(&operations)
			drop_owned(operations)
			criterion.end_timed()
		}
		criterion.end_case()
	}
	criterion.finish_group()
}

pub fn fixtures(mut rng SeededRng) []EditFixture {
	// Keep fixtures modest because `StreamingDiff` is intentionally stressed here and
	// can become very slow on tens of kilobytes of replacement text. These sizes still
	// represent realistic `edit_file` old/new text blocks and are large enough to cross
	// frame-budget-sized CPU work.
	return [
		make_fixture('tiny_function_rewrite', 2, EditPattern{kind: .localized_rewrite, start_line: 12, line_count: 6}, seed, mut rng),
		make_fixture('small_function_rewrite', 5, EditPattern{kind: .localized_rewrite, start_line: 22, line_count: 12}, seed + 1, mut rng),
		make_fixture('medium_many_small_changes', 8, EditPattern{kind: .many_small_changes, every_nth_line: 7}, seed + 2, mut rng),
		make_fixture('medium_insertions', 8, EditPattern{kind: .insert_helper_blocks, every_nth_line: 9}, seed + 3, mut rng),
	]
}

pub fn make_fixture(name string, function_count int, pattern EditPattern, fixture_seed u64, mut rng SeededRng) EditFixture {
	rng.seed_from_u64(fixture_seed)
	mut lines := random_rust_module(mut rng, function_count)
	old_text := lines.clone().join('\n')
	match pattern.kind {
		.localized_rewrite { rewrite_local_block(mut lines, pattern.start_line, pattern.line_count, mut rng) }
		.many_small_changes { rewrite_many_small_lines(mut lines, pattern.every_nth_line, mut rng) }
		.insert_helper_blocks { insert_helper_blocks(mut lines, pattern.every_nth_line, mut rng) }
	}
	return EditFixture{name: name, old_text: text(old_text), new_text: text(lines.join('\n'))}
}

pub fn random_rust_module(mut rng SeededRng, function_count int) []string {
	assert function_count >= 0
	mut lines := [
		'use anyhow::{Context as _, Result};',
		'use collections::HashMap;',
		'',
		'#[derive(Clone, Debug)]',
		'pub struct WorkspaceSnapshot {',
		'    buffers: HashMap<String, usize>,',
		'    version: usize,',
		'}',
		'',
		'impl WorkspaceSnapshot {',
	]
	for function_index in 0 .. function_count {
		function_name := identifier(mut rng, function_index)
		argument_name := identifier(mut rng, function_index + 1000)
		local_name := identifier(mut rng, function_index + 2000)
		branch_name := identifier(mut rng, function_index + 3000)
		multiplier := rng.random_range(2, 17)
		offset := rng.random_range(1, 128)
		lines << [
			'    pub fn ${function_name}(&mut self, ${argument_name}: usize) -> Result<usize> {',
			'        let mut ${local_name} = ${argument_name}.saturating_mul(${multiplier});',
			'        if ${local_name} % 2 == 0 {',
			'            ${local_name} = ${local_name}.saturating_add(self.version + ${offset});',
			'        } else {',
			'            ${local_name} = ${local_name}.saturating_sub(${offset});',
			'        }',
			'        let ${branch_name} = self.buffers.len().saturating_add(${local_name});',
			'        self.version = self.version.saturating_add(${branch_name});',
			'        Ok(${branch_name})',
			'    }',
			'',
		]
	}
	lines << '}'
	lines << ''
	lines << 'pub fn normalize_path(path: &str) -> String {'
	lines << "    path.replace('\\\\', \"/\")"
	lines << '}'
	return lines
}

pub fn rewrite_local_block(mut lines []string, start_line int, line_count int, mut rng SeededRng) {
	assert start_line >= 0 && start_line <= lines.len && line_count >= 0
	end_line := if start_line + line_count < lines.len { start_line + line_count } else { lines.len }
	for line_index in start_line .. end_line {
		relative_index := line_index - start_line
		suffix := identifier(mut rng, relative_index + 10000)
		if lines[line_index].contains('saturating_add') {
			lines[line_index] = '        let ${suffix} = self.version.checked_add(${relative_index}).context("version overflow")?;'
		} else if lines[line_index].contains('saturating_sub') {
			lines[line_index] = '            ${suffix}.saturating_sub(${rng.random_range(8, 256)});'
		} else if lines[line_index].trim_space().len == 0 {
			lines[line_index] = '        tracing::trace!(target: "agent_bench", value = ${relative_index});'
		} else {
			lines[line_index] = '${lines[line_index]} // updated ${suffix}'
		}
	}
}

pub fn rewrite_many_small_lines(mut lines []string, every_nth_line int, mut rng SeededRng) {
	assert every_nth_line > 0
	for line_index in 0 .. lines.len {
		if line_index % every_nth_line != 0 || lines[line_index].trim_space().len == 0 { continue }
		if lines[line_index].contains('let mut') {
			lines[line_index] = lines[line_index].replace('let mut', 'let mut updated')
		} else if lines[line_index].contains('Ok(') {
			lines[line_index] = lines[line_index].replace('Ok(', 'Ok(black_box_value(')
		} else if lines[line_index].ends_with('{') {
			lines[line_index] = '${lines[line_index]} // scenario ${identifier(mut rng, line_index)}'
		} else {
			lines[line_index] = '${lines[line_index]} // touched ${identifier(mut rng, line_index)}'
		}
	}
}

pub fn insert_helper_blocks(mut lines []string, every_nth_line int, mut rng SeededRng) {
	assert every_nth_line > 0
	mut line_index := every_nth_line
	for line_index < lines.len {
		if lines[line_index].trim_space() == '}' {
			helper_name := identifier(mut rng, line_index + 20000)
			lines.insert(line_index, [
				'        let ${helper_name} = self.buffers.len();',
				'        tracing::trace!(target: "agent_bench", ${helper_name});',
			])
			line_index += 2
		}
		line_index += every_nth_line
	}
}

const words = ['buffer', 'workspace', 'snapshot', 'version', 'project', 'entry', 'path',
	'cursor', 'anchor', 'edit', 'thread', 'message', 'context', 'store', 'diff', 'range',
	'token', 'parser', 'semantic', 'format', 'completion', 'diagnostic', 'terminal', 'channel']

pub fn identifier(mut rng SeededRng, salt int) string {
	assert salt >= 0
	first := words[(rng.random_range(0, words.len) + salt) % words.len]
	second := words[(rng.random_range(0, words.len) + salt / 3) % words.len]
	return '${first}_${second}_${salt}'
}

pub struct Span implements Copy { pub: start int end int }
// Each slice owns an Arc so that moving or dropping the parent cannot invalidate
// its bytes. The private scoped borrow in push_new never escapes this owner.
pub struct TextChunk implements Drop {
mut:
	text arc.Arc[Text]
	view string
	disposed bool
}
@[markused]
pub fn (mut chunk TextChunk) drop() {
	if chunk.disposed { return }; chunk.disposed = true
	chunk.text.drop()
}
pub fn (chunk &TextChunk) len() int { assert !chunk.disposed; return chunk.view.len }
pub fn (chunk &TextChunk) copy_text() string {
	assert !chunk.disposed
	return chunk.view.clone()
}
fn (chunk &TextChunk) push_new(mut diff streamingdiff.StreamingDiff) []streamingdiff.CharOperation {
	assert !chunk.disposed
	return diff.push_new(&chunk.view)
}
pub struct TextChunks implements Drop {
mut:
	text arc.Arc[Text]
	spans []Span
	disposed bool
}
@[markused]
pub fn (mut chunks TextChunks) drop() {
	if chunks.disposed { return }; chunks.disposed = true
	chunks.text.drop()
	unsafe { chunks.spans.free() }
}
pub fn (chunks &TextChunks) len() int { assert !chunks.disposed; return chunks.spans.len }
pub fn (chunks &TextChunks) at(index int) TextChunk {
	assert !chunks.disposed
	span := chunks.spans[index]
	original := chunks.text.get()
	// The string header is private and non-owning. The retained Arc keeps its
	// backing bytes alive; TextChunk.drop releases only the Arc, never this header.
	return TextChunk{
		text: chunks.text.clone()
		view: unsafe { tos(original.value.str + span.start, span.end - span.start) }
	}
}
pub fn chunk_text(text &arc.Arc[Text], max_chunk_size int) TextChunks {
	assert max_chunk_size > 0
	original := text.get()
	mut spans := []Span{}
	mut start := 0
	for start < original.value.len {
		mut end := if start + max_chunk_size < original.value.len { start + max_chunk_size } else { original.value.len }
		for end < original.value.len && (original.value[end] & 0xc0) == 0x80 { end++ }
		spans << Span{start: start, end: end}
		start = end
	}
	return TextChunks{text: text.clone(), spans: spans}
}
