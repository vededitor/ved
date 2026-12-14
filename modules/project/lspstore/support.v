module lspstore

import json2
import math

// External GPUI, filesystem, protocol and Buffer objects enter this module as
// owned snapshots and numeric handles. A request is not complete until its host
// supplies a result. All mutation is explicit under V's ownership checker.
pub enum PathStyle {
	unix
	windows
}

pub struct PointUtf16 implements IClone {
pub mut:
	row    int
	column int
}

pub struct LspRange implements IClone {
pub mut:
	start PointUtf16
	end   PointUtf16
}

pub struct OffsetRange implements IClone {
pub mut:
	start int
	end   int
}

pub struct TextEdit implements IClone {
pub mut:
	range         LspRange
	new_text      string
	annotation_id ?string
}

pub struct BufferEdit implements IClone {
pub mut:
	old_range LspRange
	new_range LspRange
	text      string
	version   u64
}

pub struct LanguageScope implements IClone {
pub mut:
	range           LspRange
	allowed_servers []string
}

pub struct Transaction implements IClone {
pub mut:
	id             u64
	buffer_id      u64
	version_before u64
	version_after  u64
	edits          []TextEdit
	text_before    string
	text_after     string
}

pub struct ProjectTransaction implements IClone {
pub mut:
	transactions map[u64]Transaction
}

pub struct ProjectPath implements IClone {
pub mut:
	worktree_id u64
	path        string
}

pub struct WorktreeEntry implements IClone {
pub mut:
	id         u64
	path       string
	is_dir     bool
	is_ignored bool
	is_private bool
	mtime      i64
}

pub struct Worktree implements IClone {
pub mut:
	id             u64
	abs_path       string
	root_name      string
	path_style     PathStyle
	is_local       bool = true
	is_dir         bool = true
	case_sensitive bool = true
	trusted        bool = true
	visible        bool = true
	scan_complete  bool = true
	entries        map[string]WorktreeEntry
	external_paths map[string]string
}

pub struct Language implements IClone {
pub mut:
	name            string
	language_id     string
	server_names    []string
	file_extensions []string
	word_characters string
	loaded          bool = true
	plain_text      bool
}

pub struct Buffer implements IClone {
pub mut:
	id      u64
	text    string
	version u64
	// Numeric generations are snapshot identities. Causal waits use this vector.
	version_vector                     map[u64]u64
	saved_version                      u64
	saved_version_vector               map[u64]u64
	saved_text                         string
	saved_mtime                        i64
	language_name                      string
	file                               ?BufferFile
	has_file                           bool
	is_local                           bool = true
	worktree_id                        u64
	abs_path                           string
	relative_path                      string
	read_only                          bool
	dirty                              bool
	transaction_id                     ?u64
	open_transaction                   bool
	most_recent_edit                   ?u64
	undo_transactions                  []Transaction
	edits                              []BufferEdit
	line_ending                        string = '\n'
	diagnostics                        map[u64][]DiagnosticEntry
	completion_triggers                map[u64][]string
	modeline                           ?ModelineSettings
	content_language_detection_enabled bool = true
	contains_unknown_injections        bool
	language_scopes                    []LanguageScope
	completions_lsp                    bool = true
	completion_timeout_ms              i64  = 120000
	linked_edits                       bool = true
	tab_size                           int  = 4
	insert_spaces                      bool = true
	autoindent_pending                 bool
	autoindent_request                 u64
	formatting_settings                FormattingSettings
}

pub struct HostEffect implements IClone {
pub mut:
	kind   string
	target u64
	values map[string]string
}

pub struct HostRequest implements IClone {
pub mut:
	id                 u64
	server_id          u64
	method             string
	payload            string
	complete           bool
	completed_sequence u64
	cancelled          bool
	result             string
	error              string
	error_code         int
	error_data         ?string
	retrigger          bool
}

pub struct RequestResult implements IClone {
pub mut:
	result     string
	error      string
	error_code int
	error_data ?string
	retrigger  bool
}

// A result can fail, remain pending, or carry a value. V keeps the result and
// optional layers explicit rather than accepting Rust's Result<Option<T>> syntax.
pub struct Pending[T] {
pub mut:
	value ?T
}

pub struct LspContext implements IClone {
pub mut:
	buffers                     map[u64]Buffer
	worktrees                   map[u64]Worktree
	languages                   map[string]Language
	servers                     map[u64]LanguageServer
	requests                    map[u64]HostRequest
	effects                     []HostEffect
	now_ms                      i64
	request_timeout_ms          i64 = 120000
	next_id                     u64 = 1
	notifications               u64
	env                         map[string]string
	buffer_environments         map[u64]map[string]string
	canonical_paths             map[string]string
	path_resolution_operations  map[u64]PathResolutionOperation
	format_operations           map[u64]FormatOperation
	format_buffer_operations    map[u64]FormatBufferOperation
	formatter_operations        map[u64]FormatterOperation
	code_action_kind_operations map[u64]CodeActionKindOperation
	symbol_label_operations     map[u64]SymbolLabelOperation
	prompt_requests             map[u64]LanguageServerPromptRequest
	show_document_requests      map[u64]LanguageServerShowDocumentRequest
	modeline_results            map[u64]ModelineSettings
}

pub fn (mut cx LspContext) allocate_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (mut cx LspContext) emit(kind string, target u64, values map[string]string) {
	cx.effects << HostEffect{ kind: kind, target: target, values: values }
}

pub fn (mut cx LspContext) notify() { cx.notifications++ }

pub fn (mut cx LspContext) begin_request(server_id u64, method string, payload string) u64 {
	id := cx.allocate_id()
	cx.requests[id] = HostRequest{ id: id, server_id: server_id, method: method.clone(), payload: payload.clone() }
	cx.emit('request', server_id, {
		'request_id': id.str()
		'method':     method
		'payload':    payload
	})
	return id
}

pub fn (mut cx LspContext) complete_request(id u64, result RequestResult) ! {
	mut request := cx.requests[id] or { return error('unknown request ${id}') }
	if request.cancelled { return error('request ${id} was cancelled') }
	if request.complete { return error('request ${id} already completed') }
	request.complete = true
	request.completed_sequence = cx.allocate_id()
	request.result = result.result.clone()
	request.error = result.error.clone()
	request.error_code = result.error_code
	request.error_data = result.error_data
	request.retrigger = lsp_pull_cancelled_with_retrigger(request)
	cx.requests[id] = request
}

pub fn (cx &LspContext) request_result(id u64) !Pending[string] {
	request := cx.requests[id] or { return error('unknown request ${id}') }
	if request.cancelled { return error('request cancelled') }
	if !request.complete { return Pending[string]{} }
	if request.error != '' { return error(request.error) }
	return Pending[string]{ value: request.result.clone() }
}

pub fn (mut cx LspContext) cancel_request(id u64) {
	if mut request := cx.requests[id] {
		if !request.complete && !request.cancelled {
			request.cancelled = true
			cx.requests[id] = request.clone()
			cx.emit('lsp.cancel_request', request.server_id, {
				'id': id.str()
			})
		}
	}
}

pub fn (mut cx LspContext) log(message string) {
	cx.emit('log', 0, {
		'message': message
	})
}

pub fn version_observes(actual map[u64]u64, required map[u64]u64) bool {
	for replica, tick in required { if actual[replica] < tick { return false } }
	return true
}

pub fn point_cmp(a PointUtf16, b PointUtf16) int {
	if a.row != b.row { return if a.row < b.row { -1 } else { 1 } }
	if a.column != b.column { return if a.column < b.column { -1 } else { 1 } }
	return 0
}

pub fn point_min(a PointUtf16, b PointUtf16) PointUtf16 {
	return if point_cmp(a, b) <= 0 { a } else { b }
}

pub fn point_max(a PointUtf16, b PointUtf16) PointUtf16 {
	return if point_cmp(a, b) >= 0 { a } else { b }
}

pub fn offset_for_utf16_point(text string, point PointUtf16) int {
	mut row := 0
	mut column := 0
	mut offset := 0
	for ch in text.runes() {
		if row == point.row && column >= point.column { return offset }
		if row > point.row { return offset }
		if ch == `\n` {
			if row == point.row { return offset }
			row++
			column = 0
		} else {
			units := if u32(ch) > 0xffff { 2 } else { 1 }
			if row == point.row && column + units > point.column { return offset }
			column += units
		}
		offset += ch.str().len
	}
	return text.len
}

pub fn utf16_point_for_offset(text string, wanted int) PointUtf16 {
	limit := math.clamp(wanted, 0, text.len)
	mut point := PointUtf16{}
	mut offset := 0
	for ch in text.runes() {
		width := ch.str().len
		if offset + width > limit { break }
		offset += width
		if ch == `\n` {
			point.row++
			point.column = 0
		} else {
			point.column += if u32(ch) > 0xffff { 2 } else { 1 }
		}
	}
	return point
}

pub fn advance_utf16_point(start PointUtf16, text string) PointUtf16 {
	mut point := start
	for ch in text.runes() {
		if ch == `\n` {
			point.row++
			point.column = 0
		} else {
			point.column += if u32(ch) > 0xffff { 2 } else { 1 }
		}
	}
	return point
}

pub fn (buffer &Buffer) offset_for_point(point PointUtf16) int {
	return offset_for_utf16_point(buffer.text, point)
}

pub fn (buffer &Buffer) point_for_offset(offset int) PointUtf16 {
	return utf16_point_for_offset(buffer.text, offset)
}

pub fn (buffer &Buffer) clip_point(point PointUtf16) PointUtf16 {
	return buffer.point_for_offset(buffer.offset_for_point(point))
}

pub fn (snapshot &BufferSnapshot) offset_for_point(point PointUtf16) int {
	return offset_for_utf16_point(snapshot.text, point)
}

pub fn (snapshot &BufferSnapshot) point_for_offset(offset int) PointUtf16 {
	return utf16_point_for_offset(snapshot.text, offset)
}

pub fn (snapshot &BufferSnapshot) clip_point(point PointUtf16) PointUtf16 {
	return snapshot.point_for_offset(snapshot.offset_for_point(point))
}

pub fn (buffer &Buffer) snapshot() BufferSnapshot {
	return BufferSnapshot{ version: buffer.version, version_vector: buffer.version_vector.clone(), text: buffer.text.clone(), line_ending: buffer.line_ending.clone() }
}

pub fn (buffer &Buffer) file_snapshot() ?BufferFile {
	if file := buffer.file { return file.clone() }
	if !buffer.has_file { return none }
	return BufferFile{ worktree_id: buffer.worktree_id, path: buffer.relative_path.clone(), abs_path: buffer.abs_path.clone(), is_local: buffer.is_local }
}

pub fn (mut cx LspContext) insert_buffer(buffer Buffer) {
	mut owned := buffer
	if file := owned.file_snapshot() {
		owned.has_file = true
		owned.is_local = file.is_local
		owned.worktree_id = file.worktree_id
		owned.abs_path = file.abs_path.clone()
		owned.relative_path = file.path.clone()
	}
	cx.buffers[owned.id] = owned
}

struct ByteTextEdit implements IClone {
	start int
	end   int
	text  string
}

pub fn apply_text_edits(buffer_id u64, edits []TextEdit, mut cx LspContext) !Transaction {
	mut buffer := cx.buffers[buffer_id] or { return error('buffer ${buffer_id} not found') }
	if buffer.read_only { return error('buffer is read only') }
	mut byte_edits := []ByteTextEdit{}
	for edit in edits {
		if point_cmp(edit.range.start, edit.range.end) > 0 { return error('reversed edit range') }
		byte_edits << ByteTextEdit{ start: buffer.offset_for_point(edit.range.start), end: buffer.offset_for_point(edit.range.end), text: edit.new_text.clone() }
	}
	byte_edits.sort(a.start < b.start)
	for i in 1 .. byte_edits.len {
		if byte_edits[i - 1].end > byte_edits[i].start { return error('overlapping text edits') }
	}
	before := buffer.text.clone()
	mut after := before.clone()
	for i := byte_edits.len - 1; i >= 0; i-- {
		edit := byte_edits[i]
		after = after[..edit.start] + edit.text + after[edit.end..]
	}
	id := cx.allocate_id()
	transaction := Transaction{ id: id, buffer_id: buffer_id, version_before: buffer.version, version_after: buffer.version + 1, edits: edits.clone(), text_before: before, text_after: after.clone() }
	buffer.text = after
	buffer.version++
	buffer.version_vector[0]++
	buffer.transaction_id = id
	buffer.most_recent_edit = id
	buffer.dirty = buffer.text != buffer.saved_text
	buffer.undo_transactions << transaction.clone()
	for edit in edits {
		// Every edit in a transaction uses the same old snapshot. Record each
		// replacement in its own coordinates; the anchor mapper composes edits in
		// descending range order before advancing to the next causal generation.
		buffer.edits << BufferEdit{ old_range: edit.range.clone(), new_range: LspRange{ start: edit.range.start, end: advance_utf16_point(edit.range.start, edit.new_text.clone()) }, text: edit.new_text.clone(), version: buffer.version }
	}
	cx.buffers[buffer_id] = buffer
	cx.emit('buffer.edited', buffer_id, {
		'transaction_id': id.str()
		'edits':          json2.encode(edits)
	})
	return transaction
}

pub struct LabelRun implements IClone {
pub mut:
	range        OffsetRange
	highlight_id u64
}

pub struct CodeLabel implements IClone {
pub mut:
	text         string
	runs         []LabelRun
	filter_range OffsetRange
}

pub fn CodeLabel.plain(text string) CodeLabel {
	return CodeLabel{ text: text.clone(), filter_range: OffsetRange{ end: text.len } }
}

pub enum CompletionDocumentationKind {
	undocumented
	single_line
	multi_line_plain_text
	multi_line_markdown
	non_interactive_markdown
	single_line_and_multi_line_plain_text
}

pub struct CompletionDocumentation implements IClone {
pub mut:
	kind       CompletionDocumentationKind
	text       string
	plain_text ?string
}

pub struct LspDocumentation implements IClone {
pub mut:
	value       string
	markup_kind ?string
}

pub fn CompletionDocumentation.from_lsp(docs LspDocumentation) CompletionDocumentation {
	if kind := docs.markup_kind {
		if kind == 'markdown' {
			return CompletionDocumentation{ kind: .multi_line_markdown, text: docs.value.clone() }
		}
		return CompletionDocumentation{
			kind: if docs.value.split_into_lines().len <= 1 {
				.single_line
			} else {
				.multi_line_plain_text
			}
			text: docs.value.clone()
		}
	}
	return if docs.value.split_into_lines().len <= 1 {
		CompletionDocumentation{ kind: .single_line, text: docs.value.trim_space() }
	} else {
		CompletionDocumentation{ kind: .multi_line_plain_text, text: docs.value.clone() }
	}
}
