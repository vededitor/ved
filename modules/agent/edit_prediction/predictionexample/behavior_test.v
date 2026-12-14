module predictionexample

import modules.agent.edit_prediction.editpredictionspec
import modules.foundation.utilpaths

struct UrlFixture {}
fn (_ &UrlFixture) parse(url &string) !ParsedUrl {
	return match *url {
		'https://host/owner/repo.git.git' { ParsedUrl{has_path_segments: true, segments: ['owner', 'repo.git.git']} }
		'opaque:value' { ParsedUrl{} }
		'https://host/owner' { ParsedUrl{has_path_segments: true, segments: ['owner']} }
		else { return error('invalid URL') }
	}
}
struct InputHost {
mut:
	files map[string]string
	stdin_text string
	stdin_error bool
	reads []string
	decoded []string
}
fn fixture_path_printable(value rune) bool {
	// Explicit results for the non-ASCII samples in the path-format regression.
	return value !in [rune(0x00a0), rune(0x200b)]
}
fn (_ &InputHost) format_path_debug(path &string) string {
	return debug_path(path, utilpaths.UnicodeHooks{is_printable: fixture_path_printable})
}
fn (mut host InputHost) read_stdin() !string {
	host.reads << '-'
	if host.stdin_error { return error('read failed') }
	return host.stdin_text.clone()
}
fn (mut host InputHost) read_file(path &string) !string {
	host.reads << path.clone()
	value := host.files[*path] or { return error('missing file') }
	return value.clone()
}
fn (mut host InputHost) decode_json(content &string) !Example {
	host.decoded << content.clone()
	if *content == 'bad' || content.len == 0 { return error('invalid JSON') }
	name := if content.starts_with('name:') { (*content)[5..] } else { ''.to_owned() }
	return new_example('repo'.to_owned(), 'rev'.to_owned(), name)
}
fn (mut host InputHost) parse_markdown_spec(content &string) !editpredictionspec.ExampleSpec {
	if *content == 'bad' { return error('invalid Markdown') }
	mut spec := editpredictionspec.new_spec()
	spec.repository_url = content.clone()
	return spec
}

fn test_cursor_clamps_utf8_and_counts_bytes_and_lines() {
	path := 'file.rs'
	region := 'aé😀\nz'
	content := 'before\nxxx old'
	first := from_editable_region(&path, 2, &region, &content, 10, 1)
	assert first.row == 1 && first.column == 4 && first.offset == 11
	assert (first.editable_region_offset or { panic('offset') }) == u64(1)
	inside_emoji := from_editable_region(&path, 5, &region, &content, 10, 1)
	assert (inside_emoji.editable_region_offset or { panic('offset') }) == u64(3)
	clamped := from_editable_region(&path, 999, &region, &content, 10, 1)
	assert clamped.row == 2 && clamped.column == 1 && clamped.offset == 19
	assert (clamped.editable_region_offset or { panic('offset') }) == u64(9)
	empty := ''
	zero := from_editable_region(&path, 7, &empty, &empty, 0, 0)
	assert zero.row == 0 && zero.column == 0 && zero.offset == 0
}
fn test_repo_names_keep_ssh_and_url_branches() {
	parser := UrlFixture{}
	ssh := new_example('git@github.com:owner/repo.git.git'.to_owned(), '', '')
	name := ssh.repo_name(&parser) or { panic(err) }
	assert name.ssh_form && name.owner() == 'owner' && name.name() == 'repo'
	root := '/worktrees'
	assert name.worktree_path(&root, .unix) == '/worktrees/owner/repo'
	http := new_example('https://host/owner/repo.git.git'.to_owned(), '', '')
	own := http.repo_name(&parser) or { panic(err) }
	assert !own.ssh_form && own.owner() == 'owner' && own.name() == 'repo'
	missing_colon := new_example('git@host'.to_owned(), '', '')
	missing_colon.repo_name(&parser) or { assert err.msg() == 'expected : in git url' }
	missing_slash := new_example('git@host:owner'.to_owned(), '', '')
	missing_slash.repo_name(&parser) or { assert err.msg() == 'expected / in git url' }
	opaque := new_example('opaque:value'.to_owned(), '', '')
	opaque.repo_name(&parser) or { assert err.msg() == 'empty http url' }
	missing_repo := new_example('https://host/owner'.to_owned(), '', '')
	missing_repo.repo_name(&parser) or { assert err.msg() == 'expected repo path segment' }
}
fn test_json_jsonl_markdown_stdin_names_and_line_endings() {
	mut host := InputHost{files: {'a.json': 'blank', 'b.jsonl': 'blank\r\nname:kept\nblank\n', 'c.md': 'markdown'}, stdin_text: 'blank\n'}
	inputs := ['a.json', 'b.jsonl', 'c.md', '-']
	examples := read_example_files(&inputs, mut host)
	assert examples.len == 6
	assert examples[0].spec.name == 'a'
	assert examples[1].spec.name == 'b-0' && examples[2].spec.name == 'kept' && examples[3].spec.name == 'b-2'
	assert examples[4].spec.name == 'c' && examples[4].spec.repository_url == 'markdown'
	assert examples[5].spec.name == '--0'
	assert host.reads == inputs
	assert host.decoded == ['blank', 'blank', 'name:kept', 'blank', 'blank']
	assert examples[4].prompt == none && examples[4].prompt_inputs == none && examples[4].state == none
	assert examples[4].predictions.len == 0 && examples[4].score.len == 0 && examples[4].qa.len == 0
	mut empty := InputHost{files: {'empty.jsonl': ''}}
	paths := ['empty.jsonl']
	assert read_example_files(&paths, mut empty).len == 0
}
fn test_input_failures_preserve_context_and_stop_the_batch() {
	mut host := InputHost{files: {'bad.json': 'bad', 'bad.jsonl': 'blank\nbad\n', 'missing': 'blank', 'wrong.txt': 'blank'}}
	for path, message in {'bad.json': 'Failed to parse example file: bad.json\ninvalid JSON', 'bad.jsonl': 'Failed to parse example on bad.jsonl:2\ninvalid JSON', 'missing': 'missing should have an extension', 'wrong.txt': 'wrong.txt has invalid example extension `txt`', 'absent.json': 'Failed to read path: "absent.json"'} {
		inputs := [path.clone()]
		mut rejected := false
		read_example_files_checked(&inputs, mut host) or { assert err.msg() == message; rejected = true }
		assert rejected
	}
	mut stdin := InputHost{stdin_error: true}
	paths := ['-']
	read_example_files_checked(&paths, mut stdin) or { assert err.msg() == 'Failed to read from stdin'; return }
	assert false
}
fn test_failed_reads_escape_controls_and_nonprintable_path_characters() {
	mut host := InputHost{}
	cases := {
		'line\nbreak.json': '"line\\nbreak.json"'
		'carriage\rreturn\tand\u0000nul.json': '"carriage\\rreturn\\tand\\0nul.json"'
		'quote"back\\slash.json': '"quote\\"back\\\\slash.json"'
		'control\u0007\u007f.json': '"control\\u{7}\\u{7f}.json"'
		'space\u00a0\u200b.json': '"space\\u{a0}\\u{200b}.json"'
		'文é😀.json': '"文é😀.json"'
	}
	filesystem := FilesystemHost{codecs: Codecs{path_unicode: utilpaths.UnicodeHooks{is_printable: fixture_path_printable}}}
	for path, escaped in cases {
		assert filesystem.format_path_debug(&path) == escaped
		inputs := [path.clone()]
		mut rejected := false
		read_example_files_checked(&inputs, mut host) or {
			assert err.msg() == 'Failed to read path: ${escaped}'
			rejected = true
		}
		assert rejected
	}
	invalid_utf8 := [u8(0xff), `.`, `r`, `s`].bytestr()
	assert filesystem.format_path_debug(&invalid_utf8) == '"\\xFF.rs"'
	plain := FilesystemHost{}
	ascii_control := 'line\nbreak.json'
	assert plain.format_path_debug(&ascii_control) == '"line\\nbreak.json"'
}
fn test_stable_repository_revision_sort_and_ungrouped_tail() {
	mut examples := [new_example('b', '1', 'b1'), new_example('a', '1', 'first'), new_example('', '8', 'u1'), new_example('a', '2', 'a2'), new_example('a', '1', 'second'), new_example('', '9', 'u2')]
	sort_examples_by_repo_and_rev(mut examples)
	assert examples[0].spec.name == 'u2' && examples[1].spec.name == 'u1'
	assert examples[2].spec.name == 'a2' && examples[3].spec.name == 'first' && examples[4].spec.name == 'second'
	groups := group_examples_by_repo(examples)
	assert groups.items.len == 4
	assert groups.items[0].examples.len == 3 && groups.items[0].examples[0].spec.repository_url == 'a'
	assert groups.items[0].examples[1].spec.name == 'first' && groups.items[0].examples[2].spec.name == 'second'
	assert groups.items[1].examples[0].spec.repository_url == 'b'
	assert groups.items[2].examples[0].spec.name == 'u2' && groups.items[3].examples[0].spec.name == 'u1'
}
fn test_null_string_and_path_component_semantics() {
	assert deserialize_null_as_empty_string(none) == ''
	assert deserialize_null_as_empty_string('text'.to_owned()) == 'text'
	trailing := '-/'
	assert path_equal_stdin(&trailing)
	leading := './-'
	assert !path_equal_stdin(&leading)
	hidden := '.file'
	stem, ext := stem_and_extension(&hidden)
	assert stem == '.file' && ext == none
	cr := 'a\rb\r\nlast\r'
	assert rust_lines(&cr) == ['a\rb', 'last\r']
}
fn consume_grouped(examples []Example) {
 mut owned := examples
 sort_examples_by_repo_and_rev(mut owned)
 groups := group_examples_by_repo(owned)
 assert groups.items[0].examples[0].spec.name == 'case'
}
fn test_grouped_examples_release_their_shared_payloads() {
 example := new_example('repo'.to_owned(), 'rev'.to_owned(), 'case'.to_owned())
 weak := example.spec.cursor_path.downgrade()
 consume_grouped([example])
 assert weak.upgrade() == none
}
fn test_repository_name_survives_source_example_destruction() {
 repo := detached_repo_name()
 assert repo.owner() == 'owner' && repo.name() == 'repo'
}
fn detached_repo_name() RepoName {
 example := new_example('git@host:owner/repo.git'.to_owned(), '', '')
 parser := UnavailableUrlParser{}
 return example.repo_name(&parser) or { panic(err) }
}
