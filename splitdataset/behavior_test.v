// vtest vflags: -ownership
module splitdataset

import os

fn make_spec(text string) SplitSpec { return parse_split_spec(&text) or { panic(err) } }

fn test_split_spec_formats_and_last_separator() {
	percentage := make_spec('path=with=equals=80%%')
	assert percentage.path == 'path=with=equals'
	assert percentage.size.kind == .percentage
	assert percentage.size.percentage == 0.8
	absolute := make_spec('count=+18446744073709551615')
	assert absolute.size.count == u64(18446744073709551615)
	assert make_spec('out=rest').size.kind == .rest
	for text in ['bad', 'out=-1', 'out=101%', 'out=NaN%', 'out= 20%', 'out=18446744073709551616', 'out=1_0', 'out=1_0%', 'out=1e0_1%'] {
		if _ := parse_split_spec(&text) { assert false, text }
	}
}

fn test_counts_round_clamp_and_defer_rest() {
	specs := [make_spec('rest=rest'), make_spec('a=50%'), make_spec('b=99')]
	assert compute_split_counts(&specs, 5)! == [0, 3, 2]
	partial := [make_spec('a=20%'), make_spec('b=rest')]
	assert compute_split_counts(&partial, 6)! == [1, 5]
	duplicate := [make_spec('a=rest'), make_spec('b=rest')]
	if _ := compute_split_counts(&duplicate, 8) { assert false }
	else { assert err.msg() == "only one split can use 'rest'" }
}

fn test_grouping_is_sorted_and_missing_fields_remain_individual() {
	lines := ['{"cursor_path":"z/a"}', '{"cursor_path":"a/x"}',
		'{"cursor_path":"z/a","n":2}', '{}', 'not json', '{"cursor_path":7}']
	groups := group_lines(&lines, .cursor_path)
	assert groups.len == 5
	assert groups[0] == ['{"cursor_path":"a/x"}']
	assert groups[1] == ['{"cursor_path":"z/a"}', '{"cursor_path":"z/a","n":2}']
	assert groups[2] == ['{}']
	assert groups[3] == ['not json']
	assert groups[4] == ['{"cursor_path":7}']
	assert lines.len == 6
	assert group_lines(&lines, .none).len == 6
}

fn test_project_and_repo_keys_and_empty_key() {
	lines := ['{"cursor_path":"same/a"}', '{"cursor_path":"same\\\\b"}',
		'{"cursor_path":"/absolute"}', '{"cursor_path":""}']
	groups := group_lines(&lines, .project)
	assert groups.len == 2
	assert groups[0].len == 2
	assert groups[1].len == 2
	repos := ['{"repository_url":"r"}', '{"repository_url":"r"}', '{}']
	assert group_lines(&repos, .repo).len == 2
}

fn test_greedy_whole_groups_and_no_rest_drop_remainder() {
	specs := [make_spec('remainder=rest'), make_spec('first=2'), make_spec('second=1')]
	groups := [['a', 'b', 'c'], ['d', 'e'], ['f']]
	outputs := split_groups(groups, &specs, 6)!
	assert outputs == [['f'], ['a', 'b', 'c'], ['d', 'e']]
	without_rest := [make_spec('small=1')]
	assert split_groups([['a', 'b'], ['c']], &without_rest, 3)! == [['a', 'b']]
}

fn test_rust_line_endings() {
	text := '\nfirst\r\nlast\r'
	assert lines_from_text(&text) == ['', 'first', 'last\r']
	end := 'a\n'
	assert lines_from_text(&end) == ['a']
	empty := ''
	assert lines_from_text(&empty).len == 0
}

struct OrderedShuffler {
mut:
	called bool
	seed ?u64
}

fn (mut rng OrderedShuffler) shuffle(mut groups [][]string, seed ?u64) ! {
	rng.called = true
	rng.seed = seed
}

fn test_native_io_run_and_seed_forwarding() {
	directory := os.join_path(os.temp_dir(), 'zed_split_${os.getpid()}')
	os.mkdir_all(directory)!
	defer { os.rmdir_all(directory) or {} }
	input := os.join_path(directory, 'input.jsonl')
	output := os.join_path(directory, 'sub', 'train.jsonl')
	remaining := os.join_path(directory, 'rest.jsonl')
	lines := ['{"cursor_path":"a"}', '{"cursor_path":"a","n":2}', '{"cursor_path":"b"}']
	write_lines_to_file(&input, &lines)!
	assert read_lines_from_input(input.clone())! == lines
	args := SplitArgs{seed: u64(42)}
	inputs := [input.clone(), '${output}=1', '${remaining}=rest']
	mut rng := OrderedShuffler{}
	run_split(&args, &inputs, mut rng)!
	assert rng.called && rng.seed? == 42
	assert read_lines_from_input(output.clone())!.len == 2
	assert read_lines_from_input(remaining.clone())!.len == 1
}

fn test_empty_input_skips_rng_and_count_validation() {
	directory := os.join_path(os.temp_dir(), 'zed_split_empty_${os.getpid()}')
	os.mkdir_all(directory)!
	defer { os.rmdir_all(directory) or {} }
	input := os.join_path(directory, 'input')
	a := os.join_path(directory, 'a')
	b := os.join_path(directory, 'b')
	os.write_file(input, '')!
	inputs := [input.clone(), '${a}=rest', '${b}=rest']
	mut rng := MissingShuffler{}
	run_split(&SplitArgs{}, &inputs, mut rng)!
	assert os.read_file(a)! == '' && os.read_file(b)! == ''
}
