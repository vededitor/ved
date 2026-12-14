// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/edit_prediction_cli/src/example.rs.
module predictionexample

import modules.agent.edit_prediction.editpredictionspec
import modules.agent.edit_prediction.predictioncli
import modules.agent.edit_prediction.predictionscore
import modules.agent.edit_prediction.predictionudiff
import modules.agent.edit_prediction.zetaprompt
import modules.foundation.pathcomponents
import modules.foundation.utilpaths
import encoding.utf8
import io
import os
import sync.arc

pub type ExampleSpec = editpredictionspec.ExampleSpec
pub type PredictionProvider = predictioncli.PredictionProvider
pub type ExampleScore = predictionscore.PredictionScore
// The neighboring QA module owns the evaluation schema. Its complete serialized
// record is retained, without projecting away fields unknown to this module.
pub struct QaResult implements IClone { pub: serialized_record string }
pub struct NativeEntity implements Drop {
pub:
	id u64
	release fn (u64) = no_release
}
fn no_release(_ u64) {}
@[markused]
fn (mut entity NativeEntity) drop() { entity.release(entity.id) }
pub struct ExampleState implements IClone {
pub:
	project arc.Arc[NativeEntity]
	buffer arc.Arc[NativeEntity]
	cursor_position predictionudiff.Anchor
	open_buffers predictionudiff.OpenedBuffers
}
pub struct Example implements Owned, IClone {
pub mut:
	spec editpredictionspec.ExampleSpec
	prompt_inputs ?zetaprompt.Zeta2PromptInput
	prompt ?ExamplePrompt
	predictions []ExamplePrediction
	score []predictionscore.PredictionScore
	qa []?QaResult
	zed_version ?string
	state ?ExampleState
}
pub fn new_example(repository_url string, revision string, name string) Example {
	mut spec := editpredictionspec.new_spec()
	spec.repository_url = repository_url
	spec.revision = revision
	spec.name = name
	return Example{spec: spec}
}
pub struct ExamplePrompt implements IClone {
pub:
	input string
	expected_output ?string
	rejected_output ?string
	prefill ?string
	provider predictioncli.PredictionProvider
}
pub struct ExamplePrediction implements IClone {
pub:
	actual_patch ?string
	actual_output string
	actual_cursor ?ActualCursor
	error ?string
	provider predictioncli.PredictionProvider
	cumulative_logprob ?f64
	avg_logprob ?f64
}
pub struct ActualCursor implements IClone {
pub:
	path string
	row u32
	column u32
	offset u64
	editable_region_offset ?u64
}
pub fn from_editable_region(path &string, cursor_offset u64, new_region &string, content &string, region_byte_offset u64, region_start_line u64) ActualCursor {
	mut offset := if cursor_offset < u64(new_region.len) { cursor_offset } else { u64(new_region.len) }
	for offset > 0 && offset < u64(new_region.len) && ((*new_region)[int(offset)] & 0xc0) == 0x80 { offset-- }
	mut newlines := u64(0)
	mut last_newline := i64(-1)
	for index in 0 .. int(offset) {
		if (*new_region)[index] == `\n` { newlines++; last_newline = index }
	}
	mut column := u64(0)
	if last_newline >= 0 {
		column = offset - u64(last_newline) - 1
	} else {
		assert region_byte_offset <= u64(content.len)
		assert region_byte_offset == u64(content.len) || ((*content)[int(region_byte_offset)] & 0xc0) != 0x80
		mut content_last_newline := i64(-1)
		for index in 0 .. int(region_byte_offset) { if (*content)[index] == `\n` { content_last_newline = index } }
		column = (if content_last_newline >= 0 { region_byte_offset - u64(content_last_newline) - 1 } else { region_byte_offset }) + offset
	}
	return ActualCursor{path: path.clone(), row: u32(region_start_line + newlines), column: u32(column), offset: region_byte_offset + offset, editable_region_offset: offset}
}
pub fn deserialize_null_as_empty_string(value ?string) string {
	if text := value { return text }
	return ''.to_owned()
}

// Url::parse and path_segments belong to the external URL package. Its adapter
// must implement the Rust url crate's WHATWG parsing and segment normalization.
pub struct ParsedUrl implements Owned {
pub:
	has_path_segments bool
	segments []string
}
pub interface UrlParser { parse(url &string) !ParsedUrl }
pub struct UnavailableUrlParser {}
pub fn (_ &UnavailableUrlParser) parse(_ &string) !ParsedUrl { return error('connect the Rust-compatible URL parser') }
pub struct RepoName implements Owned {
	source string
	ssh_form bool
	owner_start int
	owner_end int
	name_start int
	name_end int
	owned_owner string
	owned_name string
}
pub fn (repo &RepoName) owner() string {
	return if repo.ssh_form { repo.source[repo.owner_start..repo.owner_end] } else { repo.owned_owner.clone() }
}
pub fn (repo &RepoName) name() string {
	return if repo.ssh_form { repo.source[repo.name_start..repo.name_end] } else { repo.owned_name.clone() }
}
fn trim_git_end(text &string, lower int, upper int) int {
	mut end := upper
	for end - lower >= 4 && (*text)[end - 4..end] == '.git' { end -= 4 }
	return end
}
pub fn (example &Example) repo_name(parser &UrlParser) !RepoName {
	url := &example.spec.repository_url
	if url.contains('@') {
		colon := url.index(':') or { return error('expected : in git url') }
		mut slash := -1
		for index in colon + 1 .. url.len { if (*url)[index] == `/` { slash = index; break } }
		if slash < 0 { return error('expected / in git url') }
		return RepoName{source: url.clone(), ssh_form: true, owner_start: colon + 1, owner_end: slash, name_start: slash + 1, name_end: trim_git_end(url, slash + 1, url.len)}
	}
	parsed := parser.parse(url)!
	if !parsed.has_path_segments { return error('empty http url') }
	if parsed.segments.len == 0 { return error('expected owner path segment') }
	if parsed.segments.len < 2 { return error('expected repo path segment') }
	assert parsed.segments.len == 2
	owner := parsed.segments[0].clone()
	repo := &parsed.segments[1]
	return RepoName{owned_owner: owner, owned_name: (*repo)[..trim_git_end(repo, 0, repo.len)]}
}
pub fn (repo &RepoName) worktree_path(worktrees_dir &string, style pathcomponents.PathStyle) string {
	owner := repo.owner()
	name := repo.name()
	parent := pathcomponents.styled_push(worktrees_dir, &owner, style)
	return pathcomponents.styled_push(&parent, &name, style)
}

pub interface ExampleHost {
	format_path_debug(path &string) string
mut:
	read_stdin() !string
	read_file(path &string) !string
	decode_json(content &string) !Example
	parse_markdown_spec(content &string) !editpredictionspec.ExampleSpec
}
// The filesystem is usable directly; serde's full flattened Example decoder and
// the markdown parser are explicit neighboring serialization services.
pub struct Codecs {
pub:
	json fn (&string) !Example = missing_json
	markdown fn (&string) !editpredictionspec.ExampleSpec = missing_markdown
	path_unicode utilpaths.UnicodeHooks
}
fn missing_json(_ &string) !Example { return error('connect the full flattened Example JSON codec') }
fn missing_markdown(_ &string) !editpredictionspec.ExampleSpec { return error('connect ExampleSpec::from_markdown') }
pub struct FilesystemHost { pub: codecs Codecs }
pub fn (host &FilesystemHost) format_path_debug(path &string) string {
	return debug_path(path, host.codecs.path_unicode)
}
pub fn (mut host FilesystemHost) read_stdin() !string {
	mut input := os.stdin()
	bytes := io.read_all(reader: input)!
	text := bytes.bytestr()
	if !utf8.validate_str(text) { return error('stdin is not UTF-8') }
	return text
}
pub fn (mut host FilesystemHost) read_file(path &string) !string {
	text := os.read_file(*path)!
	if !utf8.validate_str(text) { return error('file is not UTF-8') }
	return text
}
pub fn (mut host FilesystemHost) decode_json(content &string) !Example { return host.codecs.json(content) }
pub fn (mut host FilesystemHost) parse_markdown_spec(content &string) !editpredictionspec.ExampleSpec { return host.codecs.markdown(content) }

fn native_style() pathcomponents.PathStyle { $if windows { return .windows } $else { return .unix } }
fn file_name(path &string) ?string {
	mut parts := pathcomponents.new_components(native_style(), path)
	part := parts.next_back() or { return none }
	if part.kind != .normal { return none }
	return part.as_os_str(native_style())
}
fn stem_and_extension(path &string) (string, ?string) {
	name := file_name(path) or { panic('called Option::unwrap() on a None value: file_stem') }
	if dot := name.last_index('.') {
		if dot > 0 { return name[..dot], name[dot + 1..] }
	}
	return name.clone(), none
}
fn path_equal_stdin(path &string) bool {
	mut parts := pathcomponents.new_components(native_style(), path)
	first := parts.next() or { return false }
	if first.kind != .normal || first.as_os_str(native_style()) != '-' { return false }
	return parts.next() == none
}
fn debug_path(path &string, unicode utilpaths.UnicodeHooks) string {
	style := if native_style() == .windows { utilpaths.PathStyle.windows } else { utilpaths.PathStyle.unix }
	return utilpaths.debug_os_string(path, style, unicode)
}
fn rust_lines(text &string) []string {
	mut lines := []string{}
	mut start := 0
	for index in 0 .. text.len {
		if (*text)[index] == `\n` {
			end := if index > start && (*text)[index - 1] == `\r` { index - 1 } else { index }
			lines << (*text)[start..end]
			start = index + 1
		}
	}
	if start < text.len { lines << (*text)[start..] }
	return lines
}
pub fn read_example_files(inputs &[]string, mut host ExampleHost) []Example {
	return read_example_files_checked(inputs, mut host) or { panic(err) }
}
// The checked form makes the source's fail-fast error messages reviewable;
// the original public entry point above still panics on a failed batch input.
pub fn read_example_files_checked(inputs &[]string, mut host ExampleHost) ![]Example {
	mut examples := []Example{}
	for index in 0 .. inputs.len {
		path := &(*inputs)[index]
		stdin := path_equal_stdin(path)
		content := if stdin { host.read_stdin() or { return error('Failed to read from stdin') } }
			else { host.read_file(path) or { return error('Failed to read path: ${host.format_path_debug(path)}') } }
		filename, extension := stem_and_extension(path)
		ext := if stdin { 'jsonl' } else { extension or { return error('${*path} should have an extension') } }
		match ext {
			'json' {
				mut example := host.decode_json(&content) or { return error('Failed to parse example file: ${*path}\n${err}') }
				if example.spec.name.len == 0 { example.spec.name = filename.clone() }
				examples << example
			}
			'jsonl' {
				lines := rust_lines(&content)
				for line_index in 0 .. lines.len {
					mut example := host.decode_json(&lines[line_index]) or { return error('Failed to parse example on ${*path}:${line_index + 1}\n${err}') }
					if example.spec.name.len == 0 { example.spec.name = '${filename}-${line_index}' }
					examples << example
				}
			}
			'md' {
				mut example := parse_markdown_example(&content, mut host)!
				if example.spec.name.len == 0 { example.spec.name = filename.clone() }
				examples << example
			}
			else { return error('${*path} has invalid example extension `${ext}`') }
		}
	}
	return examples
}
fn compare_examples(a &Example, b &Example) int {
	if a.spec.repository_url < b.spec.repository_url { return -1 }
	if a.spec.repository_url > b.spec.repository_url { return 1 }
	if a.spec.revision > b.spec.revision { return -1 }
	if a.spec.revision < b.spec.revision { return 1 }
	return 0
}
pub fn sort_examples_by_repo_and_rev(mut examples []Example) {
	// Move records through a temporary array; equal keys stay in source order.
	mut sorted := []Example{cap: examples.len}
	for examples.len > 0 { insert_sorted(mut sorted, examples.pop_left()) }
	for sorted.len > 0 { examples << sorted.pop_left() }
}
fn insertion_index(examples &[]Example, item &Example) int {
	for index in 0 .. examples.len {
		if compare_examples(&(*examples)[index], item) > 0 { return index }
	}
	return examples.len
}
fn insert_sorted(mut examples []Example, item Example) {
	position := insertion_index(&examples, &item)
	examples.insert(position, item)
}
pub struct ExampleGroup implements Owned { pub mut: examples []Example }
pub struct ExampleGroups implements Owned, Drop { pub mut: items []ExampleGroup }
@[markused]
fn (mut groups ExampleGroups) drop() { unsafe { groups.items.free() } }
fn group_index(groups &[]ExampleGroup, repository &string) int {
	for index in 0 .. groups.len {
		if (*groups)[index].examples[0].spec.repository_url == *repository { return index }
	}
	return -1
}
fn append_group(mut groups []ExampleGroup, mut ungrouped []Example, example Example) {
	if example.spec.repository_url.len == 0 {
		ungrouped << example
	} else {
		position := group_index(&groups, &example.spec.repository_url)
		if position < 0 { groups << ExampleGroup{examples: [example]} }
		else { groups[position].examples << example }
	}
}
pub fn group_examples_by_repo(examples []Example) ExampleGroups {
	mut owned := examples
	mut groups := []ExampleGroup{}
	mut ungrouped := []Example{}
	for owned.len > 0 { append_group(mut groups, mut ungrouped, owned.pop_left()) }
	for ungrouped.len > 0 { groups << ExampleGroup{examples: [ungrouped.pop_left()]} }
	unsafe { owned.free() }
	return ExampleGroups{items: groups}
}
pub fn parse_markdown_example(input &string, mut host ExampleHost) !Example {
	spec := host.parse_markdown_spec(input)!
	return Example{spec: spec}
}
