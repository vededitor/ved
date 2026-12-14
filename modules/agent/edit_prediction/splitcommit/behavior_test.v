module splitcommit

import math

// These fixtures supply controlled sibling results, not production parser,
// diff, RNG or filesystem implementations. The native context really owns all
// snapshots and closes its readers/RNG handles before its final Arc is dropped.
struct FixtureState {
mut:
	patches           map[string]Patch
	pairs             map[u64]PatchPair
	extractions       [][]u64
	extracted_headers []string
	ranges            []u64
	range_index       int
	booleans          []bool
	boolean_index     int
	probabilities     []f64
	seeds             []u64
	seed_present      []bool
	closed_rng        int
	opened_rng        int
	closed_reader     int
	inputs            []string
	input_index       int
	opened_paths      []string
	encoded           []ExampleSpec
	pretty            []bool
	output            string
	output_path       string
	stderr_text       string
	flushes           int
	entropy_calls     int
	tokens            map[string][]string
	token_ops         []DiffOp
	char_ops          []DiffOp
	fail_open         bool
	fail_read         bool
	fail_decode       bool
	fail_encode       bool
	fail_write        bool
	fail_flush        bool
	fail_generate     bool
	fail_extract      bool
	bad_range         bool
	duplicate_json    bool
}

fn release_fixture(handle u64) {
	mut state := unsafe { &FixtureState(voidptr(handle)) }
	unsafe {
		state.patches.free()
		state.pairs.free()
		state.extractions.free()
		state.extracted_headers.free()
		state.ranges.free()
		state.booleans.free()
		state.probabilities.free()
		state.seeds.free()
		state.seed_present.free()
		state.inputs.free()
		state.opened_paths.free()
		state.encoded.free()
		state.pretty.free()
		state.output.free()
		state.output_path.free()
		state.stderr_text.free()
		state.tokens.free()
		state.token_ops.free()
		state.char_ops.free()
		free(state)
	}
}

fn fixture_parse(native &NativeState, text &string) !Patch {
	state := unsafe { &FixtureState(voidptr(native.handle)) }
	if text.len == 0 { return Patch{} }
	if *text !in state.patches { return error('unregistered fixture patch: ${*text}') }
	return state.patches[*text].clone()
}

fn fixture_render(native &NativeState, patch &Patch) !string {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	mut text := patch.header.clone()
	for hunk in patch.hunks {
		text += '--- a/${hunk.filename}\n+++ b/${hunk.filename}\n@@ -${hunk.old_start},${hunk.old_count} +${hunk.new_start},${hunk.new_count} @@\n'
		for line in hunk.lines {
			prefix := match line.kind {
				.addition { '+' }
				.deletion { '-' }
				.context { ' ' }
				.garbage { '' }
			}
			text += prefix + line.text + '\n'
		}
	}
	state.patches[text.clone()] = patch.clone()
	return text
}

fn fixture_extract(native &NativeState, patch &Patch, selected &[]u64) !PatchPair {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	state.extractions << selected.clone()
	state.extracted_headers << patch.header.clone()
	if state.fail_extract { return error('fixture extraction failure') }
	key := u64(selected.len)
	if key !in state.pairs { return error('fixture does not define this split') }
	return state.pairs[key].clone()
}

fn fixture_locations(_ &NativeState, patch &Patch) ![]EditLocation {
	mut locations := []EditLocation{}
	for hi, hunk in patch.hunks {
		mut old_line := u64(hunk.old_start)
		mut new_line := u64(hunk.new_start)
		for li, line in hunk.lines {
			if line.kind in [.addition, .deletion] {
				locations << EditLocation{
					filename:               hunk.filename.clone()
					source_line_number:     old_line
					target_line_number:     new_line
					patch_line:             line.clone()
					hunk_index:             hi
					line_index_within_hunk: li
				}
			}
			if line.kind in [.context, .deletion] { old_line++ }
			if line.kind in [.context, .addition] { new_line++ }
		}
	}
	return locations
}

fn fixture_locate(native &NativeState, patch &Patch, index i64) !OptionalLocation {
	locations := fixture_locations(native, patch)!
	offset := if index < 0 { i64(locations.len) + index } else { index }
	if offset < 0 || offset >= locations.len { return OptionalLocation{} }
	return OptionalLocation{ present: true, value: locations[int(offset)].clone() }
}

fn fixture_tokenize(native &NativeState, text &string) ![]string {
	state := unsafe { &FixtureState(voidptr(native.handle)) }
	if *text in state.tokens { return state.tokens[*text].clone() }
	if text.len == 0 { return []string{} }
	return [text.clone()]
}

fn fixture_token_diff(native &NativeState, first &[]string, second &[]string) ![]DiffOp {
	state := unsafe { &FixtureState(voidptr(native.handle)) }
	if state.token_ops.len > 0 { return state.token_ops.clone() }
	return [DiffOp{
		tag:     if first.len == 0 {
			.insert
		} else if second.len == 0 {
			.delete
		} else {
			.replace
		}
		old_end: first.len
		new_end: second.len
	}]
}

fn fixture_char_diff(native &NativeState, _ &string, _ &string) ![]DiffOp {
	state := unsafe { &FixtureState(voidptr(native.handle)) }
	return state.char_ops.clone()
}

fn fixture_rng(native &NativeState, seed ?u64) !u64 {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	state.seeds << seed or { u64(0) }
	state.seed_present << seed != none
	if state.fail_generate { return error('fixture generation failure') }
	state.opened_rng++
	return u64(state.opened_rng)
}

fn fixture_close_rng(native &NativeState, _ u64) {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	state.closed_rng++
}

fn fixture_range(native &NativeState, _ u64, low u64, high u64) !u64 {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	if state.bad_range { return high + 1 }
	if state.range_index >= state.ranges.len { return low }
	value := state.ranges[state.range_index]
	state.range_index++
	return value
}

fn fixture_bool(native &NativeState, _ u64, probability f64) !bool {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	state.probabilities << probability
	if state.boolean_index >= state.booleans.len { return probability > 0.5 }
	value := state.booleans[state.boolean_index]
	state.boolean_index++
	return value
}

fn fixture_shuffle(_ &NativeState, _ u64, values &[]u64) ![]u64 { return values.clone() }

fn fixture_entropy(native &NativeState) !u64 {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	state.entropy_calls++
	return 17
}

fn fixture_open(native &NativeState, path &string) !u64 {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	if state.fail_open { return error('fixture open failure') }
	state.opened_paths << path.clone()
	state.input_index = 0
	return u64(state.opened_paths.len)
}

fn fixture_line(native &NativeState, _ u64) !ReadLine {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	if state.fail_read { return error('fixture read failure') }
	if state.input_index >= state.inputs.len { return ReadLine{ done: true } }
	line := state.inputs[state.input_index].clone()
	state.input_index++
	return ReadLine{ text: line }
}

fn fixture_close_reader(native &NativeState, _ u64) {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	state.closed_reader++
}

fn fixture_decode(native &NativeState, text &string) !AnnotatedCommit {
	state := unsafe { &FixtureState(voidptr(native.handle)) }
	if state.fail_decode { return error('fixture decode failure') }
	return AnnotatedCommit{ repo_url: 'https://host/repository///'.to_owned(), commit_sha: '0123456789abcdef'.to_owned(), reordered_commit: text.clone() }
}

fn fixture_encode(native &NativeState, example &ExampleSpec, pretty bool) !string {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	if state.fail_encode { return error('fixture encode failure') }
	state.encoded << example.clone()
	state.pretty << pretty
	if state.duplicate_json { return '{"fixture":"constant"}'.to_owned() }
	return '{"name":"${example.name}"}'
}

fn fixture_write(native &NativeState, path ?string, text &string) ! {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	if state.fail_write { return error('fixture write failure') }
	state.output = text.clone()
	state.output_path = if value := path { value.clone() } else { '<stdout>'.to_owned() }
}

fn fixture_stderr(native &NativeState, text &string, flush bool) ! {
	mut state := unsafe { &FixtureState(voidptr(native.handle)) }
	state.stderr_text += text.clone()
	if flush {
		if state.fail_flush { return error('fixture flush failure') }
		state.flushes++
	}
}

fn fixture_engine(state FixtureState) Engine {
	allocated := &FixtureState{ ...state }
	return new_engine(unsafe { u64(voidptr(allocated)) }, release_fixture, SiblingApi{
		parse_patch:    fixture_parse
		render_patch:   fixture_render
		extract_edits:  fixture_extract
		locate_edit:    fixture_locate
		edit_locations: fixture_locations
		tokenize:       fixture_tokenize
		diff_tokens:    fixture_token_diff
		diff_chars:     fixture_char_diff
		new_rng:        fixture_rng
		close_rng:      fixture_close_rng
		random_range:   fixture_range
		random_bool:    fixture_bool
		shuffle:        fixture_shuffle
		entropy_seed:   fixture_entropy
		open_reader:    fixture_open
		next_line:      fixture_line
		close_reader:   fixture_close_reader
		decode_commit:  fixture_decode
		encode_example: fixture_encode
		write_output:   fixture_write
		stderr:         fixture_stderr
	})
}

fn (engine &'a Engine) fixture['a]() &'a FixtureState {
	return unsafe { &FixtureState(voidptr(engine.state.get().handle)) }
}

fn one_hunk(filename string, start i64, lines []PatchLine) Patch {
	return Patch{
		hunks: [Hunk{
			filename:  filename
			old_start: start
			new_start: start
			old_count: i64(lines.len)
			new_count: i64(lines.len)
			lines:     lines
		}]
	}
}

fn evaluation_fixture() FixtureState {
	source := one_hunk('src/main.v'.to_owned(), 1, [PatchLine{ kind: .addition, text: 'first'.to_owned() }])
	target := one_hunk('src/main.v'.to_owned(), 20, [PatchLine{ kind: .deletion, text: 'second'.to_owned() }])
	mut ordered := source.clone()
	ordered.header = 'discard this\n// retained\n'.to_owned()
	ordered.hunks << target.hunks[0].clone()
	return FixtureState{
		patches: {
			'ordered': ordered.clone()
		}
		pairs:   {
			u64(0): PatchPair{ target: ordered.clone() }
			u64(1): PatchPair{ source: source, target: target }
			u64(2): PatchPair{ source: ordered }
		}
		inputs:  ['ordered'.to_owned()]
	}
}

fn test_split_parsing_float_casts_and_errors() {
	for text, expected in {
		'fim':            SplitPointKind.fim
		'same-file-near': .same_file_near
		'same-file-far':  .same_file_far
		'cross-file':     .cross_file
	} {
		assert parse_split_point(&text)!.kind == expected
		assert expected.str() == text
	}
	for text, expected in {
		'0':                    u64(0)
		'+3':                   3
		'18446744073709551615': ~u64(0)
	} {
		assert parse_split_point_value(&text)!.index == expected
	}
	for text, expected in {
		'.25':    0.25
		'-1.0':   -1.0
		'1.':     1.0
		'+1.5e1': 15.0
	} {
		assert parse_split_point_value(&text)!.fraction == expected
	}
	for text in ['-1', '18446744073709551616', '1e2', ' 1', '1 ', 'NaN', '1.0x', '.', '1.2.3',
		'1.0\n'] {
		if _ := parse_split_point(&text) {
			assert false
		}
	}
	missing := 'fim:'
	if _ := parse_split_point(&missing) {
		assert false
	} else {
		assert err.msg() == "missing split point after kind 'fim:'"
	}
	point := 'cross-file:0.5'
	assert parse_split_point(&point)!.tag == .kind_with_split
	assert parse_split_point(&point)!.value.fraction == 0.5
	assert resolve_split_point_value(SplitPointValue{ tag: .fraction, fraction: 0.51 }, 9) == 4
	assert resolve_split_point_value(SplitPointValue{ tag: .fraction, fraction: -0.1 }, 9) == 0
	assert resolve_split_point_value(SplitPointValue{ tag: .fraction, fraction: math.nan() }, 9) == 0
	assert resolve_split_point_value(SplitPointValue{ tag: .fraction, fraction: math.inf(1) }, 9) == 9
	overflow := '1.0e400'
	assert resolve_split_point_value(parse_split_point_value(&overflow)!, 9) == 9
	assert resolve_split_point_value(SplitPointValue{ tag: .index, index: 99 }, 9) == 9
}

fn test_service_files_gitlinks_and_rust_line_rules() {
	for path in ['\u2003a/././package.json\u00a0', '/dev/null', '', 'b/src/Cargo.lock',
		'.github/workflows/a.yml', '.circleci', 'src/dist/a', 'x/name.generated.ts', 'x/main.pb.go',
		'a/bundle.min.js'] {
		assert is_service_file(&path)
	}
	for path in ['src/main.v', '.github/workflows-extra/a', 'builder/main.v', 'x/CARGO.LOCK',
		'.//package.JSON', '..//source.v', 'foo.vendor/a'] {
		assert !is_service_file(&path)
	}
	for line in ['new file mode 160000', 'deleted file mode 160000', 'old mode 160000',
		'new mode 160000', 'index abc..def\u2003160000', '+Subproject commit abc',
		'-Subproject commit def'] {
		assert line_indicates_submodule_gitlink(&line), line
	}
	for line in ['index abc..def 100644', 'index 160000 trailing', ' Subproject commit abc',
		'new file mode 160000x'] {
		assert !line_indicates_submodule_gitlink(&line)
	}
	commit := 'header\r\n+Subproject commit abc\r\n'
	assert has_submodule_gitlink_hunk(&commit)
	text := 'a\r\nb\n\nc\r'
	assert rust_lines(&text) == ['a', 'b', '', 'c\r']
	empty := ''
	assert rust_lines(&empty).len == 0
}

fn test_utf8_unicode_and_weighted_candidate_boundaries() {
	text := 'aé🙂b'
	assert floor_char_boundary(&text, 2) == 1
	assert floor_char_boundary(&text, 5) == 3
	assert floor_char_boundary(&text, 100) == 8
	for token, expected in {
		'x,':      u32(10)
		'x)':      8
		'x.':      5
		'word':    8
		'x ':      6
		'?':       3
		'a\u0345': 8
	} {
		assert position_weight(&token, u64(token.len)) == expected
	}
	combining := 'a\u0345b'
	assert position_weight(&combining, 3) == 1
	assert rust_is_alphanumeric(rune(0x345))
	assert !rust_is_alphanumeric(rune(0x1f600))
	assert position_weight(&text, 2) == 1
	mut candidates := []CandidateSplit{}
	typed := '  é🙂'
	push_typed_text_candidates(mut candidates, 10, &typed, 0, &typed)
	assert candidates.len == 2 && candidates[0].edit_byte_offset == 14 && candidates[1].edit_byte_offset == 18
	deleted := 'é🙂'
	push_deleted_text_candidates(mut candidates, 20, &deleted)
	assert candidates[2].edit_byte_offset == 22 && candidates[3].edit_byte_offset == 26
	assert candidates[2].weight == 2
	weighted := [CandidateSplit{ edit_byte_offset: 1, weight: 1 },
		CandidateSplit{ edit_byte_offset: 2, weight: 3 }]
	assert (weighted_select_candidate(&weighted, 0) or { panic('missing') }).edit_byte_offset == 1
	assert (weighted_select_candidate(&weighted, 3) or { panic('missing') }).edit_byte_offset == 2
	zero := [CandidateSplit{ edit_byte_offset: 1 }, CandidateSplit{ edit_byte_offset: 2 }]
	assert (weighted_select_candidate(&zero, 3) or { panic('missing') }).edit_byte_offset == 2
	none_available := []CandidateSplit{}
	assert weighted_select_candidate(&none_available, 10) == none
}

fn test_headers_splits_and_trailing_group_removal() {
	mut patch := one_hunk('src/main.v'.to_owned(), 1, [
		PatchLine{ kind: .addition, text: 'value' },
		PatchLine{ kind: .garbage, text: '// next' },
		PatchLine{ kind: .garbage, text: '// group' },
		PatchLine{ kind: .garbage, text: '  ' },
	])
	patch.header = 'ignored\n// first\n// second\n\n'.to_owned()
	patch.hunks << Hunk{ filename: 'next.v', old_start: 2, new_start: 2, lines: [PatchLine{ kind: .deletion, text: 'other' }] }
	assert header_for_hunk(&patch, 0) or { '' } == '// first\n// second\n'
	assert header_for_hunk(&patch, 1) or { '' } == '// next\n// group\n'
	assert header_for_hunk(&patch, 3) == none
	source := one_hunk('src/main.v'.to_owned(), 1, [
		PatchLine{ kind: .addition, text: 'value' },
		PatchLine{ kind: .garbage, text: '// trailing' },
	])
	target := one_hunk('next.v'.to_owned(), 2, [PatchLine{ kind: .deletion, text: 'other' }])
	engine := fixture_engine(FixtureState{ pairs: {
		u64(1): PatchPair{ source: source, target: target }
	} })
	result := split_ordered_patch(&engine, &patch, 1)!
	assert !result.source_patch.contains('// trailing') && result.source_patch.ends_with('+value\n')
	assert result.target_patch.starts_with('// next\n// group\n')
	assert engine.fixture().extractions[0] == [u64(0)]
	assert !(header_for_edit(&engine, &patch, ~u64(0))!).present
}

fn test_sampling_retry_bound_kind_filter_and_classification() {
	patch := one_hunk('package.json'.to_owned(), 1, [
		PatchLine{ kind: .addition, text: 'one' },
		PatchLine{ kind: .addition, text: 'two' },
	])
	engine := fixture_engine(FixtureState{ ranges: []u64{len: 10, init: 1} })
	mut rng := engine.random_source(u64(7))!
	assert sample_split_point(&engine, &patch, mut rng)! == 1
	assert engine.fixture().range_index == 10
	empty := Patch{}
	assert sample_split_point(&engine, &empty, mut rng)! == 0
	if _ := sample_split_commit_of_kind(&engine, &patch, .fim, mut rng) {
		assert false
	} else {
		assert err is NoMatchingSplitPointError
	}
	locations := [EditLocation{ filename: 'a', target_line_number: 1 },
		EditLocation{ filename: 'a', target_line_number: 32, patch_line: PatchLine{ kind: .addition } },
		EditLocation{ filename: 'b', target_line_number: 1 }]
	assert !split_can_match_kind(&locations, 0, .fim)
	assert split_can_match_kind(&locations, 1, .same_file_far)
	assert split_can_match_kind(&locations, 1, .fim)
	assert split_can_match_kind(&locations, 2, .cross_file)
	assert split_can_match_kind(&locations, 2, .same_file_near)
	for line, kind in {
		u64(2): SplitPointKind.same_file_near
		u64(1): .same_file_far
	} {
		target := one_hunk('a'.to_owned(), 32, [PatchLine{ kind: .addition, text: 'next' }])
		text := engine.render(&target)!
		generated := GeneratedSplitCommit{ split_commit: SplitCommit{ target_patch: text }, cursor: CursorPosition{ file: 'a', line: line } }
		assert (classify_generated_split_commit(&engine, &generated)!).value == kind
	}
	for file, kind in {
		'a': SplitPointKind.fim
		'b': .cross_file
	} {
		target := one_hunk('a'.to_owned(), 32, [PatchLine{ kind: .addition, text: 'next' }])
		text := engine.render(&target)!
		generated := GeneratedSplitCommit{ split_commit: SplitCommit{ target_patch: text }, cursor: CursorPosition{ file: file.clone(), line: 32 }, cursor_from_human_edit: true }
		assert (classify_generated_split_commit(&engine, &generated)!).value == kind
	}
}

fn test_cursor_sampling_jitter_and_utf8_excerpt_fallbacks() {
	source := one_hunk('main.v'.to_owned(), 3, [PatchLine{ kind: .addition, text: 'é🙂x' }])
	target := one_hunk('other.v'.to_owned(), 8, [
		PatchLine{ kind: .context, text: 'context' },
		PatchLine{ kind: .deletion, text: 'old' },
	])
	engine := fixture_engine(FixtureState{ booleans: [true, true, false], ranges: [u64(5)] })
	source_text := engine.render(&source)!
	target_text := engine.render(&target)!
	pair := SplitCommit{ source_patch: source_text.clone(), target_patch: target_text.clone() }
	mut rng := engine.random_source(none)!
	cursor := sample_cursor_position(&engine, &pair, mut rng)!
	assert cursor.present && cursor.value.column == 2 && cursor.value.line_length == 7
	assert engine.fixture().probabilities == [0.8, 0.2, 0.5]
	inside := CursorPosition{ file: 'main.v', line: 3, column: 4 }
	assert (get_cursor_excerpt(&engine, &inside, &source_text, &target_text)!).text == 'é<|user_cursor|>🙂x'
	first := locate_beginning_of_first_edit(&engine, &target)!
	assert first.value.line == 8 && first.value.line_length == 6 && first.value.column == 5
	deleted := one_hunk('gone.v'.to_owned(), 9, [PatchLine{ kind: .deletion, text: 'deleted' }])
	deletion := engine.render(&deleted)!
	empty := ''
	end := locate_end_of_last_edit(&engine, &deleted)!
	assert end.value.column == 1 && end.value.line_length == 1
	assert (get_cursor_excerpt(&engine, &end.value, &deletion, &empty)!).text == 'd<|user_cursor|>eleted'
	before := CursorPosition{ file: 'other.v', line: 8, column: 1 }
	assert (get_cursor_excerpt(&engine, &before, &empty, &target_text)!).text == 'c<|user_cursor|>ontext\nold'
	missing := CursorPosition{ file: 'absent.v', line: 1 }
	assert !(get_cursor_excerpt(&engine, &missing, &source_text, &target_text)!).present
}

fn test_human_edit_insertion_replacement_and_no_change() {
	engine := fixture_engine(FixtureState{})
	empty := ''
	target := one_hunk('new.v'.to_owned(), 4, [
		PatchLine{ kind: .addition, text: 'é🙂' },
		PatchLine{ kind: .addition, text: 'other' },
	])
	target_text := engine.render(&target)!
	inserted := imitate_human_edits(&engine, &empty, &target_text, 0)!
	assert inserted.cursor.present && inserted.cursor.value.column == 2 && inserted.cursor.value.line == 4
	partial := engine.parse(&inserted.source_patch)!
	assert partial.hunks[0].lines.len == 1 && partial.hunks[0].lines[0].text == 'é'
	assert partial.hunks[0].new_count == partial.hunks[0].old_count + 1
	suffix := engine.parse(&inserted.target_patch)!
	assert suffix.hunks[0].lines[0].kind == .deletion && suffix.hunks[0].lines[0].text == 'é'
	source := one_hunk('new.v'.to_owned(), 4, [PatchLine{ kind: .deletion, text: 'old' }])
	source_text := engine.render(&source)!
	replaced := imitate_human_edits(&engine, &source_text, &target_text, 0)!
	assert replaced.cursor.present && replaced.cursor.value.line == 4
	assert (engine.parse(&replaced.source_patch)!).hunks[0].lines[1].text == 'é'
	add_source := one_hunk('new.v'.to_owned(), 4, [PatchLine{ kind: .addition, text: 'earlier' }])
	add_text := engine.render(&add_source)!
	unchanged := imitate_human_edits(&engine, &add_text, &target_text, 0)!
	assert !unchanged.cursor.present && unchanged.source_patch == add_text && unchanged.target_patch == target_text
	deletion_target := engine.render(&source)!
	assert !(imitate_human_edits(&engine, &empty, &deletion_target, 0)!).cursor.present
	assert !(imitate_human_edits(&engine, &empty, &empty, 0)!).cursor.present
}

fn test_equal_insert_delete_operations_remainder_and_byte_ratio() {
	source := one_hunk('a'.to_owned(), 1, [PatchLine{ kind: .deletion, text: 'aXXz' }])
	target := one_hunk('a'.to_owned(), 1, [PatchLine{ kind: .addition, text: 'aYz' }])
	engine := fixture_engine(FixtureState{
		tokens:    {
			'aXXz': ['a', 'XX', 'z']
			'aYz':  ['a', 'Y', 'z']
		}
		token_ops: [
			DiffOp{ tag: .equal, old_end: 1, new_end: 1 },
			DiffOp{ tag: .delete, old_start: 1, old_end: 2, new_start: 1, new_end: 1 },
			DiffOp{ tag: .insert, old_start: 2, old_end: 2, new_start: 1, new_end: 2 },
			DiffOp{ tag: .equal, old_start: 2, old_end: 3, new_start: 2, new_end: 3 },
		]
		char_ops:  [DiffOp{ tag: .equal, old_end: 1, new_end: 1 }]
	})
	source_text := engine.render(&source)!
	target_text := engine.render(&target)!
	result := imitate_human_edits(&engine, &source_text, &target_text, 0)!
	assert result.cursor.present && result.cursor.value.column == 3
	assert (engine.parse(&result.source_patch)!).hunks[0].lines[1].text == 'aXz'
	// A two-byte Unicode character contributes one matching char to the byte denominator.
	a := 'é'
	b := 'é'
	empty := ''
	assert fuzzy_ratio(&engine, &a, &b)! == 50
	assert fuzzy_ratio(&engine, &empty, &empty)! == 100
	assert fuzzy_ratio(&engine, &a, &empty)! == 0
}

fn test_generation_normalization_naming_validation_and_zero_split() {
	engine := fixture_engine(evaluation_fixture())
	commit := 'ordered'
	url := 'https://host/repository///'
	sha := '0123456789abcdef'
	example := generate_evaluation_example_from_ordered_commit(&engine, &commit, &url, &sha, SplitPoint{ tag: .index, index: 1 }, u64(12), u64(4))!
	assert example.name == 'repository-01234567-4' && example.revision == '0123456789abcdef~1'
	assert example.cursor_path == 'src/main.v' && example.cursor_position == 'first<|user_cursor|>'
	assert example.expected_patches.len == 1 && example.expected_patches[0].contains('-second')
	assert example.reasoning == none && example.tags.len == 0 && !example.uncommitted_diff_contains_edit_history
	assert engine.fixture().extracted_headers[0] == '// retained\n'
	assert engine.fixture().closed_rng == 1
	zero := generate_evaluation_example_from_ordered_commit(&engine, &commit, &url, &sha, SplitPoint{ tag: .index }, u64(12), none)!
	assert zero.expected_patches == [''] && zero.cursor_position.len > 0
	if _ := generate_evaluation_example_from_ordered_commit(&engine, &commit, &url, &sha, SplitPoint{ tag: .kind_with_split, kind: .cross_file, value: SplitPointValue{ tag: .index, index: 1 } }, u64(12), none) {
		assert false
	} else {
		assert err.msg() == 'split point 1 classified as same-file-near, expected cross-file'
	}
	submodule := '+Subproject commit abc'
	if _ := generate_evaluation_example_from_ordered_commit(&engine, &submodule, &url, &sha, none, none, none) {
		assert false
	} else {
		assert err.msg() == 'commit contains submodule/gitlink hunk'
	}
	assert engine.fixture().closed_rng == engine.fixture().opened_rng
}

fn test_cli_samples_seed_wrapping_deduplication_and_progress() {
	mut state := evaluation_fixture()
	state.inputs = ['\u2003', 'ordered', 'ordered']
	state.duplicate_json = true
	engine := fixture_engine(state)
	args := SplitCommitArgs{ split_point: '1', seed: ~u64(0), pretty: true, num_samples: u64(2) }
	inputs := []string{}
	output := OutputTarget{ to_file: true, path: 'examples.jsonl' }
	run_split_commit(&engine, &args, &inputs, &output, .keep)!
	assert engine.fixture().opened_paths == ['-'] && engine.fixture().closed_reader == 1
	assert engine.fixture().seeds == [~u64(0), u64(0), ~u64(0), u64(0)]
	assert engine.fixture().output == '{"fixture":"constant"}\n{"fixture":"constant"}\n'
	assert engine.fixture().output_path == 'examples.jsonl' && engine.fixture().flushes == 2
	assert engine.fixture().stderr_text.ends_with('processed 2 commits, generated 2 examples\n')
	assert engine.fixture().encoded[0].name.ends_with('-0') && engine.fixture().encoded[1].name.ends_with('-1')
	assert engine.fixture().pretty == [true, true, true, true]
	assert engine.fixture().closed_rng == 4
	zero_engine := fixture_engine(evaluation_fixture())
	zero_args := SplitCommitArgs{ num_samples: u64(0) }
	stdout := OutputTarget{}
	run_split_commit(&zero_engine, &zero_args, &inputs, &stdout, .keep)!
	assert zero_engine.fixture().entropy_calls == 1 && zero_engine.fixture().opened_rng == 0
	assert zero_engine.fixture().flushes == 1 && zero_engine.fixture().output == ''
	assert zero_engine.fixture().output_path == '<stdout>'
}

fn test_cli_failures_and_missing_kind_skip_policy_close_resources() {
	inputs := []string{}
	output := OutputTarget{}
	args := SplitCommitArgs{ split_point: '1', seed: u64(1) }
	for skip in [FailedHandling.skip, .skip_no_files] {
		mut state := evaluation_fixture()
		state.fail_generate = true
		engine := fixture_engine(state)
		run_split_commit(&engine, &args, &inputs, &output, skip)!
		assert engine.fixture().output == '' && engine.fixture().flushes == 0
		assert engine.fixture().stderr_text.contains('at line 1: fixture generation failure')
		assert engine.fixture().closed_reader == 1
	}
	mut state := evaluation_fixture()
	state.fail_generate = true
	engine := fixture_engine(state)
	if _ := run_split_commit(&engine, &args, &inputs, &output, .keep) {
		assert false
	} else {
		assert err.msg().contains('fixture generation failure')
	}
	assert engine.fixture().closed_reader == 1
	kind_engine := fixture_engine(evaluation_fixture())
	kind_args := SplitCommitArgs{ split_point: 'cross-file', seed: u64(1) }
	run_split_commit(&kind_engine, &kind_args, &inputs, &output, .keep)!
	assert kind_engine.fixture().stderr_text.starts_with('skipping:') && kind_engine.fixture().flushes == 0
	assert kind_engine.fixture().closed_rng == 1 && kind_engine.fixture().closed_reader == 1
	for index, expected in ['failed to open input file -', 'failed to read line 1',
		'failed to parse JSON at line 1', 'failed to serialize evaluation case as JSON',
		'failed to write to stdout', 'failed to flush progress to stderr'] {
		mut failure := evaluation_fixture()
		failure.fail_open = index == 0
		failure.fail_read = index == 1
		failure.fail_decode = index == 2
		failure.fail_encode = index == 3
		failure.fail_write = index == 4
		failure.fail_flush = index == 5
		host := fixture_engine(failure)
		if _ := run_split_commit(&host, &args, &inputs, &output, .keep) {
			assert false
		} else {
			assert err.msg() == expected
		}
		assert host.fixture().closed_reader == if index == 0 { 0 } else { 1 }
		assert host.fixture().closed_rng == host.fixture().opened_rng
	}
}

fn consume_rng(value RandomSource) {
	assert value.active
}

fn retain_rng_from_owned_engine(value Engine) !RandomSource { return value.random_source(u64(7)) }

fn test_real_native_ownership_close_and_unavailable_adapters() {
	engine := fixture_engine(FixtureState{ ranges: [u64(2)] })
	mut retained := retain_rng_from_owned_engine(engine.clone())!
	assert engine.state.strong_count() == 2
	assert retained.range(1, 3)! == 2
	consume_rng(retained)
	assert engine.fixture().closed_rng == 1
	assert engine.state.strong_count() == 1
	bad := fixture_engine(FixtureState{ bad_range: true })
	mut rng := bad.random_source(none)!
	if _ := rng.range(1, 3) {
		assert false
	} else {
		assert err.msg().contains('outside the inclusive range')
	}
	missing := placeholder_engine()
	if _ := missing.random_source(none) {
		assert false
	} else {
		assert err.msg().contains('connect rand')
	}
	patch := ''
	if _ := split_ordered_patch(&missing, &Patch{}, 0) {
		assert false
	} else {
		assert err.msg().contains('connect reorder_patch.extract_edits')
	}
	assert !has_submodule_gitlink_hunk(&patch)
}

fn test_default_word_diff_adapters() {
	api := SiblingApi{}
	state := NativeState{}
	before := 'x.foo_bar'
	after := 'x.baz()'
	old := api.tokenize(&state, &before)!
	new := api.tokenize(&state, &after)!
	assert old == ['x', '.', 'foo_bar']
	assert api.diff_tokens(&state, &old, &new)! == [
		DiffOp{.equal, 0, 2, 0, 2},
		DiffOp{.replace, 2, 3, 2, 5},
	]
}
