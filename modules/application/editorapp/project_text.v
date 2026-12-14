// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import encoding.utf8
import hash
import os
import modules.text.textbuffer as tb
import unicode as unicode_props

$if !windows {
	#include <sys/stat.h>
	fn C.fstat(fd int, metadata &C.stat) int
}

const project_text_max_bytes = 4 * 1024 * 1024

// Leading spaces and tabs each occupy one source column. Clipping can
// hide some or all of them behind the excerpt's ellipsis.
pub struct ProjectMatchIndent {
pub:
	columns u32
	source_hash u64
	excerpt_bytes int
}

// Identify an occurrence across horizontal spacing changes, including
// when the preview hides the part of the line that distinguishes it.
pub struct ProjectMatchSpacing {
pub:
	line_hash u64
	column u32 // One-based non-whitespace column, or zero for ineligible matches.
}

// Unicode folding can change the source column of a later occurrence.
pub struct ProjectMatchCase {
pub:
	line_hash u64
	byte_column int // One-based in the folded line, or zero when unavailable.
	spacing ProjectMatchSpacing // Column counts folded bytes excluding spaces and tabs.
}

pub struct ProjectTextMatch implements IClone {
pub mut:
	path     string
pub:
	// Zero-based occurrence within the file, stable across replacements.
	ordinal  int
	excerpt  string
	excerpt_clipped bool
	line_hash u64
	trimmed_hash u64
	case_context ProjectMatchCase
	spacing  ProjectMatchSpacing
	indent   ProjectMatchIndent
	location FileLocation
	range    SelectionRange
	// Project search keeps replaced results, including empty deletions.
	replacement ?string
	// Regex matches and replacements can span several rows in the results editor.
	line_breaks int
}

// Check the opened descriptor so a file replaced during the search cannot
// turn a bounded read into a blocking read from a FIFO or a device.
fn project_text_length(file &os.File, path &string) ?int {
	$if windows {
		metadata := os.stat(*path) or { return none }
		if metadata.get_filetype() != .regular || metadata.size > project_text_max_bytes { return none }
		return int(metadata.size)
	} $else {
		mut metadata := C.stat{}
		if C.fstat(file.fd, &metadata) != 0 || (metadata.st_mode & C.S_IFMT) != C.S_IFREG
			|| metadata.st_size <= 0 || metadata.st_size > project_text_max_bytes {
			return none
		}
		return int(metadata.st_size)
	}
}

pub fn search_project_file(path &string, relative &string, query &string, limit int, mut results []ProjectTextMatch, options SearchOptions) {
	if results.len >= limit || query.len == 0 { return }
	mut file := os.open_file(*path, 'rnbc') or { return }
	defer { file.close() }
	length := project_text_length(&file, path) or { return }
	if length == 0 { return }
	mut bytes := []u8{len: length + 1}
	defer { drop_owned(bytes) }
	read := file.read(mut bytes) or { return }
	if read != length { return }
	// The extra zero byte terminates this view. It borrows bytes until search
	// has copied any excerpts, and includes embedded NULs in validation.
	raw := unsafe { tos(&u8(bytes.data), read) }
	start := if raw.starts_with(utf8_bom) { utf8_bom.len } else { 0 }
	text := &raw[start..]
	validate_document_text(text) or { return }
	// Match against the same offsets and line endings as the opened document.
	if text.contains('\r') {
		normalized := tb.normalize_text(text)
		defer { drop_owned(normalized) }
		append_project_matches(&normalized, relative, query, limit, mut results, options)
		return
	}
	append_project_matches(text, relative, query, limit, mut results, options)
}

pub fn (d &Document) search_project_buffer(relative &string, query &string, limit int, mut results []ProjectTextMatch, options SearchOptions) {
	append_project_matches(&d.buffer.snapshot_value.visible_text, relative, query, limit, mut results, options)
}

pub fn (d &Document) project_match_is_current(result &ProjectTextMatch, query &string, options SearchOptions) bool {
	span := result.range
	if span.start < 0 || span.end < span.start || span.end > d.len()
		|| d.clip_offset(span.start) != span.start || d.clip_offset(span.end) != span.end {
		return false
	}
	if replacement := result.replacement {
		if d.buffer.snapshot_value.visible_text[span.start..span.end] != replacement { return false }
	} else if span.end == span.start || !range_matches_query(&d.buffer.snapshot_value.visible_text, span, query, options) {
		return false
	}
	position := d.position(span.start)
	return u64(position.row) + 1 == u64(result.location.line)
		&& u64(position.column) + 1 == u64(result.location.column)
}

// Mark the selected occurrence before folding. Unicode case folding can
// expand a character before the match and change its source column.
pub fn (result &ProjectTextMatch) folded_excerpt() string {
	if result.line_breaks != 0 || result.replacement != none || result.excerpt_clipped { return '' }
	mut text := result.excerpt.runes()
	mut at := int(result.location.column) - 1
	if at < 0 || at >= text.len { return '' }
	// Keep the marker attached to the word when a regex consumes leading
	// whitespace. Whitespace-only matches retain their original position.
	if result.spacing.column > 0 {
		for at < text.len && text[at] == ` ` { at++ }
	}
	// Document validation excludes NUL from the source.
	text.insert(at, rune(0))
	marked := text.string()
	defer { drop_owned(marked) }
	return fold_case(&marked)
}

fn append_project_matches(text &string, path &string, query &string, limit int, mut results []ProjectTextMatch, options SearchOptions) {
	if query.len == 0 || query.contains('\r') { return }
	validate_document_text(query) or { return }
	// A capped retry can retain replacements without the earlier matches.
	// Fill ordinal gaps against the full text so regex and word boundaries
	// stay intact, skipping the replacement text itself.
	mut resume_at := 0
	mut next_ordinal := 0
	retained := results.len
	for i in 0 .. retained {
		if results[i].path != *path { continue }
		ordinal := results[i].ordinal
		span := results[i].range
		if ordinal > next_ordinal {
			count := imin(ordinal - next_ordinal, limit - results.len)
			append_project_segment(text, path, query, options, resume_at, span.start, next_ordinal, count, mut results)
			if results.len >= limit { return }
		}
		resume_at = span.end
		next_ordinal = ordinal + 1
	}
	append_project_segment(text, path, query, options, resume_at, text.len, next_ordinal, limit - results.len, mut results)
}

fn append_project_segment(text &string, path &string, query &string, options SearchOptions, resume_at int,
	end int, next_ordinal int, count int, mut results []ProjectTextMatch) {
	matches := search_ranges(text, query, options, count, resume_at)
	defer { drop_owned(matches) }
	if matches.len == 0 { return }
	mut line_start := 0
	mut content_start := -1
	mut indent_hash := u64(0)
	mut line_hash := u64(0)
	mut spacing_hash := u64(0)
	mut spacing_column := u32(1)
	mut folded_line_hash := u64(0)
	mut folded_spacing_hash := u64(0)
	mut folded_column := 1
	mut trimmed_line_hash := u64(0)
	mut line_end := text.index('\n') or { text.len }
	mut line := u32(1)
	mut column := u32(1)
	mut column_at := 0
	for index, found in matches {
		if found.end > end { break }
		// A match beginning on the newline belongs to the preceding line.
		for found.start > line_end {
			line_start = line_end + 1
			content_start = -1
			line_end = text.index_after('\n', line_start) or { text.len }
			line++
			spacing_column = 1
			column = 1
			folded_column = 1
			column_at = line_start
		}
		for column_at < found.start {
			if (*text)[column_at] !in [` `, `\t`] { spacing_column++ }
			// Folding can also change the number of earlier matches (ß vs SS).
			if options.ignore_case && (*text)[column_at] >= 0x80 {
				ch, size := utf8.decode_rune_at(*text, column_at)
				folded := unicode_props.fold_full(ch)
				defer { drop_owned(folded) }
				folded_column += folded.len
				column_at += size
			} else {
				folded_column++
				column_at = next_scalar(text, column_at)
			}
			column++
		}
		if content_start < 0 {
			if options.ignore_case {
				folded := fold_case(&(*text)[line_start..line_end])
				defer { drop_owned(folded) }
				folded_line_hash = hash.sum64_string(folded, 0)
				folded_spacing_hash = if folded.trim(' \t').len == folded.len {
					project_spacing_hash(&folded, folded_line_hash)
				} else {
					project_context_hash(&folded, 0, true)
				}
			}
			content_start = line_start
			for content_start < line_end && (*text)[content_start] in [` `, `\t`] { content_start++ }
			// The preview renders tabs as spaces. Keep the original prefix
			// distinguishable even when it is clipped from the preview.
			indent_hash = hash.sum64_string((*text)[line_start..content_start], 0)
			// Hash once per matched line, excluding indentation. A clipped
			// excerpt can look identical to one from a different line.
			line_hash = hash.sum64_string((*text)[content_start..line_end], 0)
			mut content_end := line_end
			for content_end > content_start && (*text)[content_end - 1] in [` `, `\t`] { content_end-- }
			trimmed_line_hash = if content_end == line_end {
				line_hash
			} else {
				hash.sum64_string((*text)[content_start..content_end], 0)
			}
			spacing_hash = project_spacing_hash(&(*text)[content_start..content_end], trimmed_line_hash)
		}
		mut folded_context := folded_line_hash
		mut folded_spaced_context := folded_spacing_hash
		mut spaced_context := spacing_hash
		mut context_hash := line_hash
		mut trimmed_hash := trimmed_line_hash
		if found.end > line_end {
			// Include the final line's suffix, but never the next line
			// when the match itself ends with a newline.
			last_end := if (*text)[found.end - 1] == `\n` {
				found.end
			} else {
				text.index_after('\n', found.end) or { text.len }
			}
			continuation := (*text)[line_end..last_end]
			trimmed_hash = project_context_hash(&continuation, trimmed_line_hash, false)
			spaced_context = project_context_hash(&continuation, spacing_hash, true)
			if options.ignore_case {
				folded := fold_case(&continuation)
				defer { drop_owned(folded) }
				folded_spaced_context = project_context_hash(&folded, folded_spacing_hash, true)
				folded_context = hash.sum64_string(folded, folded_line_hash)
			}
			context_hash = hash.sum64_string(continuation, line_hash)
		}
		excerpt, indent, clipped := project_match_excerpt(text, line_start, content_start, line_end, found.start, indent_hash)
		has_content := (*text)[found.start..found.end].trim_left(' \t').len > 0
		results << ProjectTextMatch{
			ordinal: next_ordinal + index
			path: path.clone()
			excerpt: excerpt
			excerpt_clipped: clipped
			line_hash: context_hash
			trimmed_hash: trimmed_hash
			case_context: if options.ignore_case {
				ProjectMatchCase{
					line_hash: folded_context
					byte_column: folded_column
					// Each skipped space or tab occupies one folded byte.
					spacing: if has_content {
						ProjectMatchSpacing{
							line_hash: folded_spaced_context
							column: u32(folded_column) - (column - spacing_column)
						}
					} else { ProjectMatchSpacing{} }
				}
			} else { ProjectMatchCase{} }
			spacing: if has_content {
				ProjectMatchSpacing{ line_hash: spaced_context, column: spacing_column }
			} else { ProjectMatchSpacing{} }
			indent: indent
			location: FileLocation{ line: line, column: column }
			range: found
			line_breaks: if found.end > line_end { (*text)[found.start..found.end].count('\n') } else { 0 }
		}
	}
}

// The input is already trimmed. Reuse the existing hash on lines with
// ordinary single spaces and normalize other lines once per matched line.
fn project_spacing_hash(content &string, trimmed_hash u64) u64 {
	if !content.contains('\t') && !content.contains('  ') { return trimmed_hash }
	return project_context_hash(content, 0, true)
}

// Keep line breaks in both comparisons. Trim each line for reindentation,
// and collapse internal spaces and tabs only for the spacing fallback.
fn project_context_hash(text &string, seed u64, collapse bool) u64 {
	mut content := []u8{cap: text.len}
	mut line_start := 0
	for ch in *text {
		if ch in [` `, `\t`] {
			if content.len == line_start { continue }
			if collapse {
				if content.last() != ` ` { content << u8(` `) }
				continue
			}
		}
		if ch == `\n` {
			for content.len > line_start && content.last() in [` `, `\t`] { content.delete_last() }
			line_start = content.len + 1
		}
		content << ch
	}
	for content.len > line_start && content.last() in [` `, `\t`] { content.delete_last() }
	return hash.sum64(content, seed)
}

fn project_match_excerpt(text &string, start int, content_start int, end int, offset int, indent_hash u64) (string, ProjectMatchIndent, bool) {
	left := floor_boundary(text, imax(start, offset - 64))
	right := floor_boundary(text, imin(end, offset + 160))
	prefix := if left > start { '…' } else { '' }
	suffix := if right < end { '…' } else { '' }
	// Keep the ellipsis when it stands for clipped content.
	indent := ProjectMatchIndent{
		columns: u32(content_start - start)
		source_hash: indent_hash
		excerpt_bytes: if left <= content_start { prefix.len + imin(content_start, right) - left } else { 0 }
	}
	return prefix + (*text)[left..right].replace('\t', ' ') + suffix, indent, left > start || right < end
}
