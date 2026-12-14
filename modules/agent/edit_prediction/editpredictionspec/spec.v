// SPDX-License-Identifier: GPL-3.0-or-later
module editpredictionspec

import sync.arc
import encoding.utf8
import strconv
import strings
import modules.agent.edit_prediction.unifieddiff
import modules.agent.edit_prediction.predictiondatacollection

pub const cursor_position_marker = unifieddiff.cursor_position_marker
pub const inline_cursor_marker = unifieddiff.inline_cursor_marker
pub const reasoning_heading = 'Reasoning'
pub const uncommitted_diff_heading = 'Uncommitted Diff'
pub const recently_opened_files_heading = 'Recently Opened Files'
pub const recently_viewed_files_heading = 'Recently Viewed Files'
pub const edit_history_heading = 'Edit History'
pub const cursor_position_heading = 'Cursor Position'
pub const expected_patch_heading = 'Expected Patch'
pub const rejected_patch_heading = 'Rejected Patch'
pub const accepted_prediction_marker = '// User accepted prediction:'

pub enum EditPredictionRating { positive negative }

pub struct RecentFile implements IClone {
pub:
	path arc.Arc[string]
	cursor_position ?u64
}

pub struct HumanFeedback implements IClone {
pub:
	message string
}

pub struct TelemetrySource implements IClone {
pub:
	request_id string
	device_id string
	time string
	rejection_reason string
	was_shown bool
}

pub struct ExampleSpec implements IClone {
pub mut:
	name string
	repository_url string
	revision string
	tags []string
	reasoning ?string
	uncommitted_diff string
	recently_opened_files []RecentFile
	recently_viewed_files []RecentFile
	uncommitted_diff_contains_edit_history bool
	cursor_path arc.Arc[string]
	cursor_position string
	edit_history string
	expected_patches []string
	rejected_patch ?string
	telemetry ?TelemetrySource
	human_feedback []HumanFeedback
	rating ?EditPredictionRating
}

pub fn new_spec() ExampleSpec {
	return ExampleSpec{cursor_path: arc.new(''.to_owned())}
}

pub struct FrontMatter implements IClone {
pub:
	repository_url string
	revision string
	tags []string
	uncommitted_diff_requires_edit_history_rollback bool
}

// Cow's borrowed serialization form keeps the original strings alive. Parsing
// uses FrontMatter, whose independently owned strings can enter ExampleSpec.
pub struct FrontMatterView['a] {
pub:
	repository_url &'a string
	revision &'a string
	tags &'a []string
	uncommitted_diff_requires_edit_history_rollback bool
}

pub fn (spec &'a ExampleSpec) front_matter['a]() FrontMatterView['a] {
	return FrontMatterView['a]{&spec.repository_url, &spec.revision, &spec.tags,
		spec.uncommitted_diff_contains_edit_history}
}

pub fn is_false(value &bool) bool { return !*value }

pub fn write_path_list(mut markdown strings.Builder, heading &string, files &[]RecentFile) {
	if files.len == 0 { return }
	markdown.writeln('## ${*heading}\n\n```')
	for index in 0 .. files.len {
		file := &(*files)[index]
		markdown.write_string(*file.path.get())
		if position := file.cursor_position { markdown.write_string('\t${position}') }
		markdown.write_u8(`\n`)
	}
	markdown.writeln('```\n')
}

fn rust_trim(text &string) string {
	mut start := 0
	mut end := text.len
	for ch in text.runes() { if !utf8.is_space(ch) { break }; start += ch.str().len }
	for ch in text.runes().reverse() { if !utf8.is_space(ch) { break }; end -= ch.str().len }
	if start >= end { return ''.to_owned() }
	return (*text)[start..end]
}

fn rust_trim_start(text &string) string {
	mut start := 0
	for ch in text.runes() { if !utf8.is_space(ch) { break }; start += ch.str().len }
	return (*text)[start..]
}

pub fn parse_path_list(text &string) []RecentFile {
	mut output := []RecentFile{}
	for raw in text.split_into_lines() {
		line := rust_trim(&raw)
		if line.len == 0 { continue }
		mut path := line.clone()
		mut cursor := ?u64(none)
		if index := line.last_index('\t') {
			path = line[..index]
			position := line[index + 1..]
			mut valid := position.len > 0
			for i, byte in position {
				if byte == `+` && i == 0 && position.len > 1 { continue }
				if byte < `0` || byte > `9` { valid = false; break }
			}
			if valid {
				digits := if position.starts_with('+') { position[1..] } else { position.clone() }
				if value := strconv.parse_uint(digits, 10, 64) { cursor = value }
			}
		}
		output << RecentFile{arc.new(path), cursor}
	}
	return output
}

pub fn (spec &ExampleSpec) filename() string {
	return spec_filename(spec)
}

fn spec_filename(spec &ExampleSpec) string {
	mut output := strings.new_builder(spec.name.len)
	for ch in spec.name.runes() {
		if ch in [` `, `:`, `~`, `^`, `?`, `*`, `[`, `\\`, `@`, `{`, `/`, `<`, `>`, `|`, `"`] {
			output.write_u8(`-`)
		} else { output.write_string(ch.str()) }
	}
	return output.str()
}

fn fenced(mut markdown strings.Builder, info &string, text &string) {
	markdown.writeln('```${*info}')
	markdown.write_string(*text)
	if !text.ends_with('\n') { markdown.write_u8(`\n`) }
	markdown.writeln('```\n')
}

pub fn (spec &ExampleSpec) to_markdown() string {
	return spec_markdown(spec)
}

fn spec_markdown(spec &ExampleSpec) string {
	view := spec.front_matter()
	front := encode_front_matter(&view)
	diff := 'diff'
	mut markdown := strings.new_builder(512)
	markdown.writeln('+++')
	markdown.write_string(front)
	if !front.ends_with('\n') { markdown.write_u8(`\n`) }
	markdown.writeln('+++\n')
	markdown.writeln('# ${spec.name}\n')
	if reasoning := spec.reasoning {
		markdown.writeln('## ${reasoning_heading}\n')
		markdown.write_string(reasoning)
		if !reasoning.ends_with('\n') { markdown.write_u8(`\n`) }
		markdown.write_u8(`\n`)
	}
	if spec.uncommitted_diff.len > 0 {
		markdown.writeln('## ${uncommitted_diff_heading}\n')
		fenced(mut markdown, &diff, &spec.uncommitted_diff)
	}
	write_path_list(mut markdown, &recently_opened_files_heading, &spec.recently_opened_files)
	write_path_list(mut markdown, &recently_viewed_files_heading, &spec.recently_viewed_files)
	markdown.writeln('## ${edit_history_heading}\n')
	if spec.edit_history.len == 0 { markdown.writeln('(No edit history)\n') }
	else { fenced(mut markdown, &diff, &spec.edit_history) }
	markdown.writeln('## ${cursor_position_heading}\n')
	fenced(mut markdown, spec.cursor_path.get(), &spec.cursor_position)
	markdown.writeln('## ${expected_patch_heading}\n')
	for index in 0 .. spec.expected_patches.len {
		fenced(mut markdown, &diff, &spec.expected_patches[index])
	}
	if rejected := spec.rejected_patch {
		markdown.writeln('## ${rejected_patch_heading}\n')
		fenced(mut markdown, &diff, &rejected)
	}
	return markdown.str()
}

enum Section { start uncommitted_diff recently_opened_files recently_viewed_files edit_history cursor_position expected_patch rejected_patch other }

pub struct MarkdownBackend {
pub:
	parse fn (&string) ![]MarkdownEvent = missing_markdown
}

fn missing_markdown(_ &string) ![]MarkdownEvent {
	return error('editpredictionspec: connect pulldown-cmark Parser::new with all extension options disabled')
}

pub fn from_markdown(input &string, backend &MarkdownBackend) !ExampleSpec {
	mut spec := new_spec()
	mut content := input.clone()
	if content.starts_with('+++\n') {
		rest := content[4..]
		if split := rest.index('+++\n') {
			front := rest[..split]
			if data := decode_front_matter(&front) {
				spec.repository_url = data.repository_url.clone()
				spec.revision = data.revision.clone()
				spec.tags = data.tags.clone()
				spec.uncommitted_diff_contains_edit_history = data.uncommitted_diff_requires_edit_history_rollback
			}
			after := rest[split + 4..]
			content = rust_trim_start(&after)
		}
	}
	events := backend.parse(&content)!
	mut text := ''.to_owned()
	mut block_info := ''.to_owned()
	mut current := Section.start
	mut next_edit_predicted := false
	for index in 0 .. events.len {
		event := &events[index]
		if event.kind == .text { text += event.text }
		else if event.kind == .end && event.end_tag.kind == .heading {
			level := event.end_tag.level
			if level == 1 { spec.name = text.clone(); text = ''.to_owned() }
			else if level == 2 {
				title := text.to_lower()
				text = ''.to_owned()
				current = match title {
					'uncommitted diff' { .uncommitted_diff }
					'recently opened files' { .recently_opened_files }
					'recently viewed files' { .recently_viewed_files }
					'edit history' { .edit_history }
					'cursor position' { .cursor_position }
					'expected patch' { .expected_patch }
					'rejected patch' { .rejected_patch }
					else { .other }
				}
			} else if level == 3 || level == 4 { text = ''.to_owned() }
			else { return error('Unexpected heading level: h${level}') }
		} else if event.kind == .start && event.tag.kind == .code_block {
			if current == .edit_history && rust_trim(&text) == accepted_prediction_marker { next_edit_predicted = true }
			text = ''.to_owned()
			if !event.tag.code_fenced { return error('Unexpected indented codeblock') }
			block_info = event.tag.code_info.clone()
		} else if event.kind == .start {
			text = ''.to_owned()
			block_info = ''.to_owned()
		} else if event.kind == .end && event.end_tag.kind == .code_block {
			match current {
				.uncommitted_diff { spec.uncommitted_diff = text.clone(); text = ''.to_owned() }
				.recently_opened_files { spec.recently_opened_files = parse_path_list(&text); text = ''.to_owned() }
				.recently_viewed_files { spec.recently_viewed_files = parse_path_list(&text); text = ''.to_owned() }
				.edit_history {
					if next_edit_predicted { spec.edit_history += '${accepted_prediction_marker}\n'; next_edit_predicted = false }
					spec.edit_history += text
					text = ''.to_owned()
				}
				.cursor_position { spec.cursor_path = arc.new(rust_trim(&block_info)); spec.cursor_position = text.clone(); text = ''.to_owned() }
				.expected_patch { spec.expected_patches << text.clone(); text = ''.to_owned() }
				.rejected_patch { spec.rejected_patch = text.clone(); text = ''.to_owned() }
				else {}
			}
		}
	}
	if spec.cursor_path.get().len == 0 || spec.cursor_position.len == 0 { return error('Missing cursor position codeblock') }
	return spec
}

pub fn (spec &ExampleSpec) cursor_excerpt() !(string, u64) {
	return spec_cursor_excerpt(spec)
}

fn spec_cursor_excerpt(spec &ExampleSpec) !(string, u64) {
	input := &spec.cursor_position
	if inline_offset := input.index(inline_cursor_marker) {
		return (*input)[..inline_offset] + (*input)[inline_offset + inline_cursor_marker.len..], u64(inline_offset)
	}
	marker_offset := input.index(cursor_position_marker) or { return error('missing [CURSOR_POSITION] marker') }
	before := (*input)[..marker_offset]
	marker_line_start := (before.last_index('\n') or { -1 }) + 1
	after := (*input)[marker_line_start..]
	marker_line_end := if relative_end := after.index('\n') { marker_line_start + relative_end + 1 } else { input.len }
	marker_line := (*input)[marker_line_start..marker_line_end].trim_right('\n')
	mut cursor_column := 0
	if caret := marker_line.index('^') { cursor_column = caret }
	else if less_than := marker_line.index('<') {
		cursor_column = less_than
		mut offset := 0
		for ch in marker_line.runes() { if !utf8.is_space(ch) { cursor_column = offset; break }; offset += ch.str().len }
	} else { return error("cursor position marker line must contain '^' or '<' before [CURSOR_POSITION]") }
	excerpt := ((*input)[..marker_line_start] + (*input)[marker_line_end..]).trim_right('\n')
	cursor_line_end := if marker_line_start > 0 { marker_line_start - 1 } else { 0 }
	assert cursor_line_end <= excerpt.len
	prefix := excerpt[..cursor_line_end]
	cursor_line_start := (prefix.last_index('\n') or { -1 }) + 1
	return excerpt, u64(cursor_line_start + cursor_column)
}

pub fn (mut spec ExampleSpec) set_cursor_excerpt(excerpt &string, cursor_offset u64, line_comment_prefix &string) {
	assert cursor_offset <= u64(excerpt.len)
	spec.cursor_position = predictiondatacollection.format_cursor_excerpt(excerpt, uint(cursor_offset), line_comment_prefix)
}

pub struct PatchCursor implements IClone {
pub:
	patch string
	cursor_offset ?int
}

pub fn (spec &ExampleSpec) expected_patches_with_cursor_positions() []PatchCursor {
	return spec_expected_patches(spec)
}

fn spec_expected_patches(spec &ExampleSpec) []PatchCursor {
	mut output := []PatchCursor{}
	for index in 0 .. spec.expected_patches.len {
		patch, cursor := unifieddiff.extract_cursor_from_patch(&spec.expected_patches[index])
		output << PatchCursor{patch, cursor}
	}
	return output
}

pub fn (mut spec ExampleSpec) set_expected_patches_with_cursor_positions(patches []PatchCursor) {
	set_spec_expected_patches(mut spec, patches)
}

fn set_spec_expected_patches(mut spec ExampleSpec, patches []PatchCursor) {
	mut output := []string{}
	for index in 0 .. patches.len {
		item := &patches[index]
		mut cursor := ?int(none)
		if value := item.cursor_offset { cursor = int(value) }
		output << unifieddiff.encode_cursor_in_patch(&item.patch, cursor)
	}
	spec.expected_patches = output
}
