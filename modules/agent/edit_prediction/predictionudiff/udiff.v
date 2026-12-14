// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/edit_prediction/src/udiff.rs.
module predictionudiff

import sync.arc
import modules.agent.edit_prediction.unifieddiff

pub const inline_cursor_sentinel = '\ufdd0'
pub type ByteRange = unifieddiff.Range
pub type Hunk = unifieddiff.Hunk
pub type FileStatus = unifieddiff.FileStatus
pub type DiffLine = unifieddiff.DiffLine
pub type HunkLocation = unifieddiff.HunkLocation

pub struct BufferHandle { pub: id int }
pub enum Bias { before after }
pub struct Anchor { pub: buffer_id int offset int bias Bias }
pub struct AnchorRange { pub: start Anchor end Anchor }
pub struct AnchorEdit { pub: range AnchorRange text arc.Arc[string] }
pub struct TextEdit { pub: range ByteRange text arc.Arc[string] }
pub struct StringEdit { pub: range ByteRange text string }
pub struct PredictedCursorPosition { pub: anchor Anchor offset int }

pub struct BufferSnapshot {
pub:
	remote_id int
	text string
}
pub fn (buffer &BufferSnapshot) anchor_before(offset int) Anchor { return Anchor{buffer.remote_id, offset, .before} }
pub fn (buffer &BufferSnapshot) anchor_after(offset int) Anchor { return Anchor{buffer.remote_id, offset, .after} }
fn (buffer &BufferSnapshot) full_range() AnchorRange { return AnchorRange{buffer.anchor_before(0), buffer.anchor_after(buffer.text.len)} }

// language::text_diff remains a required typed sibling dependency; the source
// relies on its exact token/sub-line algorithm rather than a replacement edit.
pub struct Differ {
pub:
	callback fn (&string, &string) []TextEdit @[required]
}
pub struct ProjectPath { pub: path string }
pub struct ProjectFile { pub: is_project bool entry_id ?int }
pub interface Project {
mut:
	visible_worktree() ?int
	relative_path(path &string) ?string
	refresh_entries(worktree int, paths []string)
	find_project_path(path &string) ?ProjectPath
	open_buffer(path ProjectPath) !arc.Arc[BufferHandle]
	create_buffer() !arc.Arc[BufferHandle]
	snapshot(buffer &arc.Arc[BufferHandle]) BufferSnapshot
	delete_file(path ProjectPath) !
	buffer_file(buffer &arc.Arc[BufferHandle]) ProjectFile
	rename_entry(entry_id int, path ProjectPath) !
	edit_buffer(buffer &arc.Arc[BufferHandle], edits []AnchorEdit)
}

@[heap]
pub struct OpenedBuffers {
	positions map[string]int
	values []arc.Arc[BufferHandle]
}
struct BufferEntries {
mut:
	entries map[string]arc.Arc[BufferHandle]
}
pub fn opened_buffers(entries map[string]arc.Arc[BufferHandle]) OpenedBuffers {
	// Move the input into a mutable aggregate, then release each original map
	// handle after retaining it in stable array storage for borrowed lookup.
	mut owned := BufferEntries{entries: entries}
	mut positions := map[string]int{}
	mut values := []arc.Arc[BufferHandle]{cap: owned.entries.len}
	for path in owned.entries.keys() {
		positions[path.clone()] = values.len
		values << owned.entries[path].clone()
		owned.entries.delete(path)
	}
	return OpenedBuffers{positions, values}
}
pub fn (opened &'a OpenedBuffers) get['a](path &string) ?&'a arc.Arc[BufferHandle] {
	index := opened.positions[*path] or { return none }
	return &opened.values[index]
}
pub fn (opened &OpenedBuffers) clone() OpenedBuffers {
	mut values := []arc.Arc[BufferHandle]{cap: opened.values.len}
	for index in 0 .. opened.values.len { values << opened.values[index].clone() }
	return OpenedBuffers{opened.positions.clone(), values}
}
pub struct BufferIterator['a] {
	owner &'a OpenedBuffers
mut:
	index int
}
pub fn (opened &'a OpenedBuffers) buffers['a]() BufferIterator['a] {
	return BufferIterator['a]{owner: opened}
}
pub fn (mut iterator BufferIterator['a]) next['a]() ?&'a arc.Arc[BufferHandle] {
	if iterator.index >= iterator.owner.values.len { return none }
	index := iterator.index
	iterator.index++
	return &iterator.owner.values[index]
}

fn first_snapshot['a](snapshots &'a []BufferSnapshot) &'a BufferSnapshot { return &(*snapshots)[0] }
fn first_buffer['a](buffers &'a []arc.Arc[BufferHandle]) &'a arc.Arc[BufferHandle] { return &(*buffers)[0] }

pub struct Prediction {
pub:
	buffer arc.Arc[BufferHandle]
	snapshot BufferSnapshot
	edits []AnchorEdit
	cursor_position ?PredictedCursorPosition
}
pub struct PredictionResult {
mut:
	items []Prediction
}
pub fn (result &PredictionResult) is_none() bool { return result.items.len == 0 }
pub fn (mut result PredictionResult) take() ?Prediction {
	if result.items.len == 0 { return none }
	// Materialize the owned payload before wrapping it. An explicit option
	// type also keeps array.pop's lowering independent of other imported types.
	prediction := result.items.pop()
	return ?Prediction(prediction)
}

pub fn prediction_edits_for_single_file_diff(diff &string, mut project Project, differ &Differ) !PredictionResult {
	mut parser := unifieddiff.new_diff_parser(diff)
	mut path := ''.to_owned()
	mut target := []arc.Arc[BufferHandle]{}
	mut snapshots := []BufferSnapshot{}
	mut edits := []AnchorEdit{}
	mut cursor := ?PredictedCursorPosition(none)
	for {
		step := parser.next()!
		event := step.get_event() or { break }
		if event.kind == .hunk {
			if event.status != .modified { return error('V4 edit predictions only support modifying existing files') }
			if target.len > 0 {
				if path != event.path { return error('V4 edit predictions only support one file') }
			} else {
				project_path := project.find_project_path(&event.path) or { return error('no such path: ${event.path}') }
				buffer := project.open_buffer(project_path)!
				snapshot := project.snapshot(&buffer)
				path = event.path.clone()
				target << buffer
				snapshots << snapshot
			}
			snapshot := first_snapshot(&snapshots)
			mut hunk := event.hunk.clone()
			for mut edit in hunk.edits { edit.text = edit.text.replace(unifieddiff.inline_cursor_marker, inline_cursor_sentinel) }
			ranges := [snapshot.full_range()]
			resolved := resolve_hunk_edits_in_buffer(hunk, snapshot, &ranges, event.status, differ)!
			for edit in resolved {
				if marker_offset := edit.text.get().index(inline_cursor_sentinel) {
					if cursor == none { cursor = PredictedCursorPosition{snapshot.anchor_before(edit.range.start.offset), marker_offset} }
					text := edit.text.get().replace(inline_cursor_sentinel, '')
					if edit.range.start.offset != edit.range.end.offset || text.len > 0 {
						edits << AnchorEdit{edit.range, arc.new(text)}
					}
				} else { edits << AnchorEdit{edit.range, edit.text.clone()} }
			}
		} else if event.renamed_to != none { return error('V4 edit predictions do not support renames') }
	}
	if target.len == 0 { return PredictionResult{} }
	return PredictionResult{items: [Prediction{target.pop(), snapshots.pop(), edits, cursor}]}
}

pub fn apply_diff(diff &string, mut project Project, differ &Differ) !OpenedBuffers {
	worktree := project.visible_worktree() or { return error('project has no worktree') }
	mut paths := []string{}
	for line in diff.split_into_lines() {
		parsed := unifieddiff.parse_diff_line(&line)
		if parsed.kind == .old_path && parsed.text != '/dev/null' { paths << parsed.text.clone() }
	}
	refresh_worktree_entries(worktree, &paths, mut project)!
	mut included := map[string]arc.Arc[BufferHandle]{}
	mut current := []arc.Arc[BufferHandle]{}
	mut edits := []AnchorEdit{}
	mut parser := unifieddiff.new_diff_parser(diff)
	for {
		step := parser.next()!
		event := step.get_event() or { break }
		if event.kind == .hunk {
			if event.status == .deleted {
				if project_path := project.find_project_path(&event.path) { project.delete_file(project_path)! }
				continue
			}
			if current.len == 0 {
				if event.path in included {
					current << included[event.path].clone()
				} else {
					buffer := if event.status == .created {
						project.create_buffer()!
					} else {
						project_path := project.find_project_path(&event.path) or { return error('no such path: ${event.path}') }
						project.open_buffer(project_path)!
					}
					included[event.path.clone()] = buffer.clone()
					current << buffer
				}
			}
			snapshot := project.snapshot(first_buffer(&current))
			ranges := [snapshot.full_range()]
			edits << resolve_hunk_edits_in_buffer(event.hunk.clone(), &snapshot, &ranges, event.status, differ)!
		} else {
			if current.len == 0 { return error('Got a FileEnd event before an Hunk event') }
			buffer := current.pop()
			if renamed := event.renamed_to {
				new_path := project.find_project_path(&renamed) or { return error('Failed to find worktree for new path: ${renamed}') }
				file := project.buffer_file(&buffer)
				if !file.is_project { panic('Wrong file type') }
				entry_id := file.entry_id or { panic('missing entry id') }
				project.rename_entry(entry_id, new_path)!
			}
			// Transfer the complete pending edit vector before processing next file.
			pending := edits
			edits = []AnchorEdit{}
			project.edit_buffer(&buffer, pending)
		}
	}
	return opened_buffers(included)
}

fn without_first_component(path &string) string {
	mut components := []string{}
	for component in path.split('/') { if component != '' && component != '.' { components << component.clone() } }
	if path.starts_with('/') || path.starts_with('./') { return components.join('/') }
	if components.len == 0 { return '' }
	return components[1..].join('/')
}
pub fn refresh_worktree_entries(worktree int, paths &[]string, mut project Project) ! {
	mut relatives := []string{}
	for path in paths {
		if relative := project.relative_path(path) { relatives << relative }
		without_root := without_first_component(path)
		if relative := project.relative_path(&without_root) { relatives << relative }
	}
	if relatives.len > 0 { project.refresh_entries(worktree, relatives) }
}

pub fn edits_for_diff(content &string, diff &string, differ &Differ) ![]StringEdit {
	mut parser := unifieddiff.new_diff_parser(diff)
	mut result := []StringEdit{}
	for {
		step := parser.next()!
		event := step.get_event() or { break }
		if event.kind == .file_end { continue }
		mut hunk := event.hunk.clone()
		if hunk.context.len == 0 { return []StringEdit{} }
		candidates := unifieddiff.find_context_candidates(content, mut hunk)
		context_offset := unifieddiff.disambiguate_by_line_number(&candidates, hunk.start_line,
			fn [content] (offset int) u32 { return u32(content[..offset].count('\n')) }) or { return []StringEdit{} }
		for edit in hunk.edits {
			old := content[context_offset + edit.range.start..context_offset + edit.range.end]
			inner_edits := differ.callback(&old, &edit.text)
			for inner in inner_edits {
				result << StringEdit{ByteRange{context_offset + edit.range.start + inner.range.start,
					context_offset + edit.range.start + inner.range.end}, inner.text.get().clone()}
			}
		}
	}
	return result
}

pub fn resolve_hunk_edits_in_buffer(hunk Hunk, buffer &BufferSnapshot, ranges &[]AnchorRange,
	status FileStatus, differ &Differ) ![]AnchorEdit {
	mut owned_hunk := hunk
	mut context_offset := 0
	if status != .created && owned_hunk.context.len > 0 {
		mut candidates := []int{}
		for range in ranges {
			text := buffer.text[range.start.offset..range.end.offset]
			for offset in unifieddiff.find_context_candidates(&text, mut owned_hunk) { candidates << range.start.offset + offset }
		}
		context_offset = unifieddiff.disambiguate_by_line_number(&candidates, owned_hunk.start_line,
			fn [buffer] (offset int) u32 { return u32(buffer.text[..offset].count('\n')) }) or {
			if candidates.len == 0 { return error('Failed to match context:\n\n```\n${owned_hunk.context}```\n') }
			return error('Context is not unique enough:\n${owned_hunk.context}')
		}
	}
	for edit in owned_hunk.edits {
		if edit.range.end > buffer.text.len { return error('Edit range ${edit.range} exceeds buffer length') }
	}
	mut result := []AnchorEdit{}
	for edit in owned_hunk.edits {
		old := buffer.text[context_offset + edit.range.start..context_offset + edit.range.end]
		inner_edits := differ.callback(&old, &edit.text)
		for inner in inner_edits {
			result << AnchorEdit{AnchorRange{buffer.anchor_after(context_offset + edit.range.start + inner.range.start),
				buffer.anchor_before(context_offset + edit.range.start + inner.range.end)}, inner.text.clone()}
		}
	}
	return result
}

pub fn apply_diff_to_string(diff &string, text &string) !string { return unifieddiff.apply_diff_to_string(diff, text) }
pub fn apply_diff_to_string_with_hunk_offset(diff &string, text &string) !(string, ?int) { return unifieddiff.apply_diff_to_string_with_hunk_offset(diff, text) }
pub fn strip_diff_metadata(diff &string) string { return unifieddiff.strip_diff_metadata(diff) }
pub fn strip_diff_path_prefix['a](diff &'a string, prefix &string) unifieddiff.CowText['a] { return unifieddiff.strip_diff_path_prefix(diff, prefix) }
