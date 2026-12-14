// SPDX-License-Identifier: GPL-3.0-or-later
module multiregion

import strings

// These scalar records replace internal Rust closures without allocating environments.
struct TagStyle implements Copy {
	relative bool
	anchor int
}

fn (style TagStyle) tag(index int) string {
	return if style.relative {
		marker_tag_relative(i64(index) - i64(style.anchor))
	} else {
		marker_tag(u64(index + 1))
	}
}

// The boundary callback borrows its caller's marker offsets for this invocation.
struct BoundaryResolver['a] {
	offsets &'a []int
	relative bool
	anchor int
}

fn (resolver &BoundaryResolver['a]) resolve['a](start_value i64, end_value i64) !ByteRange {
	if !resolver.relative {
		return absolute_boundary_range(resolver.offsets, u64(start_value), u64(end_value))
	}
	start_signed := i64(resolver.anchor) + start_value
	end_signed := i64(resolver.anchor) + end_value
	if start_signed < 0 || end_signed < 0 {
		return error('relative marker maps before first marker')
	}
	if u64(start_signed) >= u64(resolver.offsets.len) {
		return error('start marker number out of range')
	}
	if u64(end_signed) >= u64(resolver.offsets.len) {
		return error('end marker number out of range')
	}
    return ByteRange{ start: (*resolver.offsets)[int(start_signed)], end: (*resolver.offsets)[int(end_signed)] }
}

// Preserve unchanged prefix/suffix boundaries and proportionally map changed bytes.
fn map_boundary_offset(old_rel int, old_span_len int, new_span_len int, span_common_prefix int, span_common_suffix int) int {
	if old_rel <= span_common_prefix {
		return old_rel
	}
	if old_rel >= old_span_len - span_common_suffix {
		return new_span_len - (old_span_len - old_rel)
	}
	old_changed_len := int(saturating_sub(saturating_sub(u64(old_span_len), u64(span_common_prefix)), u64(span_common_suffix)))
	new_changed_len := int(saturating_sub(saturating_sub(u64(new_span_len), u64(span_common_prefix)), u64(span_common_suffix)))
	proportion := if old_changed_len == 0 {
		new_changed_len
	} else {
		// Rust multiplies native unsigned usize values. The product can exceed
		// the signed index range even when both spans and the quotient fit it.
		int(uint(old_rel - span_common_prefix) * uint(new_changed_len) / uint(old_changed_len))
	}
	return span_common_prefix + proportion
}

fn snap_to_line_start(text &string, offset int) int {
	bounded := floor_char_boundary(text, offset)
	if bounded >= text.len {
		return text.len
	}
	if bounded == 0 || (*text)[bounded - 1] == 10 {
		return bounded
	}
	for i in bounded .. text.len {
		if (*text)[i] == 10 {
			return floor_char_boundary(text, i + 1)
		}
	}
	return line_start_at_or_before(text, bounded)
}

// Byte-exact formats insert only marker tags and the optional cursor marker.
fn write_editable_with_markers_impl(mut output strings.Builder, editable_text &string, cursor_offset_in_editable int, cursor_marker &string, marker_offsets &[]int, style TagStyle) {
	mut cursor_placed := false
	for i, offset in marker_offsets {
		output.write_string(style.tag(i))
		if i + 1 < marker_offsets.len {
			next_offset := marker_offsets[i + 1]
			if !cursor_placed && cursor_offset_in_editable >= offset && cursor_offset_in_editable <= next_offset {
				cursor_placed = true
				append_slice(mut output, editable_text, offset, cursor_offset_in_editable)
				output.write_string(*cursor_marker)
				append_slice(mut output, editable_text, cursor_offset_in_editable, next_offset)
			} else {
				append_slice(mut output, editable_text, offset, next_offset)
			}
		}
	}
}

pub fn write_editable_with_markers_v0316(mut output strings.Builder, editable_text &string, cursor_offset_in_editable int, cursor_marker &string) {
	offsets := compute_marker_offsets(editable_text)
	write_editable_with_markers_impl(mut output, editable_text, cursor_offset_in_editable, cursor_marker, &offsets, TagStyle{})
}

pub fn write_editable_with_markers_v0317(mut output strings.Builder, editable_text &string, cursor_offset_in_editable int, cursor_marker &string) {
	offsets := compute_marker_offsets(editable_text)
	anchor := cursor_block_index(cursor_offset_in_editable, &offsets)
	write_editable_with_markers_impl(mut output, editable_text, cursor_offset_in_editable, cursor_marker, &offsets, TagStyle{ relative: true, anchor: anchor })
}

pub fn write_editable_with_markers_v0318(mut output strings.Builder, editable_text &string, cursor_offset_in_editable int, cursor_marker &string) {
	offsets := compute_marker_offsets_v0318(editable_text)
	write_editable_with_markers_impl(mut output, editable_text, cursor_offset_in_editable, cursor_marker, &offsets, TagStyle{})
}

// Resolve outer boundaries and concatenate intervening byte-exact model content.
fn apply_marker_span_impl['a](old_editable &string, tags &[]ParsedTag, output &string, resolver &BoundaryResolver['a]) !string {
	if tags.len == 0 {
		return error('no marker tags found in output')
	}
	if tags.len == 1 {
		return error('only one marker tag found in output, expected at least two')
	}
	start_value := tags[0].value
	end_value := tags[tags.len - 1].value
	if start_value == end_value {
		return old_editable.clone()
	}
	bounds := resolver.resolve(start_value, end_value)!
	if bounds.start > bounds.end {
		return error('start marker must come before end marker')
	}
	mut new_content := owned_builder(output.len)
	for i := 0; i + 1 < tags.len; i++ {
		start := tags[i].tag_end
		end := tags[i + 1].tag_start
		if start <= end {
			append_slice(mut new_content, output, start, end)
		}
	}
	content := finish_builder(new_content)
	mut result := owned_builder(old_editable.len + content.len)
	append_slice(mut result, old_editable, 0, bounds.start)
	result.write_string(content)
	append_slice(mut result, old_editable, bounds.end, old_editable.len)
	owned_output := OwnedText{ text: finish_builder(result) }
	return string(owned_output.text).to_owned()
}

fn warn_sequence(tags &[]ParsedTag, version string) {
	if tags.len < 2 {
		return
	}
	start := tags[0].value
	end := tags[tags.len - 1].value
	if start == end {
		return
	}
	mut expected := []i64{}.clone()
	for value := start; value <= end; {
		expected << value
		if value == end {
			break
		}
		value++
	}
	mut actual := []i64{cap: tags.len}.clone()
	for tag in tags {
		actual << tag.value
	}
	if actual != expected {
		eprintln(version + ' marker sequence validation failed: expected ' + expected.str() + ', got ' + actual.str() + '. Attempting best-effort parse.')
	}
}

pub fn apply_marker_span_v0316(old_editable &string, output &string) !string {
	tags := collect_marker_tags(output)
	// Nonmonotonic or missing intermediate tags warn but permit best-effort parsing.
	warn_sequence(&tags, 'V0316')
	offsets := compute_marker_offsets(old_editable)
	resolver := BoundaryResolver{ offsets: &offsets }
	value := apply_marker_span_impl(old_editable, &tags, output, &resolver)!
	owned_output := OwnedText{ text: value }
	return string(owned_output.text).to_owned()
}

pub fn apply_marker_span_v0317(old_editable &string, output &string, cursor_offset_in_old ?int) !string {
	tags := collect_relative_marker_tags(output)
	offsets := compute_marker_offsets(old_editable)
	anchor := cursor_block_index(cursor_offset_in_old, &offsets)
	resolver := BoundaryResolver{ offsets: &offsets, relative: true, anchor: anchor }
	value := apply_marker_span_impl(old_editable, &tags, output, &resolver)!
	owned_output := OwnedText{ text: value }
	return string(owned_output.text).to_owned()
}

pub fn apply_marker_span_v0318(old_editable &string, output &string) !string {
	tags := collect_marker_tags(output)
	warn_sequence(&tags, 'V0318')
	offsets := compute_marker_offsets_v0318(old_editable)
	resolver := BoundaryResolver{ offsets: &offsets }
	value := apply_marker_span_impl(old_editable, &tags, output, &resolver)!
	owned_output := OwnedText{ text: value }
	return string(owned_output.text).to_owned()
}

// Shared byte-exact training-target encoder; no edits repeat the selected tag.
fn encode_from_old_and_new_impl(old_editable &string, new_editable &string, cursor_offset_in_new ?int, cursor_marker &string, end_marker &string, no_edit_tag &string, marker_offsets &[]int, style TagStyle) !string {
	if *old_editable == *new_editable {
		mut result := no_edit_tag.clone()
		result += *no_edit_tag
		result += *end_marker
		return result
	}
	common_prefix, common_suffix := common_prefix_suffix(old_editable, new_editable)
	change_end := old_editable.len - common_suffix
	mut start_index := 0
	for i, offset in marker_offsets {
		if offset <= common_prefix {
			start_index = i
		}
	}
	mut end_index := marker_offsets.len - 1
	for i, offset in marker_offsets {
		if offset >= change_end {
			end_index = i
			break
		}
	}
	if start_index == end_index {
		if end_index < marker_offsets.len - 1 {
			end_index++
		} else if start_index > 0 {
			start_index--
		}
	}
	old_start := marker_offsets[start_index]
	old_end := marker_offsets[end_index]
	new_start := old_start
	new_end := int(saturating_sub(u64(new_editable.len), saturating_sub(u64(old_editable.len), u64(old_end))))
	new_span := text_slice(new_editable, new_start, new_end)
	old_span := text_slice(old_editable, old_start, old_end)
	span_prefix, span_suffix := common_prefix_suffix(&old_span, &new_span)
	mut result := owned_builder(new_span.len + 64)
	mut previous := 0
	mut cursor_placed := false
	for block in start_index .. end_index {
		result.write_string(style.tag(block))
		mut next := new_span.len
		if block + 1 != end_index {
			old_rel := marker_offsets[block + 1] - old_start
			mapped := map_boundary_offset(old_rel, old_span.len, new_span.len, span_prefix, span_suffix)
			next = snap_to_line_start(&new_span, mapped)
		}
		if next < previous {
			next = previous
		}
		if !cursor_placed {
			if cursor := cursor_offset_in_new {
				absolute_start := new_start + previous
				absolute_end := new_start + next
				if cursor >= absolute_start && cursor <= absolute_end {
					cursor_placed = true
					bounded := if cursor - absolute_start < next - previous { cursor - absolute_start } else { next - previous }
					append_slice(mut result, &new_span, previous, previous + bounded)
					result.write_string(*cursor_marker)
					append_slice(mut result, &new_span, previous + bounded, next)
					previous = next
					continue
				}
			}
		}
		append_slice(mut result, &new_span, previous, next)
		previous = next
	}
	result.write_string(style.tag(end_index))
	result.write_string(*end_marker)
	owned_output := OwnedText{ text: finish_builder(result) }
	return string(owned_output.text).to_owned()
}

pub fn encode_from_old_and_new_v0316(old_editable &string, new_editable &string, cursor_offset_in_new ?int, cursor_marker &string, end_marker &string) !string {
	offsets := compute_marker_offsets(old_editable)
	no_edit_tag := marker_tag(nearest_marker_number(cursor_offset_in_new, &offsets))
	value := encode_from_old_and_new_impl(old_editable, new_editable, cursor_offset_in_new, cursor_marker, end_marker, &no_edit_tag, &offsets, TagStyle{})!
	owned_output := OwnedText{ text: value }
	return string(owned_output.text).to_owned()
}

pub fn encode_from_old_and_new_v0317(old_editable &string, new_editable &string, cursor_offset_in_new ?int, cursor_marker &string, end_marker &string) !string {
	offsets := compute_marker_offsets(old_editable)
	anchor := cursor_block_index(cursor_offset_in_new, &offsets)
	no_edit_tag := marker_tag_relative(0)
	value := encode_from_old_and_new_impl(old_editable, new_editable, cursor_offset_in_new, cursor_marker, end_marker, &no_edit_tag, &offsets, TagStyle{ relative: true, anchor: anchor })!
	owned_output := OwnedText{ text: value }
	return string(owned_output.text).to_owned()
}

pub fn encode_from_old_and_new_v0318(old_editable &string, new_editable &string, cursor_offset_in_new ?int, cursor_marker &string, end_marker &string) !string {
	offsets := compute_marker_offsets_v0318(old_editable)
	no_edit_tag := marker_tag(nearest_marker_number(cursor_offset_in_new, &offsets))
	value := encode_from_old_and_new_impl(old_editable, new_editable, cursor_offset_in_new, cursor_marker, end_marker, &no_edit_tag, &offsets, TagStyle{})!
	owned_output := OwnedText{ text: value }
	return string(owned_output.text).to_owned()
}
