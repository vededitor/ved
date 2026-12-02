// SPDX-License-Identifier: GPL-3.0-or-later
module buffercodegen

import sync.arc
import time

// These functions belong to other Rust modules. Resource-returning callbacks
// transfer one native owner to V; release_resource is called exactly once when
// its last Arc lease dies. Pending context/stream polls never imply completion.
pub struct NativeApi {
pub:
	snapshot              fn (u64, u64) !NativeSnapshot                                 = missing_snapshot
	resolve_anchor        fn (u64, u64, Anchor) !int                                    = missing_resolve
	anchor_at             fn (u64, u64, int, Bias) !Anchor                              = missing_anchor
	point_to_buffer       fn (u64, u64, Anchor) !BufferLocation                         = missing_location
	language_at           fn (u64, u64, Anchor) !Language                               = missing_language
	old_buffer            fn (u64, u64, AnchorRange) !u64                               = missing_old_buffer
	old_language          fn (u64, u64) !Text                                           = missing_old_language
	suggested_indent      fn (u64, u64, int) !Indent                                    = missing_indent
	settings              fn (u64, &Model) Settings                                     = default_settings
	alternative_models    fn (u64) []Model                                              = no_models
	provider_for_model    fn (u64, &Model) !                                            = missing_provider
	prompt                fn (u64, u64, bool, &string, &Text, u64, OffsetRange) !string = missing_prompt
	tool_schema           fn (u64, &string) !string                = missing_schema
	parse_tool_input      fn (u64, &ToolUse) !string               = missing_tool_input
	poll_context          fn (u64, u64) !ContextPoll               = missing_context
	open_stream           fn (u64, &Model, &Request, bool) !u64    = missing_stream
	poll_stream           fn (u64, u64) !CompletionPoll            = missing_poll
	stream_metadata       fn (u64, u64) !StreamMetadata            = missing_metadata
	new_diff              fn (u64, &string) !u64                   = missing_new_diff
	push_diff             fn (u64, u64, &string, bool) !DiffBatch  = missing_push_diff
	line_diff             fn (u64, &string, &string) ![]LineChange = missing_line_diff
	finalize_transaction  fn (u64, u64) !                          = missing_transaction
	start_transaction     fn (u64, u64) !                          = missing_transaction
	edit                  fn (u64, u64, &[]Edit) !                 = missing_edit
	end_agent_transaction fn (u64, u64) !Number                    = missing_end_transaction
	merge_transactions    fn (u64, u64, u64, u64) !                = missing_merge
	undo_transaction      fn (u64, u64, u64) !                     = missing_undo
	forget_transaction    fn (u64, u64, u64) !                     = missing_undo
	refresh_preview       fn (u64, u64) !                          = missing_transaction
	subscribe_buffer      fn (u64, u64) !u64                       = missing_subscription
	subscribe_alternative fn (u64, &CodegenAlternative, bool) !u64 = missing_alternative_subscription
	telemetry             fn (u64, &Telemetry)                     = ignore_telemetry
	anthropic_report      fn (u64, &Model, &AnthropicEvent)        = ignore_anthropic
	now                   fn (u64) f64                = monotonic_now
	notify                fn (u64)                    = ignore_host
	emit                  fn (u64, CodegenEvent)      = ignore_event
	release_resource      fn (u64, ResourceKind, u64) = ignore_resource
	release               fn (u64)                    = ignore_host
}

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? {
		$compile_error('buffercodegen requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

pub fn (host &Host) strong_count() u64 { return host.core.strong_count() }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() { core.api.release(core.id) }

// Adopt an already-owned native resource. Cloning this value retains that same
// native object, while borrowing it does not change its strong count.
pub fn resource(host Host, kind ResourceKind, id u64) Resource {
	return Resource{ core: arc.new(ResourceCore{ host: host, kind: kind, id: id }) }
}

pub fn (value &Resource) clone() Resource { return Resource{ core: value.core.clone() } }

pub fn (value &Resource) id() u64 { return value.core.get().id }

pub fn (value &Resource) strong_count() u64 { return value.core.strong_count() }

@[markused]
pub fn (mut value Resource) drop() { value.core.drop() }

@[markused]
fn (mut core ResourceCore) drop() {
	if core.id != 0 {
		host := core.host.core.get()
		host.api.release_resource(host.id, core.kind, core.id)
	}
	core.host.drop()
}

pub fn (snapshot &Snapshot) clone() Snapshot {
	return Snapshot{ lease: snapshot.lease.clone(), content: snapshot.content.clone() }
}

fn snapshot(host &Host, buffer &Resource) !Snapshot {
	core := host.core.get()
	value := core.api.snapshot(core.id, buffer.id())!
	return Snapshot{ lease: resource(host.clone(), .snapshot, value.id), content: value.text.clone() }
}

pub fn (snapshot &Snapshot) resolve(anchor Anchor) !int {
	owner := snapshot.lease.core.get()
	host := owner.host.core.get()
	offset := host.api.resolve_anchor(host.id, owner.id, anchor)!
	if offset < 0 || offset > snapshot.content.len || !is_boundary(&snapshot.content, offset) {
		return error('native anchor resolves outside a UTF-8 boundary')
	}
	return offset
}

pub fn (snapshot &Snapshot) anchor(offset int, bias Bias) !Anchor {
	if offset < 0 || offset > snapshot.content.len || !is_boundary(&snapshot.content, offset) {
		return error('anchor offset outside a UTF-8 boundary')
	}
	owner := snapshot.lease.core.get()
	host := owner.host.core.get()
	return host.api.anchor_at(host.id, owner.id, offset, bias)
}

pub fn (snapshot &Snapshot) point(anchor Anchor) !Point {
	offset := snapshot.resolve(anchor)!
	return point_at(&snapshot.content, offset)
}

pub fn (snapshot &Snapshot) point_anchor(point Point, bias Bias) !Anchor {
	return snapshot.anchor(offset_at(&snapshot.content, point)!, bias)
}

fn is_boundary(value &string, offset int) bool {
	return offset == value.len || (offset >= 0 && offset < value.len && ((*value)[offset] & 0xc0) != 0x80)
}

pub fn point_at(value &string, offset int) Point {
	mut row := 0
	mut column := 0
	for byte in (*value)[..offset] {
		if byte == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

pub fn offset_at(value &string, point Point) !int {
	if point.row < 0 || point.column < 0 { return error('negative text point') }
	mut row := 0
	mut start := 0
	for index, byte in value.bytes() {
		if row == point.row { break }
		if byte == `\n` {
			row++
			start = index + 1
		}
	}
	if row != point.row { return error('text point row is out of bounds') }
	mut end := start
	for end < value.len && (*value)[end] != `\n` { end++ }
	if point.column > end - start || !is_boundary(value, start + point.column) {
		return error('text point column is out of bounds')
	}
	return start + point.column
}

fn line_len(value &string, row int) !int {
	start := offset_at(value, Point{ row: row })!
	mut end := start
	for end < value.len && (*value)[end] != `\n` { end++ }
	return end - start
}

fn line_indent(value &string, row int) !Indent {
	start := offset_at(value, Point{ row: row })!
	mut length := 0
	mut kind := IndentKind.space
	if start < value.len && (*value)[start] == `\t` { kind = .tab }
	character := if kind == .tab { u8(`\t`) } else { u8(` `) }
	for start + length < value.len && (*value)[start + length] == character { length++ }
	return Indent{ len: length, kind: kind }
}

fn now(host &Host) f64 {
	core := host.core.get()
	return core.api.now(core.id)
}

fn monotonic_now(_ u64) f64 { return f64(time.sys_mono_now()) / 1_000_000_000.0 }

fn default_settings(_ u64, _ &Model) Settings { return Settings{} }

fn no_models(_ u64) []Model { return []Model{} }

fn ignore_host(_ u64) {}

fn ignore_event(_ u64, _ CodegenEvent) {}

fn ignore_resource(_ u64, _ ResourceKind, _ u64) {}

fn ignore_telemetry(_ u64, _ &Telemetry) {}

fn ignore_anthropic(_ u64, _ &Model, _ &AnthropicEvent) {}

fn missing_snapshot(_ u64, _ u64) !NativeSnapshot {
	return error('missing MultiBuffer.snapshot adapter')
}

fn missing_resolve(_ u64, _ u64, _ Anchor) !int {
	return error('missing anchor resolution adapter')
}

fn missing_anchor(_ u64, _ u64, _ int, _ Bias) !Anchor {
	return error('missing snapshot anchor adapter')
}

fn missing_location(_ u64, _ u64, _ Anchor) !BufferLocation {
	return error('missing point_to_buffer_offset adapter')
}

fn missing_language(_ u64, _ u64, _ Anchor) !Language {
	return error('missing language_at adapter')
}

fn missing_old_buffer(_ u64, _ u64, _ AnchorRange) !u64 {
	return error('missing range_to_buffer_ranges/local_normalized adapter')
}

fn missing_old_language(_ u64, _ u64) !Text { return error('missing old Buffer.language adapter') }

fn missing_indent(_ u64, _ u64, _ int) !Indent { return error('missing suggested_indents adapter') }

fn missing_provider(_ u64, _ &Model) ! {
	return error('missing LanguageModelRegistry.provider_for_model adapter')
}

fn missing_prompt(_ u64, _ u64, _ bool, _ &string, _ &Text, _ u64, _ OffsetRange) !string {
	return error('missing PromptBuilder adapter')
}

fn missing_schema(_ u64, _ &string) !string {
	return error('missing normalized tool-schema adapter')
}

fn missing_tool_input(_ u64, _ &ToolUse) !string {
	return error('missing LanguageModelToolUseInput.parse adapter')
}

fn missing_context(_ u64, _ u64) !ContextPoll {
	return error('missing loaded-context task adapter')
}

fn missing_stream(_ u64, _ &Model, _ &Request, _ bool) !u64 {
	return error('missing language-model stream adapter')
}

fn missing_poll(_ u64, _ u64) !CompletionPoll {
	return error('missing completion-event stream adapter')
}

fn missing_metadata(_ u64, _ u64) !StreamMetadata {
	return error('missing text-stream token/message metadata adapter')
}

fn missing_new_diff(_ u64, _ &string) !u64 {
	return error('missing StreamingDiff/LineDiff constructor adapter')
}

fn missing_push_diff(_ u64, _ u64, _ &string, _ bool) !DiffBatch {
	return error('missing streaming_diff adapter')
}

fn missing_line_diff(_ u64, _ &string, _ &string) ![]LineChange {
	return error('missing language.line_diff adapter')
}

fn missing_transaction(_ u64, _ u64) ! { return error('missing MultiBuffer transaction adapter') }

fn missing_edit(_ u64, _ u64, _ &[]Edit) ! { return error('missing MultiBuffer.edit adapter') }

fn missing_end_transaction(_ u64, _ u64) !Number {
	return error('missing end_transaction_with_source(Agent) adapter')
}

fn missing_merge(_ u64, _ u64, _ u64, _ u64) ! {
	return error('missing merge_transactions adapter')
}

fn missing_undo(_ u64, _ u64, _ u64) ! { return error('missing transaction undo/forget adapter') }

fn missing_subscription(_ u64, _ u64) !u64 {
	return error('missing buffer event subscription adapter')
}

fn missing_alternative_subscription(_ u64, _ &CodegenAlternative, _ bool) !u64 {
	return error('missing alternative observation/event subscription adapter')
}
