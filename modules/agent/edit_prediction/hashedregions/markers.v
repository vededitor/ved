// SPDX-License-Identifier: GPL-3.0-or-later
module hashedregions

import sync.arc
import modules.agent.edit_prediction.multiregion
import modules.agent.edit_prediction.zetaprompt

pub fn marker_tag(id &string) string {
	return own_text('${marker_tag_prefix}${*id}${marker_tag_suffix}')
}

pub fn build_marker_table(input &zetaprompt.Zeta2PromptInput) []SnippetMarkers {
	return build_marker_table_with_filter(input, include_all_sources)
}
fn include_all_sources(_ zetaprompt.ContextSource) bool { return true }

pub fn build_editable_marker_table(input &zetaprompt.Zeta2PromptInput) []SnippetMarkers {
	return build_marker_table_with_filter(input, is_hash_region_editable_context_source)
}

pub fn is_hash_region_editable_context_source(context_source zetaprompt.ContextSource) bool {
	return context_source in [.current_file, .edit_history]
}

fn build_marker_table_with_filter(input &zetaprompt.Zeta2PromptInput, include_source fn (zetaprompt.ContextSource) bool) []SnippetMarkers {
	mut used_ids := map[string]bool{}
	mut snippets := []SnippetMarkers{}.clone()
	if files := input.related_files {
		for file_ix in 0 .. files.len {
			for excerpt_ix in 0 .. files[file_ix].excerpts.len {
				excerpt := &files[file_ix].excerpts[excerpt_ix]
				if include_source(excerpt.context_source) {
					snippets << SnippetMarkers{ file_ix: file_ix, excerpt_ix: excerpt_ix, markers: assign_tags(excerpt.text.get(), mut used_ids) }
				}
			}
		}
	}
	return snippets
}

pub fn markers_for_text(text &string) []Marker {
	mut used_ids := map[string]bool{}
	return assign_tags(text, mut used_ids)
}

fn assign_tags(text &string, mut used_ids map[string]bool) []Marker {
	offsets := multiregion.compute_marker_offsets_v0618(text)
	mut markers := []Marker{}.clone()
	for i, offset in offsets {
		// The final marker has no following block. Hashing its preceding block
		// intentionally collides with the previous tag, then reseeding resolves it.
		start := if i+1 < offsets.len { offset } else if i == 0 { 0 } else { offsets[i-1] }
		end := if i+1 < offsets.len { offsets[i+1] } else { offset }
		block := text_slice(text, start, end)
		markers << Marker{ id: unique_tag_id(&block, mut used_ids), offset: offset }
	}
	return markers
}

fn unique_tag_id(content &string, mut used_ids map[string]bool) string {
	mut seed := u64(0)
	for {
		id := encode_tag_id(hash_with_seed(content, seed))
		if id !in used_ids {
			used_ids[id.clone()] = true
			return own_text(id)
		}
		seed++
	}
	return ''.to_owned()
}

// FNV-1a, with eight little-endian seed bytes folded in before the content.
fn hash_with_seed(content &string, seed u64) u64 {
	mut hash := u64(0xcbf29ce484222325)
	for i in 0 .. 8 {
		hash ^= u64(u8(seed >> (8 * i)))
		hash *= u64(0x100000001b3)
	}
	for i in 0 .. content.len {
		hash ^= u64((*content)[i])
		hash *= u64(0x100000001b3)
	}
	return hash
}

fn encode_tag_id(hash u64) string {
	mut result := OwnedText{}
	for i in 0 .. tag_id_len { result.text += base64_url_safe_alphabet[int((hash >> (6*i)) & 0x3f)].ascii_str() }
	return string(result.text).to_owned()
}

// Tags use the source's newline-delimited framing. A cursor on a shared block
// boundary belongs to the first block, and is inserted only once.
pub fn write_snippet_with_markers['a](mut output zetaprompt.TextBuffer, text &string, markers &[]Marker, cursor ?MarkerCursor['a]) {
	mut cursor_placed := false
	for i in 0 .. markers.len {
		if output.text.len > 0 && !output.text.ends_with('\n') { output.text += '\n' }
		output.text += marker_tag(&(*markers)[i].id)
		if i+1 < markers.len {
			output.text += '\n'
			offset := (*markers)[i].offset
			next_offset := (*markers)[i+1].offset
			block := text_slice(text, offset, next_offset)
			if location := cursor {
				if !cursor_placed && location.offset >= offset && location.offset <= next_offset {
					cursor_placed = true
					in_block := location.offset - offset
					output.text += text_slice(&block, 0, in_block)
					output.text += *location.marker
					output.text += text_slice(&block, in_block, block.len)
					continue
				}
			}
			output.text += block
		}
	}
}

pub fn extract_marker_span(text &string) !MarkerSpan {
	span := extract_marker_span_allow_same(text)!
	if span.start_id == span.end_id { return error('start and end markers are the same (marker ${span.start_id})') }
	return span
}

pub fn extract_marker_span_allow_same(text &string) !MarkerSpan {
	first_start := text.index(marker_tag_prefix) or { return error('no start marker found in output') }
	first_id_start := first_start + marker_tag_prefix.len
	first_tail := text_slice(text, first_id_start, text.len)
	first_id_end := first_id_start + (first_tail.index(marker_tag_suffix) or { return error('malformed start marker tag') })
	last_start := text.last_index(marker_tag_prefix) or { return error('no end marker found in output') }
	if last_start == first_start { return error('output span must be bounded by two marker tags') }
	last_id_start := last_start + marker_tag_prefix.len
	last_tail := text_slice(text, last_id_start, text.len)
	last_id_end := last_id_start + (last_tail.index(marker_tag_suffix) or { return error('malformed end marker tag') })
	mut content_start := first_id_end + marker_tag_suffix.len
	if content_start < text.len && (*text)[content_start] == `\n` { content_start++ }
	content := text_slice(text, content_start, max_int(last_start, content_start))
	return MarkerSpan{ start_id: text_slice(text, first_id_start, first_id_end), end_id: text_slice(text, last_id_start, last_id_end), content: multiregion.strip_marker_tags(&content) }
}

pub fn marker_table_for_excerpt['a](table &'a []SnippetMarkers, file_ix int, excerpt_ix int) ?MarkerView['a] {
	for i in 0 .. table.len {
		if (*table)[i].file_ix == file_ix && (*table)[i].excerpt_ix == excerpt_ix {
			guard := arc.new((*table)[i].markers.clone())
			return MarkerView['a]{ table: table_reference(table), guard: guard }
		}
	}
	return none
}

fn common_prefix_suffix(a &string, b &string) (int, int) {
	mut prefix := 0
	for prefix < a.len && prefix < b.len && (*a)[prefix] == (*b)[prefix] { prefix++ }
	max_suffix := min_int(a.len-prefix, b.len-prefix)
	mut suffix := 0
	for suffix < max_suffix && (*a)[a.len-1-suffix] == (*b)[b.len-1-suffix] { suffix++ }
	return prefix, suffix
}

fn nearest_marker_id['a](markers &'a []Marker, cursor_offset ?int) &'a string {
	if markers.len == 0 { return &unknown_marker_id }
	cursor := cursor_offset or { 0 }
	mut nearest := 0
	mut distance := if (*markers)[0].offset >= cursor { (*markers)[0].offset-cursor } else { cursor-(*markers)[0].offset }
	for i in 1 .. markers.len {
		d := if (*markers)[i].offset >= cursor { (*markers)[i].offset-cursor } else { cursor-(*markers)[i].offset }
		if d < distance { nearest = i; distance = d }
	}
	return &(*markers)[nearest].id
}

// One block is bounded by two tags and has no output-end marker. A no-op uses
// the nearest marker twice; the changed span expands to the enclosing markers.
pub fn encode_from_old_and_new(old_text &string, new_text &string, markers &[]Marker, cursor_offset_in_new ?int, cursor_marker &string) !string {
	no_edit_id := nearest_marker_id(markers, cursor_offset_in_new)
	if *old_text == *new_text {
		tag := OwnedText{ text: marker_tag(no_edit_id) }
		result := OwnedText{ text: '${tag.text}${tag.text}' }
		return string(result.text).to_owned()
	}
	prefix, suffix := common_prefix_suffix(old_text, new_text)
	change_end := old_text.len - suffix
	mut start_ix := 0
	mut end_ix := max_int(markers.len-1, 0)
	for i in 0 .. markers.len { if (*markers)[i].offset <= prefix { start_ix = i } }
	for i in 0 .. markers.len { if (*markers)[i].offset >= change_end { end_ix = i; break } }
	if start_ix == end_ix {
		if end_ix < max_int(markers.len-1, 0) { end_ix++ } else if start_ix > 0 { start_ix-- }
	}
	if start_ix >= markers.len { return error('start marker out of range') }
	if end_ix >= markers.len { return error('end marker out of range') }
	new_start := (*markers)[start_ix].offset
	new_end := max_int(new_text.len-max_int(old_text.len-(*markers)[end_ix].offset, 0), 0)
	new_span := text_slice(new_text, new_start, new_end)
	mut result := OwnedText{ text: marker_tag(&(*markers)[start_ix].id)+'\n' }
	mut inserted := false
	if cursor := cursor_offset_in_new {
		if cursor >= new_start && cursor <= new_end {
			in_span := cursor-new_start
			result.text += text_slice(&new_span, 0, in_span)
			result.text += *cursor_marker
			result.text += text_slice(&new_span, in_span, new_span.len)
			inserted = true
		}
	}
	if !inserted { result.text += new_span }
	if !result.text.ends_with('\n') { result.text += '\n' }
	result.text += marker_tag(&(*markers)[end_ix].id)
	return string(result.text).to_owned()
}

fn table_reference['a](table &'a []SnippetMarkers) &'a []SnippetMarkers { return table }
