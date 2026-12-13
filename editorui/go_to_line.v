// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import editorplatform
import math
import gotoline
import strings

struct LineQuery implements Copy {
	location editorapp.FileLocation
	relative bool
	row_delta ?i64
}

fn shifted_line(row int, delta i64, count int) int {
	target := i64(row) + delta
	return if target < 0 { 0 } else if target >= count { count - 1 } else { int(target) }
}

fn (editor &Editor) line_query(cursor editorapp.Position) ?LineQuery {
	if column := gotoline.column_only_from_text(&editor.prompt_text) {
		return LineQuery{ location: editorapp.FileLocation{ line: u32(cursor.row + 1), column: column }, row_delta: i64(0) }
	}
	if offset := gotoline.relative_line_offset_from_text(&editor.prompt_text) {
		separator := editor.prompt_text.index_u8(gotoline.file_row_column_delimiter)
		column := if separator >= 0 {
			column_text := editor.prompt_text[separator + 1..]
			defer { drop_owned(column_text) }
			parsed := gotoline.parse_line_column(&column_text) or { return none }
			if parsed == 0 { return none }
			parsed
		} else {
			u32(1)
		}
		line := u32(shifted_line(cursor.row, offset, editor.document().line_count()) + 1)
		return LineQuery{ location: editorapp.FileLocation{ line: line, column: column }, relative: true, row_delta: offset }
	}
	location := editorapp.parse_line_location(&editor.prompt_text) or { return none }
	return LineQuery{ location: location }
}

fn (editor &Editor) can_complete_line_column() bool {
	if editor.prompt_selection_end > 0 || editor.prompt_cursor != editor.prompt_text.len
		|| !editor.prompt_text.ends_with(':') { return false }
	prefix := editor.prompt_text[..editor.prompt_text.len - 1]
	defer { drop_owned(prefix) }
	if prefix.contains(':') { return false }
	if prefix.len == 0 || gotoline.relative_line_offset_from_text(&prefix) != none { return true }
	line := gotoline.parse_line_column(&prefix) or { return false }
	return line > 0
}

fn (editor &Editor) can_complete_line_range(cursor editorapp.Position) bool {
	if editor.prompt_selection_end > 0 || editor.prompt_cursor != editor.prompt_text.len
		|| !editor.prompt_text.ends_with('-') { return false }
	candidate := '${editor.prompt_text}${cursor.row + 1}'
	defer { drop_owned(candidate) }
	return editorapp.parse_line_location(&candidate) != none
}

fn (editor &Editor) line_fragment_completion(cursor editorapp.Position) ?string {
	if editor.prompt_selection_end > 0 || editor.prompt_cursor != editor.prompt_text.len
		|| (!editor.prompt_text.starts_with('#L') && !editor.prompt_text.starts_with('L')) { return none }
	suffix := if editor.prompt_text.ends_with('C') {
		'${cursor.column + 1}'
	} else if editor.prompt_text.ends_with('-') {
		'L${cursor.row + 1}'
	} else if editor.prompt_text.ends_with('L') {
		'${cursor.row + 1}'
	} else {
		return none
	}
	// Validate the full fragment, including range order, before offering it.
	candidate := editor.prompt_text + suffix
	defer { drop_owned(candidate) }
	if editorapp.parse_line_location(&candidate) == none { return none }
	return suffix
}

fn (mut editor Editor) complete_line_prompt() {
	cursor := editor.document().position(editor.document().cursor)
	if editor.prompt_text.len == 0 {
		editor.prompt_insert('${cursor.row + 1}:${cursor.column + 1}')
	} else if suffix := editor.line_fragment_completion(cursor) {
		editor.prompt_insert(suffix)
	} else if editor.can_complete_line_column() {
		editor.prompt_insert('${cursor.column + 1}')
	} else if editor.can_complete_line_range(cursor) {
		editor.prompt_insert('${cursor.row + 1}')
	}
}

fn (editor &Editor) line_prompt_anchor() int {
	if editor.prompt_selection_end == 0 { return editor.prompt_cursor }
	return if editor.prompt_cursor == editor.prompt_selection_start {
		editor.prompt_selection_end
	} else { editor.prompt_selection_start }
}

fn (mut editor Editor) move_line_prompt_cursor(key u64, extend bool, by_word bool) ! {
	left := key == editorplatform.key_left
	target := if key == editorplatform.key_home {
		0
	} else if key == editorplatform.key_end {
		editor.prompt_text.len
	} else if editor.prompt_selection_end > 0 && !extend {
		if left { editor.prompt_selection_start } else { editor.prompt_selection_end }
	} else if by_word {
		editor.line_word_target(&editor.prompt_text, editor.prompt_cursor, if left { -1 } else { 1 }, .address)!
	} else {
		editor.window.cluster_boundary(&editor.prompt_text, editor.prompt_cursor, if left { -1 } else { 1 })!
	}
	anchor := if extend { editor.line_prompt_anchor() } else { target }
	editor.select_line_prompt(anchor, target)
}

fn (mut editor Editor) select_line_prompt(anchor int, target int) {
	editor.prompt_cursor = target
	editor.prompt_selection_start = 0
	editor.prompt_selection_end = 0
	if target != anchor {
		editor.prompt_selection_start = imin(anchor, target)
		editor.prompt_selection_end = imax(anchor, target)
	}
	editor.needs_redraw = true
}

struct LineDraftSelection implements Copy {
	cursor int
	start  int
	end    int
}

enum LineDigitEdit {
	none
	typing
	backspace
	delete_forward
}

struct LinePromptEdit implements Owned {
	text string
	selection LineDraftSelection
}

fn (editor &Editor) line_prompt_selection() LineDraftSelection {
	return LineDraftSelection{
		cursor: editor.prompt_cursor
		start: editor.prompt_selection_start
		end: editor.prompt_selection_end
	}
}

fn (editor &Editor) line_prompt_edit() LinePromptEdit {
	return LinePromptEdit{ text: editor.prompt_text.clone(), selection: editor.line_prompt_selection() }
}

fn (mut editor Editor) record_line_edit() {
	if editor.line_undo.len >= 50 { editor.line_undo.delete(0) }
	editor.line_undo << editor.line_prompt_edit()
	editor.line_redo = []LinePromptEdit{}
}

fn (mut editor Editor) undo_line_edit(redo bool) {
	target := if redo {
		if editor.line_redo.len == 0 { return }
		editor.line_undo << editor.line_prompt_edit()
		editor.line_redo.pop()
	} else {
		if editor.line_undo.len == 0 { return }
		editor.line_redo << editor.line_prompt_edit()
		editor.line_undo.pop()
	}
	editor.prompt_cursor = target.selection.cursor
	editor.prompt_selection_start = target.selection.start
	editor.prompt_selection_end = target.selection.end
	editor.prompt_text = target.text
	editor.prompt_text_changed()
	editor.needs_redraw = true
}

fn (mut editor Editor) step_line_history(up bool) {
	if editor.line_history.entries.len == 0 { return }
	entering := editor.line_history_cursor.selection < 0
	current := editor.prompt_text.clone()
	defer { drop_owned(current) }
	target := editor.line_history.step(mut editor.line_history_cursor, &current, up) or { return }
	if entering {
		editor.line_draft_selection = editor.line_prompt_selection()
	}
	if target != editor.prompt_text { editor.record_line_edit() }
	editor.prompt_text = target
	if editor.line_history_cursor.draft == none {
		editor.line_history_cursor = QueryHistoryCursor{}
		editor.prompt_cursor = editor.line_draft_selection.cursor
		editor.prompt_selection_start = editor.line_draft_selection.start
		editor.prompt_selection_end = editor.line_draft_selection.end
	} else {
		editor.prompt_cursor = editor.prompt_text.len
		editor.prompt_selection_start = 0
		editor.prompt_selection_end = 0
	}
	editor.refresh_line_prompt()
	editor.needs_redraw = true
}

const line_paste_error = 'Paste one nonempty line into Go to Line.'

fn (editor &Editor) active_file_address(text &string) ?string {
	// Try the original text first so a build prefix can be part of a filename.
	if address := editor.diagnostic_address(text) { return address }
	reference := build_log_reference(text) or { return none }
	return editor.diagnostic_address(&reference)
}

fn (editor &Editor) diagnostic_address(text &string) ?string {
	if address := editor.file_reference_address(text) { return address }
	// GCC and Clang end include traces with a colon and separate frames
	// with commas. A continuation shares its prefix with Ruby backtraces.
	include_prefix := 'In file included from '
	if (text.starts_with(include_prefix) || text.starts_with('from '))
		&& (text.ends_with(',') || text.ends_with(':')) {
		start := if text.starts_with(include_prefix) { include_prefix.len } else { 5 }
		location := (*text)[start..text.len - 1]
		if address := editor.stack_location_address(&location) { return address }
	}
	if text.starts_with('from ') {
		frame := (*text)[5..]
		length := editor.active_path_length(&frame) or { return none }
		if length >= frame.len || frame[length] != `:` { return none }
		suffix := frame[length + 1..]
		return editorapp.ruby_frame_line_address(&suffix)
	}
	if text.contains(' on line ') {
		if address := editor.php_diagnostic_address(text) { return address }
	}
	if address := editor.stack_frame_address(text) { return address }
	frame_prefix := 'File "'
	if text.starts_with(frame_prefix) {
		frame := (*text)[frame_prefix.len..]
		length := editor.active_path_length(&frame) or { return none }
		return editorapp.traceback_line_address(&frame, length)
	}
	if text.len < 5 || (*text)[3] !in [` `, `\t`]
		|| (!text.starts_with('-->') && !text.starts_with(':::')) { return none }
	mut start := 4
	for start < text.len && (*text)[start] in [` `, `\t`] { start++ }
	reference := (*text)[start..]
	return editor.file_reference_address(&reference)
}

// Build output can prepend a timestamp and a project number or severity.
// Keep the original text unless the remaining reference matches the active file.
fn build_log_reference(text &string) ?string {
	mut start := 0
	if text.len > 1 && (*text)[0] == `[` && (*text)[1].is_digit() {
		if text.len < 12 || (*text)[9] != `]` || (*text)[10] !in [` `, `\t`] { return none }
		for i in [1, 4, 7] {
			if i > 1 && (*text)[i - 1] != `:` { return none }
			if !(*text)[i].is_digit() || !(*text)[i + 1].is_digit() { return none }
			value := ((*text)[i] - `0`) * 10 + ((*text)[i + 1] - `0`)
			if value > 59 || (i == 1 && value > 23) { return none }
		}
		start = 11
		for start < text.len && (*text)[start] in [` `, `\t`] { start++ }
	}
	mut end := start
	for end < text.len && (*text)[end].is_digit() { end++ }
	if end > start && end < text.len && (*text)[end] == `>` {
		start = end + 1
	} else if start < text.len && (*text)[start] == `[` {
		for marker in ['[ERROR]', '[WARNING]'] {
			end = start + marker.len
			if end < text.len && (*text)[end] in [` `, `\t`] && (*text)[start..end] == marker {
				start = end + 1
				break
			}
		}
	}
	for start < text.len && (*text)[start] in [` `, `\t`] { start++ }
	if start == 0 || start == text.len { return none }
	return (*text)[start..]
}

fn (editor &Editor) php_diagnostic_address(text &string) ?string {
	prefix := 'thrown in '
	if text.starts_with(prefix) {
		return editor.marked_stack_line_address(text, prefix.len, ' on line ')
	}
	start := if text.starts_with('PHP ') { 4 } else { 0 }
	colon := text.index_u8(`:`)
	if colon <= start { return none }
	label := (*text)[start..colon]
	if label !in ['Warning', 'Notice', 'Deprecated', 'Fatal error', 'Parse error',
		'Recoverable fatal error', 'Strict Standards'] {
		return none
	}
	// Both the message and the filename can contain " in ". Check the
	// absolute and project-relative spellings against the end of the message.
	marker := ' on line '
	end := text.last_index(marker) or { return none }
	path := &editor.tabs[editor.active_tab].document.path
	if path.len == 0 { return none }
	relative := editor.project.tree.relative_path(path) or { ''.to_owned() }
	defer { drop_owned(relative) }
	for length in [path.len, relative.len, relative.len + 2] {
		separator := end - length - 4
		if separator <= colon + 1 || text.index_after_(' in ', separator) != separator { continue }
		if address := editor.marked_stack_line_address(text, separator + 4, marker) { return address }
	}
	return none
}

fn debugger_number_end(text &string, start int) ?int {
	mut end := start
	for end < text.len && (*text)[end].is_digit() { end++ }
	if end == start { return none }
	return end
}

// GDB can prefix a breakpoint stop with Thread N "name" hit or Thread N hit.
fn gdb_thread_stop(text &string) ?string {
	mut end := debugger_number_end(text, 'Thread '.len) or { return none }
	if text.index_after_(' "', end) == end {
		end += 2
		for end < text.len && (*text)[end] != `"` { end++ }
		if end == text.len { return none }
		end++
	}
	if text.index_after_(' hit ', end) != end { return none }
	return (*text)[end + ' hit '.len..]
}

fn debugger_address_end(text &string, start int) ?int {
	if text.index_after_('0x', start) != start { return none }
	mut end := start + 2
	for end < text.len && (*text)[end].is_hex_digit() { end++ }
	if end == start + 2 { return none }
	return end
}

// GDB's "info line" puts the source line before the quoted filename.
// Lines without executable code use "is at" instead of "starts at".
fn (editor &Editor) gdb_info_line_address(text &string) ?string {
	start := 'Line '.len
	end := debugger_number_end(text, start) or { return none }
	marker := ' of "'
	if text.index_after_(marker, end) != end { return none }
	frame := (*text)[end + marker.len..]
	length := editor.active_path_length(&frame) or { return none }
	for suffix in ['" starts at address ', '" is at address '] {
		if frame.index_after_(suffix, length) != length { continue }
		address_end := debugger_address_end(&frame, length + suffix.len) or { return none }
		if address_end < frame.len && frame[address_end] != ` ` { return none }
		line := (*text)[start..end]
		if editorapp.parse_line_location(&line) == none { return none }
		return line
	}
	return none
}

// GDB reports a new breakpoint as "N at 0x…: file PATH, line N.".
fn (editor &Editor) gdb_breakpoint_address(text &string, number_end int) ?string {
	if !text.ends_with('.') { return none }
	end := debugger_address_end(text, number_end + ' at '.len) or { return none }
	marker := ': file '
	if text.index_after_(marker, end) != end { return none }
	frame := (*text)[..text.len - 1]
	return editor.marked_stack_line_address(&frame, end + marker.len, ', line ')
}

// Parse the fixed columns of "info breakpoints" without splitting the
// function or source path on spaces.
fn (editor &Editor) gdb_breakpoint_row(text &string) ?string {
	mut end := debugger_number_end(text, 0) or { return none }
	// N.M rows omit Type and Disp. A disabled parent changes y to y-.
	child := end < text.len && (*text)[end] == `.`
	if child {
		end = debugger_number_end(text, end + 1) or { return none }
	}
	first_column := if child { 2 } else { 0 }
	for column in first_column .. 3 {
		start := end
		for end < text.len && (*text)[end] in [` `, `\t`] { end++ }
		if end == start { return none }
		word := end
		for end < text.len && (*text)[end] !in [` `, `\t`] { end++ }
		value := (*text)[word..end]
		if (column == 0 && value != 'breakpoint') || (column == 1 && value !in ['keep', 'del', 'dis'])
			|| (column == 2 && value !in ['y', 'n'] && !(child && value == 'y-')) { return none }
	}
	for end < text.len && (*text)[end] in [` `, `\t`] { end++ }
	address_end := debugger_address_end(text, end) or { return none }
	if text.index_after_(' in ', address_end) != address_end { return none }
	frame := (*text)[address_end + 4..]
	separator := debugger_source_separator(&frame) or { return none }
	if separator == 0 { return none }
	location := frame[separator + 4..]
	return editor.stack_location_address(&location)
}

fn (editor &Editor) numbered_frame_address(text &string, prefix string) ?string {
	mut start := debugger_number_end(text, prefix.len) or { return none }
	lldb := prefix in ['frame #', '* frame #']
	if lldb {
		if start == text.len || (*text)[start] != `:` { return none }
		start++
	} else if prefix != '#' {
		if text.index_after_(' at ', start) == start {
			return editor.gdb_breakpoint_address(text, start)
		}
		// A breakpoint with multiple locations can stop at e.g. 2.1.
		if start < text.len && (*text)[start] == `.` {
			start = debugger_number_end(text, start + 1) or { return none }
		}
		if start == text.len || (*text)[start] != `,` { return none }
		start++
	}
	if start == text.len || (*text)[start] !in [` `, `\t`] { return none }
	frame := (*text)[start..].trim_space()
	// PHP and GDB both start with #N. Prefer an explicit PHP path.
	if prefix == '#' {
		if length := editor.active_path_length(&frame) {
			if length < frame.len && frame[length] == `(` {
				return editorapp.parenthesized_line_address(&frame, length)
			}
		}
	}
	separator := debugger_source_separator(&frame) or { return none }
	if separator == 0 || (!lldb && frame[separator - 1] != `)`) { return none }
	location := frame[separator + 4..]
	return editor.stack_location_address(&location)
}

// The first " at " outside the argument list starts the full source path.
// Both argument values and filenames can contain the same delimiter.
fn debugger_source_separator(frame &string) ?int {
	mut depth := 0
	mut quote := u8(0)
	mut escaped := false
	for i, ch in *frame {
		if quote != 0 {
			if escaped {
				escaped = false
			} else if ch == `\\` {
				escaped = true
			} else if ch == quote {
				quote = 0
			}
			continue
		}
		if ch == `(` {
			depth++
		} else if ch == `)` && depth > 0 {
			depth--
		} else if depth > 0 && ch in [`"`, `'`] {
			quote = ch
		} else if depth == 0 && ch == ` ` && i + 4 <= frame.len && (*frame)[i..i + 4] == ' at ' {
			return i
		}
	}
	return none
}

// LLDB prints "Breakpoint N" when setting a breakpoint and "N.M" for
// each location in the list. The address that follows is not a source column.
fn (editor &Editor) lldb_breakpoint_address(text &string) ?string {
	creating := text.starts_with('Breakpoint ')
	start := if creating { 'Breakpoint '.len } else { 0 }
	mut end := debugger_number_end(text, start) or { return none }
	if !creating {
		if end == text.len || (*text)[end] != `.` { return none }
		end = debugger_number_end(text, end + 1) or { return none }
	}
	marker := ': where = '
	if text.index_after_(marker, end) != end { return none }
	frame := (*text)[end + marker.len..]
	separator := debugger_source_separator(&frame) or { return none }
	address_marker := ', address = '
	address := frame.last_index(address_marker) or { return none }
	if separator == 0 || address <= separator + 4 || address + address_marker.len == frame.len {
		return none
	}
	location := frame[separator + 4..address]
	return editor.stack_location_address(&location)
}

fn (editor &Editor) stack_frame_address(text &string) ?string {
	if text.starts_with('Line ') {
		if address := editor.gdb_info_line_address(text) { return address }
	}
	for prefix in ['#', 'frame #', '* frame #'] {
		if text.starts_with(prefix) { return editor.numbered_frame_address(text, prefix) }
	}
	if text.len > 0 && (*text)[0].is_digit() && text.contains(' in ') {
		if address := editor.gdb_breakpoint_row(text) { return address }
	}
	if text.contains(': where = ') {
		if address := editor.lldb_breakpoint_address(text) { return address }
	}
	stop := if text.starts_with('Thread ') { gdb_thread_stop(text) or { *text } } else { *text }
	for prefix in ['Breakpoint ', 'Temporary breakpoint '] {
		if stop.starts_with(prefix) { return editor.numbered_frame_address(&stop, prefix) }
	}
	if text.starts_with('at ') {
		frame := (*text)[3..].trim_space()
		if address := editor.stack_location_address(&frame) { return address }
		if address := editor.dotnet_frame_address(&frame) { return address }
		if frame.ends_with(')') {
			open := frame.index_u8(`(`)
			if open < 0 { return none }
			location := frame[open + 1..frame.len - 1]
			return editor.stack_location_address(&location)
		}
		if frame.starts_with('async ') {
			location := frame[6..]
			return editor.stack_location_address(&location)
		}
		return none
	}
	// Split at the first @ so scoped packages in the path stay intact.
	// A directory or URL prefix isn't a JavaScript function name.
	separator := text.index_u8(`@`)
	if separator < 0 { return none }
	for i in 0 .. separator {
		ch := (*text)[i]
		if ch < 128 && !ch.is_alnum() && ch !in [`_`, `$`, `.`, `<`, `>`, `*`, ` `] { return none }
	}
	location := (*text)[separator + 1..]
	return editor.stack_location_address(&location)
}

// .NET separates the method signature from its source path with ") in ".
// Read the final line marker so spaces and colons in the path stay intact.
fn (editor &Editor) dotnet_frame_address(frame &string) ?string {
	separator := ') in '
	close := frame.index(separator) or { return none }
	open := frame.index_u8(`(`)
	if open <= 0 || open >= close { return none }
	return editor.marked_stack_line_address(frame, close + separator.len, ':line ')
}

fn (editor &Editor) marked_stack_line_address(frame &string, start int, marker string) ?string {
	end := frame.last_index(marker) or { return none }
	if end <= start { return none }
	path := (*frame)[start..end]
	if !editor.stack_path_matches(&path) { return none }
	line := (*frame)[end + marker.len..]
	for ch in line {
		if !ch.is_digit() { return none }
	}
	if editorapp.parse_line_location(&line) == none { return none }
	return line
}

// Try path:line before path:line:column so a numeric suffix on the
// active filename stays part of the path.
fn (editor &Editor) stack_location_address(location &string) ?string {
	mut end := location.len
	for _ in 0 .. 2 {
		last := end
		for end > 0 && (*location)[end - 1].is_digit() { end-- }
		if end == last || end <= 1 || (*location)[end - 1] != `:` { return none }
		end--
		path := (*location)[..end]
		if !editor.stack_path_matches(&path) { continue }
		address := (*location)[end + 1..]
		if editorapp.parse_line_location(&address) == none { return none }
		return address
	}
	return none
}

fn (editor &Editor) stack_path_matches(path &string) bool {
	if editorapp.is_file_url_reference(path) {
		if path.contains('#') || path.contains('?') { return false }
		target := editorapp.local_file_url_document(path) or { return false }
		defer { drop_owned(target) }
		return target.path == editor.document().path
	}
	length := editor.active_path_length(path) or { return false }
	return length == path.len
}

fn (editor &Editor) file_reference_address(text &string) ?string {
	// Give literal filenames containing quotes precedence.
	if address := editor.match_file_address(text) { return address }
	unquoted := editorapp.unquote_line_reference(text) or { return none }
	defer { drop_owned(unquoted) }
	return editor.match_file_address(&unquoted)
}

fn (editor &Editor) active_path_length(text &string) ?int {
	path := &editor.tabs[editor.active_tab].document.path
	if path.len == 0 { return none }
	if text.starts_with(*path) { return path.len }
	relative := editor.project.tree.relative_path(path) or { return none }
	defer { drop_owned(relative) }
	start := if text.starts_with('./') { 2 } else { 0 }
	if text.index_after_(relative, start) != start { return none }
	return start + relative.len
}

fn (editor &Editor) match_file_address(text &string) ?string {
	if !text.contains(':') && !text.contains('#L') && !text.contains('(') { return none }
	if editorapp.is_file_url_reference(text) {
		return editor.document().local_link_address(text)
	}
	// A numeric filename must not turn an ordinary line:column into a line.
	if editorapp.parse_line_location(text) != none || gotoline.relative_line_offset_from_text(text) != none {
		return none
	}
	length := editor.active_path_length(text) or { return none }
	if length >= text.len { return none }
	if (*text)[length] == `(` { return editorapp.parenthesized_line_address(text, length) }
	if (*text)[length] == `:` && length + 1 < text.len && (*text)[length + 1] == `(` {
		return editorapp.parenthesized_line_address(text, length + 1)
	}
	suffix := (*text)[length + 1..]
	if (*text)[length] == `#` { return editorapp.fragment_address(&suffix) }
	if (*text)[length] != `:` { return none }
	if suffix.starts_with('[') { return editorapp.maven_line_address(&suffix) }
	if suffix.len == 0 || !suffix[0].is_digit() { return none }
	if editorapp.parse_line_location(&suffix) != none { return suffix }
	if address := editorapp.go_frame_line_address(&suffix) { return address }
	if address := editorapp.ruby_frame_line_address(&suffix) { return address }
	// Compilers often follow the location with a colon and a message.
	for i, ch in suffix {
		if ch.is_digit() { continue }
		if ch != `:` { return none }
		if i + 1 < suffix.len && suffix[i + 1] !in [` `, `\t`] { continue }
		address := suffix[..i]
		if editorapp.parse_line_location(&address) == none { return none }
		return address
	}
	return none
}

// Return the byte after a complete SGR style or OSC 8 hyperlink control.
// Ignore the link target and let the visible label go through normal parsing.
fn line_paste_control_end(text &string, start int) ?int {
	if start + 1 >= text.len { return none }
	mut end := start + 2
	if (*text)[start + 1] == `[` {
		for end < text.len && ((*text)[end].is_digit() || (*text)[end] in [`;`, `:`]) { end++ }
		if end < text.len && (*text)[end] == `m` { return end + 1 }
		return none
	}
	if (*text)[start + 1] != `]` || end + 1 >= text.len || (*text)[end] != `8`
		|| (*text)[end + 1] != `;` { return none }
	end += 2
	mut has_separator := false
	for end < text.len {
		ch := (*text)[end]
		if ch == `;` { has_separator = true }
		if has_separator && ch == 0x07 { return end + 1 }
		if has_separator && ch == 0x1b && end + 1 < text.len && (*text)[end + 1] == `\\` {
			return end + 2
		}
		// Never skip a line break or swallow another escape in malformed input.
		if ch < 0x20 { return none }
		end++
	}
	return none
}

fn clean_line_paste(text &string) string {
	if !text.contains('\x1b') { return text.trim_space() }
	mut plain := strings.new_builder(text.len)
	defer { drop_owned(plain) }
	mut i := 0
	for i < text.len {
		if (*text)[i] == 0x1b {
			if end := line_paste_control_end(text, i) {
				i = end
				continue
			}
		}
		plain.write_u8((*text)[i])
		i++
	}
	value := plain.str()
	defer { drop_owned(value) }
	return value.trim_space()
}

fn (mut editor Editor) paste_line_address(text &string) {
	address := clean_line_paste(text)
	if address.len == 0 || address.contains('\n') || address.contains('\r') || address.contains('\x00') {
		editor.report(line_paste_error)
		return
	}
	if editor.prompt_text.len == 0 || (editor.prompt_selection_start == 0 && editor.prompt_selection_end == editor.prompt_text.len) {
		if location := editor.active_file_address(&address) {
			editor.prompt_insert(location)
			return
		}
	}
	editor.prompt_insert(address)
}

fn (mut editor Editor) refresh_line_prompt() {
	if editor.line_prompt_invalid || editor.status == line_paste_error {
		editor.line_prompt_invalid = false
		editor.status = ''
	}
	// Preview autoscroll briefly shows the macOS scrollbars.
	$if macos {
		cursor := editor.document().position(editor.document().cursor)
		if _ := editor.line_query(cursor) { editor.show_scrollbars() }
	}
}

fn (mut editor Editor) submit_line_prompt(extend bool) {
	if editor.prompt_text.len == 0 {
		editor.dismiss_prompt()
		editor.needs_redraw = true
		return
	}
	cursor := editor.document().position(editor.document().cursor)
	query := editor.line_query(cursor) or {
		editor.line_prompt_invalid = true
		editor.report('Enter a positive line number, line:column, :column, ascending first-last range, or relative offset.')
		return
	}
	if editor.line_history.entries.len == 0 || editor.line_history.entries.last() != editor.prompt_text {
		editor.line_history.add(mut editor.line_history_cursor, editor.prompt_text.clone())
	}
	origin := editor.navigation_location()
	editor.dismiss_prompt()
	editor.status = ''
	if query.row_delta != none && editor.document().has_other_selections() {
		delta := query.row_delta or { i64(0) }
		document := editor.document()
		mut moved := []editorapp.SelectionState{cap: document.selection_count()}
		for selection in document.selections() {
			row := shifted_line(document.position(selection.cursor).row, delta, document.line_count())
			target := location_offset(document, row, query.location.column)
			moved << editorapp.SelectionState{
				id: selection.id
				anchor: if extend { selection.anchor } else { target }
				cursor: target
			}
		}
		editor.tabs[editor.active_tab].document.set_selections(&moved)
		editor.reveal_current_selection(none, false)
		if !editor.tabs[editor.active_tab].soft_wrap && editor.document().has_other_selections() {
			mut others := map[int]int{}
			for selection in editor.document().other_selections() {
				others[editor.document().position(selection.cursor).row] = selection.cursor
			}
			x := editor.line_jump_scroll(editor.document().cursor, &others) or {
				editor.report(err.msg())
				editor.tabs[editor.active_tab].scroll_x
			}
			editor.tabs[editor.active_tab].scroll_x = x
		}
	} else if extend && query.location.end_line == none {
		document := editor.document()
		row, _ := location_rows(&query.location, document.line_count() - 1)
		target := location_offset(document, row, query.location.column)
		editor.reveal_selection(document.anchor, target, none, false)
	} else {
		editor.go_to_location(query.location)
	}
	editor.record_navigation(origin)
}

struct LinePreview implements Copy {
	line          DisplayLine
	last_row      int
	offset        int
	scroll_x      f64
	destinations  int
	relative      bool
	selects_range bool
}

fn (mut editor Editor) jump_caret_x(row int, offset int) !f64 {
	document := editor.document()
	text := document.line(row)
	defer { drop_owned(text) }
	return editor.window.caret_x(&text, editor.font_size, offset - document.line_start(row))
}

fn (mut editor Editor) line_jump_scroll(offset int, others &map[int]int) !f64 {
	if editor.tabs[editor.active_tab].soft_wrap { return 0 }
	row := editor.document().position(offset).row
	x := editor.jump_caret_x(row, offset)!
	primary := editor.horizontal_offset_to_reveal(x)
	if others.len == 0 || others.len >= editor.visible_rows() { return primary }
	// A short line can clamp the same requested column far to the left
	// of a longer line. Measure actual glyph positions on each row.
	mut left := x
	mut right := x
	mut first := row
	mut last := row
	for other, target in *others {
		first = imin(first, other)
		last = imax(last, other)
		if last - first >= editor.visible_rows() { return primary }
		position := editor.jump_caret_x(other, target)!
		left = fmin(left, position)
		right = fmax(right, position)
	}
	scroll := editor.horizontal_offset_from(right, fmin(left, primary))
	return if scroll <= left { scroll } else { primary }
}

fn (mut editor Editor) line_preview(query &LineQuery, mut other_targets map[int]int) !LinePreview {
	active := editor.active_tab
	document := &editor.tabs[active].document
	location := &query.location
	row, last_row := location_rows(location, document.line_count() - 1)
	if delta := query.row_delta {
		// All destinations on the same logical row share the requested column.
		for selection in document.other_selections() {
			other := shifted_line(document.position(selection.cursor).row, delta, document.line_count())
			if other != row && other !in other_targets {
				other_targets[other] = location_offset(document, other, location.column)
			}
		}
	}
	offset := location_offset(document, row, location.column)
	line_offset := offset - document.line_start(row)
	line := editor.display_line(row, line_offset)!
	scroll_x := editor.line_jump_scroll(offset, &other_targets)!
	return LinePreview{
		line: line
		last_row: last_row
		offset: offset
		scroll_x: scroll_x
		destinations: 1 + other_targets.len
		relative: query.relative
		selects_range: location.end_line != none
	}
}

// Zed's modal layer places modals 80 points below the window's top,
// centered in the window. GoToLine is 24 rems wide, with a 31-point input
// section and a 30.5-point label section inside its 1-point border.
const zed_modal_top = 80.0
const zed_line_prompt_height = 64.5
const zed_line_input_height = 31.0
const line_prompt_gap = 6.0

fn line_prompt_covers(x f64, y f64, width f64, height f64, caret editorplatform.Rect) bool {
	// The border extends one point beyond the panel.
	return x - 1 < caret.x + caret.width && caret.x < x + width + 1
		&& y - 1 < caret.y + caret.height && caret.y < y + height + 1
}

fn (editor &Editor) line_prompt_bounds(preview_caret ?editorplatform.Rect) editorplatform.Rect {
	$if macos {
		width := fmin(384, fmax(1, f64(editor.width) - 16))
		return editorplatform.Rect{
			x: math.round((editor.width - width) / 2)
			y: zed_modal_top - title_bar_band
			width: width
			height: zed_line_prompt_height
		}
	}
	width := fmin(384, fmax(1, f64(editor.width) - 16))
	height := 62.0
	mut x := (editor.width - width) / 2
	mut y := fmin(80, fmax(1, (editor.height - 64) / 2))
	if caret := preview_caret {
		if line_prompt_covers(x, y, width, height, caret) {
			below := caret.y + caret.height + line_prompt_gap
			above := caret.y - height - line_prompt_gap
			right := caret.x + caret.width + line_prompt_gap
			left := caret.x - width - line_prompt_gap
			if below + height < editor.height {
				y = below
			} else if above >= 1 {
				y = above
			} else if right + width < editor.width {
				x = right
			} else if left >= 1 {
				x = left
			}
		}
	}
	return editorplatform.Rect{ x: x, y: y, width: width, height: height }
}

// Carets arrive in display order. Sweep down, then up, so moving past one
// caret never covers a previously checked row. Keep the primary caret's
// placement if neither direction has room for the whole dialog.
fn (editor &Editor) clear_line_prompt_bounds(preferred editorplatform.Rect, carets &[]editorplatform.Rect) editorplatform.Rect {
	if carets.len < 2 { return preferred }
	for down in [true, false] {
		mut y := preferred.y
		for i in 0 .. carets.len {
			caret := (*carets)[if down { i } else { carets.len - 1 - i }]
			if !line_prompt_covers(preferred.x, y, preferred.width, preferred.height, caret) { continue }
			y = if down { caret.y + caret.height + line_prompt_gap } else { caret.y - preferred.height - line_prompt_gap }
		}
		if y >= 1 && y + preferred.height < editor.height {
			return editorplatform.Rect{ ...preferred, y: y }
		}
	}
	return preferred
}

fn line_prompt_input(bounds editorplatform.Rect) editorplatform.Rect {
	$if macos {
		return editorplatform.Rect{ x: bounds.x + 1, y: bounds.y + 1, width: fmax(1, bounds.width - 2), height: zed_line_input_height }
	}
	return editorplatform.Rect{ x: bounds.x + 8, y: bounds.y + 2,
		width: fmax(1, bounds.width - 16), height: 30 }
}

fn (mut editor Editor) press_line_prompt(event &editorplatform.Event) ! {
	// Mouse events use the placement from the last drawn frame.
	bounds := editor.line_prompt_frame or { editor.line_prompt_bounds(none) }
	if !contains_point(bounds, event.x, event.y) {
		editor.cancel_prompt()
		return
	}
	field := line_prompt_input(bounds)
	if !contains_point(field, event.x, event.y) { return }
	extend := event.modifiers & editorplatform.mod_shift != 0
	if !extend && event.click_count >= 3 {
		editor.select_line_prompt(0, editor.prompt_text.len)
		return
	}
	editor.position_line_prompt(event.x, extend)!
	if !extend && event.click_count == 2 {
		// Hit testing returns the nearest insertion point on either side of
		// a digit. Leave signs and separators in place when replacing it.
		mut start := editor.prompt_cursor
		mut end := start
		for start > 0 && editor.prompt_text[start - 1].is_digit() { start-- }
		for end < editor.prompt_text.len && editor.prompt_text[end].is_digit() { end++ }
		editor.select_line_prompt(start, end)
		return
	}
	editor.line_prompt_dragging = true
}

fn (mut editor Editor) position_line_prompt(x f64, extend bool) ! {
	anchor := editor.line_prompt_anchor()
	field := line_prompt_input(editor.line_prompt_frame or { editor.line_prompt_bounds(none) })
	$if macos {
		editor.press_ui_field(field.x + 8, x)!
	} $else {
		editor.press_prompt_input(field, editor.font_size, x)!
	}
	if extend { editor.select_line_prompt(anchor, editor.prompt_cursor) }
}

// Zed's help calls a column a character.
const line_unit = $if macos { 'character' } $else { 'column' }

fn (editor &Editor) line_prompt_help_color() editorplatform.Color {
	return if editor.line_prompt_invalid { editor.theme.error_color } else { editor.theme.muted }
}

fn (editor &Editor) line_prompt_help(cursor editorapp.Position, preview ?LinePreview) string {
	if editor.line_prompt_invalid {
		if editor.prompt_text.starts_with('#L') || editor.prompt_text.starts_with('L') {
			return 'Try #L12, #L12C3, or #L12-L15.'
		}
		if editor.prompt_text.contains(':') { return 'Invalid address. Try 12:3, :3, or +5:3.' }
		if editor.prompt_text.index_u8(`-`) > 0 { return 'Use an ascending line range like 12-15.' }
		return 'Invalid address. Try 12, +5, or -3.'
	}
	if target := preview {
		line := target.line.row + 1
		if target.selects_range {
			last := target.last_row + 1
			if line == last { return 'Select line ${line}' }
			return 'Select lines ${line}–${last}'
		}
		if editor.document().has_other_selections() {
			col := editor.document().position(target.offset).column + 1
			if target.destinations == 1 { return '1 destination at ${line}:${col}' }
			return '${target.destinations} destinations · Newest at ${line}:${col}'
		}
		column := if editor.prompt_text.contains(':') || editor.prompt_text.contains('C') {
			editor.document().position(target.offset).column + 1
		} else {
			0
		}
		if target.relative {
			offset := target.line.row - cursor.row
			sign := if offset >= 0 { '+' } else { '' }
			if column > 0 { return 'Go to line ${line}, ${line_unit} ${column} (${sign}${offset} from current)' }
			return 'Go to line ${line} (${sign}${offset} from current)'
		}
		if column > 0 { return 'Go to line ${line}, ${line_unit} ${column}' }
		return 'Go to line ${line}'
	}
	if suffix := editor.line_fragment_completion(cursor) {
		defer { drop_owned(suffix) }
		return 'Tab to complete ${editor.prompt_text}${suffix}'
	}
	if editor.can_complete_line_range(cursor) {
		return 'Press Tab to end the range at line ${cursor.row + 1}.'
	}
	if editor.document().has_other_selections() {
		return '${editor.document().selection_count()} carets · +5 or :3 each · 12:3 to merge'
	}
	if editor.can_complete_line_column() { return 'Press Tab to use column ${cursor.column + 1}.' }
	if editor.prompt_text.len > 0 {
		return 'Try 12, 12:3, :3, 12-15, or +5.'
	}
	if editor.document().has_selection() {
		return 'Shift+Tab to use the selected lines.'
	}
	count := editor.tabs[editor.active_tab].document.line_count()
	return 'Current Line: ${cursor.row + 1} of ${count} (column ${cursor.column + 1})'
}

fn (mut editor Editor) draw_line_prompt(cursor editorapp.Position, preview ?LinePreview, bounds editorplatform.Rect) ! {
	$if macos {
		editor.draw_zed_line_prompt(bounds, cursor, preview)!
		return
	}
	editor.window.fill_rect(editorplatform.Rect{ x: bounds.x - 1, y: bounds.y - 1,
		width: bounds.width + 2, height: bounds.height + 2 }, editor.theme.border)!
	editor.window.fill_rect(bounds, editor.theme.panel)!
	editor.window.push_clip(bounds)!
	editor.window.fill_rect(editorplatform.Rect{ x: bounds.x, y: bounds.y + 34,
		width: bounds.width, height: 1 }, editor.theme.border)!
	placeholder := '${cursor.row + 1}:${cursor.column + 1}'
	defer { drop_owned(placeholder) }
	editor.draw_prompt_input(line_prompt_input(bounds), editor.font_size, &placeholder)!
	help := editor.line_prompt_help(cursor, preview)
	defer { drop_owned(help) }
	editor.window.draw_ui_text(&help, bounds.x + 8, bounds.y + 39, 14, editor.line_prompt_help_color())!
	editor.window.pop_clip()!
	editor.line_prompt_frame = bounds
}
