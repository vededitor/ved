// vtest vflags: -ownership
module streamingdiffbench

import modules.text.streamingdiff

// This deterministic test adapter returns the lower bound. It is deliberately
// not advertised as an implementation of Rust StdRng.
struct TestRng {
mut:
	seeds []u64
	ranges []Span
}
fn (mut rng TestRng) seed_from_u64(value u64) { rng.seeds << value }
fn (mut rng TestRng) random_range(start int, end int) int {
	assert start < end
	rng.ranges << Span{start: start, end: end}
	return start
}

fn test_generated_rust_module_keeps_exact_template_and_rng_ranges() {
	mut rng := TestRng{}
	lines := random_rust_module(mut rng, 1)
	assert lines.len == 27
	assert lines[0] == 'use anyhow::{Context as _, Result};'
	assert lines[4] == 'pub struct WorkspaceSnapshot {'
	assert lines[10] == '    pub fn buffer_buffer_0(&mut self, token_diagnostic_1000: usize) -> Result<usize> {'
	assert lines[11] == '        let mut anchor_semantic_2000 = token_diagnostic_1000.saturating_mul(2);'
	assert lines[13] == '            anchor_semantic_2000 = anchor_semantic_2000.saturating_add(self.version + 1);'
	assert lines[17] == '        let buffer_token_3000 = self.buffers.len().saturating_add(anchor_semantic_2000);'
	assert lines[25] == "    path.replace('\\\\', \"/\")"
	assert lines[26] == '}'
	assert rng.ranges.len == 10
	assert rng.ranges[0] == Span{start: 0, end: 24}
	assert rng.ranges[8] == Span{start: 2, end: 17}
	assert rng.ranges[9] == Span{start: 1, end: 128}
	assert identifier(mut rng, 3) == 'version_workspace_3'
}

fn test_local_rewrite_all_branches_clamps_end_and_preserves_old_text() {
	mut rng := TestRng{}
	mut lines := ['left', 'a.saturating_add(3)', 'a.saturating_sub(4)', '  ', 'other']
	rewrite_local_block(mut lines, 1, 20, mut rng)
	assert lines[0] == 'left'
	assert lines[1] == '        let token_diagnostic_10000 = self.version.checked_add(0).context("version overflow")?;'
	assert lines[2] == '            parser_diagnostic_10001.saturating_sub(8);'
	assert lines[3] == '        tracing::trace!(target: "agent_bench", value = 2);'
	assert lines[4] == 'other // updated format_terminal_10003'
	assert rng.ranges[4] == Span{start: 8, end: 256}
	fixture := make_fixture('small', 1, EditPattern{kind: .localized_rewrite, start_line: 11, line_count: 1}, 9, mut rng)
	assert fixture.old_text.get().value.contains('let mut anchor_semantic_2000')
	assert !fixture.old_text.get().value.contains('// updated')
	assert fixture.new_text.get().value.contains('// updated')
	assert rng.seeds == [u64(9)]
}

fn test_small_changes_and_helper_insertions_keep_source_rewrite_rules() {
	mut rng := TestRng{}
	mut lines := ['let mut name = 1;', 'Ok(value)', 'if ready {', 'unchanged', '   ']
	rewrite_many_small_lines(mut lines, 1, mut rng)
	assert lines[0] == 'let mut updated name = 1;'
	assert lines[1] == 'Ok(black_box_value(value)'
	assert lines[2] == 'if ready { // scenario snapshot_buffer_2'
	assert lines[3] == 'unchanged // touched version_workspace_3'
	assert lines[4] == '   '
	mut helpers := ['head', '}', 'middle', '}', 'end']
	insert_helper_blocks(mut helpers, 1, mut rng)
	assert helpers.len == 9
	assert helpers[1].starts_with('        let ')
	assert helpers[2].contains('tracing::trace!(target: "agent_bench",')
	assert helpers[3] == '}' && helpers[7] == '}'
	assert helpers[8] == 'end'
}

fn test_fixture_names_sizes_patterns_and_seed_schedule() {
	mut rng := TestRng{}
	items := fixtures(mut rng)
	assert items.len == 4
	assert items[0].name == 'tiny_function_rewrite'
	assert items[1].name == 'small_function_rewrite'
	assert items[2].name == 'medium_many_small_changes'
	assert items[3].name == 'medium_insertions'
	assert items[0].old_text.get().value.count('pub fn') == 3
	assert items[1].old_text.get().value.count('pub fn') == 6
	assert items[2].old_text.get().value.count('pub fn') == 9
	assert items[3].old_text.get().value.count('pub fn') == 9
	assert items[0].old_text.get().value != items[0].new_text.get().value
	assert items[2].new_text.get().value.contains('touched')
	assert items[3].new_text.get().value.len >= items[3].old_text.get().value.len
	assert rng.seeds == [seed, seed + 1, seed + 2, seed + 3]
}

fn test_chunks_retain_text_and_extend_to_utf8_boundaries() {
	sample := text('aα🙂z'.to_owned())
	chunks := chunk_text(&sample, 2)
	assert chunks.len() == 3
	assert chunks.at(0).copy_text() == 'aα'
	assert chunks.at(1).copy_text() == '🙂'
	assert chunks.at(2).copy_text() == 'z'
	assert sample.get().value == 'aα🙂z'
	whole := chunk_text(&sample, 100)
	assert whole.len() == 1 && whole.at(0).copy_text() == sample.get().value
	empty := text('')
	assert chunk_text(&empty, 2).len() == 0
	boundary := text('a'.repeat(511) + '🙂' + 'z')
	wide := chunk_text(&boundary, chunk_size)
	assert wide.at(0).len() == 515
	assert wide.at(1).copy_text() == 'z'
}

fn test_chunk_owner_retains_and_then_releases_original_bytes() {
	mut owner := text('kept bytes'.to_owned())
	mut weak := owner.downgrade()
	mut chunks := chunk_text(&owner, 4)
	assert owner.strong_count() == 2
	mut chunk := chunks.at(0)
	assert owner.strong_count() == 3
	owner.drop()
	chunks.drop()
	assert chunk.copy_text() == 'kept'
	mut retained := weak.upgrade() or { panic('chunk must retain source bytes') }
	assert retained.strong_count() == 2
	retained.drop()
	chunk.drop()
	assert weak.upgrade() == none
	weak.drop()
}

struct TestCriterion {
mut:
	iteration_count int
	in_timed bool
	groups []string
	samples []int
	names []string
	old_sizes []int
	throughputs []u64
	observations []bool
	counts []int
	finished int
	ended_cases int
	timed_starts int
	timed_ends int
}
fn (mut criterion TestCriterion) begin_group(name &string, sample_size int) { criterion.groups << name.clone(); criterion.samples << sample_size }
fn (mut criterion TestCriterion) throughput(bytes u64) { criterion.throughputs << bytes }
fn (mut criterion TestCriterion) begin_case(name &string, old_size int, batch &string) {
	assert *batch == 'SmallInput'
	criterion.names << name.clone(); criterion.old_sizes << old_size
}
fn (mut criterion TestCriterion) iterations() int { return criterion.iteration_count }
fn (mut criterion TestCriterion) begin_timed() { assert !criterion.in_timed; criterion.in_timed = true; criterion.timed_starts++ }
fn (mut criterion TestCriterion) end_timed() { assert criterion.in_timed; criterion.in_timed = false; criterion.timed_ends++ }
fn (mut criterion TestCriterion) black_box_operations(operations &[]streamingdiff.CharOperation) { criterion.observations << criterion.in_timed }
fn (mut criterion TestCriterion) black_box_count(count int) { assert criterion.in_timed; criterion.counts << count }
fn (mut criterion TestCriterion) end_case() { criterion.ended_cases++ }
fn (mut criterion TestCriterion) finish_group() { criterion.finished++ }

fn test_benchmarks_keep_setup_outside_timing_and_use_real_diff() {
	items := [EditFixture{name: 'utf8', old_text: text('a'), new_text: text('α'.repeat(300))}]
	mut push := TestCriterion{iteration_count: 2}
	benchmark_push_new(&items, mut push)
	assert push.groups == ['streaming_diff_push_new'] && push.samples == [10]
	assert push.names == ['utf8'] && push.old_sizes == [1]
	assert push.throughputs == [u64(600)]
	assert push.observations == [true, true, true, true]
	assert push.counts.len == 2 && push.finished == 1 && push.ended_cases == 1
	assert push.timed_starts == 2 && push.timed_ends == 2
	mut finish := TestCriterion{iteration_count: 2}
	benchmark_finish(&items, mut finish)
	assert finish.groups == ['streaming_diff_finish']
	assert finish.observations == [false, false, true, false, false, true]
	assert finish.counts.len == 0 && finish.timed_starts == 2 && finish.timed_ends == 2
}

fn test_original_entry_points_register_all_four_cases() {
	mut rng := TestRng{}
	mut criterion := TestCriterion{}
	streaming_diff_push_new(mut criterion, mut rng)
	streaming_diff_finish(mut criterion, mut rng)
	assert criterion.groups == ['streaming_diff_push_new', 'streaming_diff_finish']
	assert criterion.finished == 2 && criterion.names.len == 8
	assert rng.seeds.len == 8
}
