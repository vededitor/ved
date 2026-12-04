// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed grep_tool.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module greptool

import sync.arc

pub fn default_max_ancestor_lines() u32 { return 10 }

pub fn default_context_lines() u32 { return 2 }

// Which page of search results this is.
pub fn (input &Input) page() u32 { return 1 + input.offset / results_per_page }

pub fn new(project arc.Arc[Project]) GrepTool { return GrepTool{ project: project } }

pub fn kind() ToolKind { return .search }

pub fn (tool &GrepTool) initial_title(input ?Input) string {
	if parsed := input {
		page := parsed.page()
		regex_str := markdown_inline_code(&parsed.regex)
		case_info := if parsed.case_sensitive { ' (case-sensitive)' } else { '' }
		if page > 1 {
			return 'Get page ${page} of search results for regex ${regex_str}${case_info}'
		}
		return 'Search files for regex ${regex_str}${case_info}'
	}
	return 'Search with regex'
}

struct RenderState {
mut:
	output           string
	content          []Content
	locations        []Location
	skips_remaining  u32
	matches_found    u32
	has_more_matches bool
}

struct ContextRange {
	range    PointRange
	ancestor ?PointRange
	symbols  []Symbol
}

// The caller may schedule this owning continuation on its GPUI executor.
// recv, select_next and changed suspend in the corresponding native adapters.
pub fn run(tool arc.Arc[GrepTool], input_source InputSource, event_stream EventStream) !string {
	mut owner := tool
	mut project := owner.get().project.clone()
	// Only the cloned project is captured by Rust's spawned continuation.
	owner.drop()
	services := project.get().services
	project_id := project.get().id
	input := receive_input(input_source)!
	style := services.path_style(project_id)
	mut includes := []string{}
	if pattern := input.include_pattern { includes << pattern.clone() }
	services.validate_globs(&includes, style) or {
		return error('invalid include glob pattern: ${err.msg()}')
	}
	// Exclude global file_scan_exclusions and private_files settings.
	global := services.global_excludes(project_id)
	mut excludes := []string{}
	for pattern in global.file_scan_exclusions { excludes << pattern.clone() }
	for pattern in global.private_files { excludes << pattern.clone() }
	services.validate_globs(&excludes, style) or {
		return error('invalid exclude pattern: ${err.msg()}')
	}
	services.validate_regex(&input.regex, input.case_sensitive)!
	query := SearchQuery{
		regex:            input.regex.clone()
		case_sensitive:   input.case_sensitive
		files_to_include: PathMatcher{ patterns: includes, style: style }
		files_to_exclude: PathMatcher{ patterns: excludes, style: style }
		// Always match includes against full project paths beginning with a root.
		match_full_paths: true
	}
	mut results := SearchTask{ sources: [services.start_search(project_id, query)!] }
	weak_project := project.downgrade()
	project.drop()
	// Keep the producer alive throughout result iteration. Its owning task is
	// dropped on every return, including pagination, cancellation, and errors.
	mut state := RenderState{ skips_remaining: input.offset }
	for {
		result := results.next(&event_stream)!
		if consume_result(result, &input, &services, &weak_project, mut state)! { break }
	}
	if state.content.len > 0 {
		event_stream.update_fields(event_stream.id, state.content, state.locations)
	}
	if state.matches_found == 0 {
		return 'No matches found'
	}
	if state.has_more_matches {
		return 'Showing matches ${input.offset + 1}-${input.offset + state.matches_found} (there were more matches found; use offset: ${input.offset + results_per_page} to see next page):\n${state.output}'
	}
	return 'Found ${state.matches_found} matches:\n${state.output}'
}

fn receive_input(source InputSource) !Input {
	mut receiver := source
	defer { drop_owned(receiver) }
	return receiver.recv()
}

fn consume_result(result SearchResult, input &Input, services &ProjectServices, project &arc.Weak[Project], mut state RenderState) !bool {
	// The carrier owns the sum while the inspector only borrows it. Its Drop
	// consumes the dynamic payload on every return, including error paths.
	owner := ResultOwner{ items: [result] }
	return inspect_result(&owner.items[0], input, services, project, mut state)
}

fn inspect_result(result &SearchResult, input &Input, services &ProjectServices, project &arc.Weak[Project], mut state RenderState) !bool {
	match result {
		Cancelled { return error('Search cancelled by user') }
		EndOfStream { return true }
		LimitReached {
			state.has_more_matches = true
			return true
		}
		WaitingForScan, Searching { return false }
		BufferMatches {
			if result.ranges.len == 0 { return false }
			return process_buffer(&result, input, services, project, mut state)
		}
	}
}

// This extracted loop body preserves the buffer/parse-watch/snapshot ownership
// scope while the state accumulator belongs to the enclosing result iterator.
fn process_buffer(result &BufferMatches, input &Input, services &ProjectServices, project &arc.Weak[Project], mut state RenderState) !bool {
	metadata := result.buffer.get().services.metadata(result.buffer.get().id)
	file := metadata.file or { return false }
	// Check this file against its own worktree exclusions and privacy settings.
	flags := services.worktree_settings(&file.project_path)
	if flags.excluded || flags.private_path { return false }
	abs_path := if owner := project.upgrade() {
		services.absolute_path(owner.get().id, &file.project_path)
	} else {
		?string(none)
	}
	for !metadata.parse_status.is_idle(metadata.parse_status.id) {
		metadata.parse_status.changed(metadata.parse_status.id)!
	}
	snapshot := result.buffer.get().services.snapshot(result.buffer.get().id)
	mut ranges := []ContextRange{}
	for offsets in result.ranges {
		matched := PointRange{ start: snapshot.point(offsets.start), end: snapshot.point(offsets.end) }
		full_lines := PointRange{ start: Point{ row: matched.start.row }, end: Point{ row: matched.end.row, column: snapshot.line_len(matched.end.row) } }
		symbols := snapshot.symbols_containing(snapshot.id, matched.start)
		if ancestor_offsets := snapshot.syntax_ancestor(snapshot.id, full_lines) {
			ancestor := PointRange{ start: snapshot.point(ancestor_offsets.start), end: snapshot.point(ancestor_offsets.end) }
			end_row := umin(ancestor.end.row, saturating_add(ancestor.start.row, input.max_ancestor_lines))
			capped := PointRange{ start: Point{ row: ancestor.start.row }, end: Point{ row: end_row, column: snapshot.line_len(end_row) } }
			if contains_inclusive(capped, full_lines) {
				ranges << ContextRange{ range: capped, ancestor: ancestor, symbols: symbols }
				continue
			}
		}
		start_row := if matched.start.row > input.context_lines {
			matched.start.row - input.context_lines
		} else {
			u32(0)
		}
		end_row := umin(snapshot.point(snapshot.text.len).row, saturating_add(matched.end.row, input.context_lines))
		ranges << ContextRange{ range: PointRange{ start: Point{ row: start_row }, end: Point{ row: end_row, column: snapshot.line_len(end_row) } }, symbols: symbols }
	}
	context_ranges := ranges
	mut ix := 0
	mut file_header_written := false
	for ix < context_ranges.len {
		current_ix := ix
		mut range := copy_bounds(&context_ranges[ix])
		ix++
		if state.skips_remaining > 0 {
			state.skips_remaining--
			continue
		}
		// A full page was already emitted, and we have just found one more.
		if state.matches_found >= results_per_page {
			state.has_more_matches = true
			return true
		}
		for ix < context_ranges.len && range.end.row >= context_start_row(&context_ranges[ix]) {
			next := copy_bounds(&context_ranges[ix])
			range.end = next.end
			ix++
		}
		current := &context_ranges[current_ix]
		if !file_header_written {
			state.output += '\n## Matches in ${file.full_path}\n'
			file_header_written = true
		}
		end_row := range.end.row
		state.output += '\n### '
		for symbol in current.symbols { state.output += '${symbol.text} › ' }
		label := if range.start.row == end_row {
			'L${range.start.row + 1}'
		} else {
			'L${range.start.row + 1}-${end_row + 1}'
		}
		state.output += label + '\n'
		snippet := snapshot.text_for_range(range)
		state.output += '```\n' + snippet + '\n```\n'
		if absolute := abs_path {
			uri := services.selection_uri(&absolute, range.start.row, end_row)
			state.content << Content(ResourceLink{ name: '${file.full_path}#${label}', uri: uri })
			// ACP numbers lines from 1.
			state.locations << Location{ abs_path: absolute.clone(), line: range.start.row + 1 }
		}
		// Use a fence longer than any backtick run in the snippet, so code
		// fences occurring in matched text cannot break the content rendering.
		state.content << Content(TextContent{ text: markdown_code_block(&snippet) })
		if ancestor := current.ancestor {
			if end_row < ancestor.end.row {
				state.output += '\n${ancestor.end.row - end_row} lines remaining in ancestor node. Read the file to see all.\n'
			}
		}
		state.matches_found++
	}
	return false
}

// Copy scalar point fields through a borrowed item. This keeps array-element
// ownership separate from Rust's copyable Point/Range values.
fn copy_bounds(context &ContextRange) PointRange {
	return PointRange{
		start: Point{ row: u32(context.range.start.row), column: u32(context.range.start.column) }
		end:   Point{ row: u32(context.range.end.row), column: u32(context.range.end.column) }
	}
}

fn context_start_row(context &ContextRange) u32 { return u32(context.range.start.row) }

fn umin(a u32, b u32) u32 { return if a < b { a } else { b } }

fn saturating_add(a u32, b u32) u32 {
	return if u64(a) + u64(b) > u64(0xffffffff) { u32(0xffffffff) } else { a + b }
}

fn point_le(a Point, b Point) bool {
	return a.row < b.row || (a.row == b.row && a.column <= b.column)
}

fn contains_inclusive(outer PointRange, inner PointRange) bool {
	return point_le(outer.start, inner.start) && point_le(inner.end, outer.end)
}

// Adapted from util::markdown::MarkdownCodeBlock (Apache-2.0).
fn markdown_code_block(text &string) string {
	mut longest := 0
	mut current := 0
	for byte in *text {
		if byte == `\x60` {
			current++
			if current > longest { longest = current }
		} else {
			current = 0
		}
	}
	fence := '`'.repeat(if longest + 1 > 3 { longest + 1 } else { 3 })
	return fence + '\n' + *text + '\n' + fence + '\n'
}

// Adapted from Zed util::markdown::MarkdownInlineCode (Apache-2.0),
// from pulldown-cmark-to-cmark 20.0.0 with Zed's whitespace modification.
// Unicode White_Space matches Rust char::is_whitespace.
fn markdown_inline_code(path &string) string {
	mut chars := []rune{}
	mut all_whitespace := true
	mut current := 0
	mut longest := 0
	for ch in path.runes() {
		is_space := ch in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680, 0x2000,
			0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a, 0x2028,
			0x2029, 0x202f, 0x205f, 0x3000]
		if is_space {
			chars << rune(0x20)
			current = 0
		} else {
			chars << ch
			all_whitespace = false
			if ch == rune(0x60) {
				current++
				if current > longest {
					longest = current
				}
			} else {
				current = 0
			}
		}
	}
	text := chars.string()
	if all_whitespace {
		return '`' + text + '`'
	}
	fence := '`'.repeat(longest + 1)
	space := if text.starts_with('`') || text.ends_with('`')
		|| (text.starts_with(' ') && text.ends_with(' ')) {
		' '
	} else {
		''
	}
	return fence + space + text + space + fence
}
