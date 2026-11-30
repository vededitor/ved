// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

pub struct DiffOptions implements IClone {
pub:
	enabled                  bool
	max_word_diff_len        u64 = 512
	max_word_diff_line_count u64 = 5
	language_scope           OptionalText
	scope_owners             NativeOwners
}

pub struct LineChange {
pub:
	before RowRange
	after  RowRange
}

pub struct LineChanges implements Owned {
pub:
	values []LineChange
}

pub struct WordDiffs implements Owned {
pub:
	base   []ByteRange
	buffer []ByteRange
}

pub struct DiffAdapters {
pub:
	word_diff_enabled           fn (&OptionalText) !bool                       = missing_word_diff_setting
	histogram_postprocess_lines fn (&string, &string) !LineChanges             = missing_histogram
	word_diff_ranges            fn (&string, &string, &DiffOptions) !WordDiffs = missing_word_diff
}

fn missing_word_diff_setting(language &OptionalText) !bool {
	_ = language
	return error('missing LanguageSettings::resolve adapter')
}

fn missing_histogram(base &string, buffer &string) !LineChanges {
	_ = base
	_ = buffer
	return error('missing imara_diff Histogram plus postprocess_lines adapter')
}

fn missing_word_diff(base &string, buffer &string, options &DiffOptions) !WordDiffs {
	_ = base
	_ = buffer
	_ = options
	return error('missing language::word_diff_ranges adapter')
}

pub fn build_diff_options(language OptionalText, scope OptionalText, scope_owners NativeOwners, adapters &DiffAdapters) !DiffOptions {
	enabled := adapters.word_diff_enabled(&language)!
	return DiffOptions{ enabled: enabled, max_word_diff_line_count: max_word_diff_line_count, language_scope: scope, scope_owners: scope_owners }
}

pub struct HunkSink implements Owned {
	base             TextSnapshot
	buffer           TextSnapshot
	options          DiffOptions
	old_line_offsets []u64
mut:
	hunks []InternalHunk
}

pub fn hunk_sink_new(base &TextSnapshot, buffer &TextSnapshot, options &DiffOptions) HunkSink {
	return HunkSink{ base: base.clone(), buffer: buffer.clone(), options: options.clone(), old_line_offsets: hunk_sink_compute_line_offsets(&base.text) }
}

pub fn hunk_sink_compute_line_offsets(text &string) []u64 {
	mut offsets := [u64(0)]
	for i, byte in *text { if byte == `\n` { offsets << u64(i + 1) } }
	if text.len > 0 && !text.ends_with('\n') { offsets << u64(text.len) }
	return offsets
}

pub fn hunk_sink_process_change(mut sink HunkSink, before RowRange, after RowRange, adapters &DiffAdapters) ! {
	assert before.start <= before.end && after.start <= after.end
	assert u64(before.end) < u64(sink.old_line_offsets.len)
	base_range := ByteRange{ start: sink.old_line_offsets[int(before.start)], end: sink.old_line_offsets[int(before.end)] }
	buffer_range := AnchorRange{ start: anchor_before_point(&sink.buffer, Point{ row: after.start }), end: anchor_before_point(&sink.buffer, Point{ row: after.end }) }
	base_lines := before.end - before.start
	buffer_lines := after.end - after.start
	mut base_words := []ByteRange{}
	mut buffer_words := []AnchorRange{}
	if sink.options.enabled && after.start != after.end && base_lines == buffer_lines && sink.options.max_word_diff_line_count >= u64(base_lines) {
		base_text := text_slice(&sink.base, base_range)
		buffer_offsets := anchor_range_offsets(&sink.buffer, buffer_range)
		buffer_text := text_slice(&sink.buffer, buffer_offsets)
		words := adapters.word_diff_ranges(&base_text, &buffer_text, &sink.options)!
		base_words = words.base.clone()
		for range in words.buffer {
			buffer_words << AnchorRange{ start: anchor_after(&sink.buffer, buffer_offsets.start + range.start), end: anchor_after(&sink.buffer, buffer_offsets.start + range.end) }
		}
	}
	sink.hunks << InternalHunk{ buffer_range: buffer_range, diff_base_byte_range: base_range, diff_base_point_range: PointRange{ start: offset_to_point(&sink.base, base_range.start), end: offset_to_point(&sink.base, base_range.end) }, base_word_diffs: base_words, buffer_word_diffs: buffer_words }
}

pub fn hunk_sink_finish(sink HunkSink) InternalHunks {
	return InternalHunks{ values: sink.hunks.clone() }
}

pub fn compute_hunks(base &TextSnapshot, base_exists bool, buffer &TextSnapshot, options &DiffOptions, adapters &DiffAdapters) !InternalHunks {
	if !base_exists {
		return InternalHunks{ values: [InternalHunk{ buffer_range: AnchorRange{ start: min_anchor(buffer.buffer_id), end: max_anchor(buffer.buffer_id) } }] }
	}
	if buffer.text == '\n' && base.text.ends_with('\n') && base.text.len > 1 {
		end := text_len(base) - 1
		return InternalHunks{ values: [InternalHunk{ buffer_range: AnchorRange{ start: anchor_before(buffer, 0), end: anchor_before(buffer, 0) }, diff_base_byte_range: ByteRange{ end: end }, diff_base_point_range: PointRange{ end: offset_to_point(base, end) } }] }
	}
	changes := adapters.histogram_postprocess_lines(&base.text, &buffer.text)!
	mut sink := hunk_sink_new(base, buffer, options)
	for change in changes.values {
		hunk_sink_process_change(mut sink, change.before, change.after, adapters)!
	}
	return hunk_sink_finish(sink)
}
