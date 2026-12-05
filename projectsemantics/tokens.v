// SPDX-License-Identifier: GPL-3.0-or-later
module projectsemantics

import sync.arc

pub struct TokenType implements Copy {
pub:
	value u32
}

pub struct SemanticTokensEdit implements Owned, IClone {
pub:
	start        u32
	delete_count u32
	data         []u32
}

pub struct ServerSemanticTokens implements Owned, IClone {
pub mut:
	data      []u32
	result_id ?string
}

pub fn from_full(data []u32, result_id ?string) ServerSemanticTokens {
	return ServerSemanticTokens{ data: data, result_id: result_id }
}

pub fn (mut value ServerSemanticTokens) apply(edits &[]SemanticTokensEdit) {
	for edit in edits {
		start := int(u64_min(u64(edit.start), u64(value.data.len)))
		end := int(u64_min(u64(start) + u64(edit.delete_count), u64(value.data.len)))
		mut next := []u32{cap: value.data.len - (end - start) + edit.data.len}
		next << value.data[..start]
		next << edit.data
		next << value.data[end..]
		value.data = next
	}
}

pub struct SemanticToken implements Copy {
pub:
	line            u32
	start           u32
	length          u32
	token_type      TokenType
	token_modifiers u32
}

pub struct TokenPosition implements Copy {
	line  u32
	start u32
}

pub struct SemanticTokensIter['a] {
	data &'a []u32
mut:
	previous ?TokenPosition
	offset   int
}

pub fn (value &'a ServerSemanticTokens) tokens['a]() SemanticTokensIter['a] {
	return SemanticTokensIter['a]{ data: &value.data }
}

pub fn (mut iter SemanticTokensIter['a]) next['a]() ?SemanticToken {
	if iter.offset + 5 > iter.data.len { return none }
	i := iter.offset
	delta_line := (*iter.data)[i]
	delta_start := (*iter.data)[i + 1]
	mut line := delta_line
	mut start := delta_start
	if previous := iter.previous {
		line = previous.line + delta_line
		if delta_line == 0 { start = previous.start + delta_start }
	}
	iter.previous = TokenPosition{line, start}
	iter.offset += 5
	return SemanticToken{ line: line, start: start, length: (*iter.data)[i + 2], token_type: TokenType{(*iter.data)[i + 3]}, token_modifiers: (*iter.data)[i + 4] }
}

pub struct ServerTokens implements Owned, IClone, Drop {
mut:
	owner arc.Arc[ServerSemanticTokens] @[required]
}

pub fn server_tokens(value ServerSemanticTokens) ServerTokens {
	return ServerTokens{ owner: arc.new(value) }
}

pub fn (value &ServerTokens) clone() ServerTokens {
	return ServerTokens{ owner: value.owner.clone() }
}

pub fn (mut value ServerTokens) drop() { value.owner.drop() }

pub fn (value &'a ServerTokens) get['a]() &'a ServerSemanticTokens { return value.owner.get() }

pub fn (value &ServerTokens) strong_count() u64 { return value.owner.strong_count() }

// Arc::make_mut preserves snapshots that still hold the previous server tokens.
pub fn (mut value ServerTokens) apply_delta(edits &[]SemanticTokensEdit, result_id ?string) {
	mut updated := value.owner.get().clone()
	updated.result_id = result_id
	updated.apply(edits)
	value.owner = arc.new(updated)
}

pub struct RawServer implements Owned, IClone {
pub:
	id     u64
	tokens ServerTokens @[required]
}

pub struct RawSemanticTokens implements Owned, IClone {
pub mut:
	servers []RawServer
}

pub fn (value &RawSemanticTokens) clone() RawSemanticTokens {
	mut servers := []RawServer{cap: value.servers.len}
	for server in &value.servers {
		servers << RawServer{ id: server.id, tokens: server.tokens.clone() }
	}
	return RawSemanticTokens{ servers: servers }
}

fn (value &RawSemanticTokens) find(server_id u64) ?int {
	for i, server in &value.servers { if server.id == server_id { return i } }
	return none
}

fn (mut value RawSemanticTokens) remove(server_id u64) {
	if i := value.find(server_id) { value.servers.delete(i) }
}

fn (mut value RawSemanticTokens) insert(server_id u64, tokens ServerTokens) {
	for i in 0 .. value.servers.len {
		if value.servers[i].id == server_id {
			value.servers[i] = RawServer{ id: server_id, tokens: tokens }
			return
		}
	}
	value.servers << RawServer{ id: server_id, tokens: tokens }
}

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	offset    u64
	bias      Bias
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub enum Bias {
	left
	right
}

pub struct PointUtf16 implements Copy {
pub:
	row    u32
	column u32
}

pub struct BufferSemanticToken implements Copy {
pub:
	range           AnchorRange
	token_type      TokenType
	token_modifiers u32
}

pub struct TokenSlice implements Owned, IClone, Drop {
	owner arc.Arc[[]BufferSemanticToken] @[required]
}

pub fn token_slice(values []BufferSemanticToken) TokenSlice {
	return TokenSlice{ owner: arc.new(values) }
}

pub fn (value &TokenSlice) clone() TokenSlice { return TokenSlice{ owner: value.owner.clone() } }

pub fn (mut value TokenSlice) drop() { value.owner.drop() }

pub fn (value &'a TokenSlice) get['a]() &'a []BufferSemanticToken { return value.owner.get() }

pub fn (value &TokenSlice) strong_count() u64 { return value.owner.strong_count() }

pub struct BufferServer implements Owned, IClone {
pub:
	id     u64
	tokens TokenSlice @[required]
}

pub struct BufferSemanticTokens implements Owned, IClone {
pub:
	present bool
	servers []BufferServer
}

pub fn (value &BufferSemanticTokens) clone() BufferSemanticTokens {
	mut servers := []BufferServer{cap: value.servers.len}
	for server in &value.servers {
		servers << BufferServer{ id: server.id, tokens: server.tokens.clone() }
	}
	return BufferSemanticTokens{ present: value.present, servers: servers }
}

fn u64_min(a u64, b u64) u64 { return if a < b { a } else { b } }

// Imported rope and anchor operations, against one immutable text snapshot.
pub interface TextApi {
	clip_point_utf16(point PointUtf16, bias Bias) PointUtf16
	point_utf16_to_offset_utf16(point PointUtf16) u64
	offset_utf16_to_offset(offset u64) u64
	anchor_range_inside(start u64, end u64) AnchorRange
mut:
	drop()
}

struct TextBox {
	api TextApi
}

pub struct TextSnapshot implements Owned, IClone, Drop {
	owner arc.Arc[TextBox] @[required]
}

pub fn text_snapshot(api TextApi) TextSnapshot {
	return TextSnapshot{ owner: arc.new(TextBox{ api: api }) }
}

pub fn (value &TextSnapshot) clone() TextSnapshot {
	return TextSnapshot{ owner: value.owner.clone() }
}

pub fn (mut value TextSnapshot) drop() { value.owner.drop() }

pub fn (value &TextSnapshot) strong_count() u64 { return value.owner.strong_count() }

// Each poll processes at most the source's 5000-token chunk and yields, including
// the final nonempty chunk. The native executor supplies wakeups between polls.
pub struct ConversionJob implements Owned {
	raw      RawSemanticTokens
	snapshot TextSnapshot @[required]
mut:
	server_index int
	token_offset int
	previous     ?TokenPosition
	last         u64
	current      []BufferSemanticToken
	result       []BufferServer
	finished     bool
}

pub fn raw_to_buffer_semantic_tokens(raw RawSemanticTokens, snapshot TextSnapshot) ConversionJob {
	return ConversionJob{ raw: raw, snapshot: snapshot }
}

pub fn (mut job ConversionJob) poll() bool {
	if job.finished { return true }
	for job.server_index < job.raw.servers.len {
		data := job.raw.servers[job.server_index].tokens.get()
		if job.token_offset == 0 { job.current = []BufferSemanticToken{cap: data.data.len / 5} }
		mut iter := SemanticTokensIter{ data: &data.data, offset: job.token_offset, previous: job.previous }
		mut changed := false
		for _ in 0 .. 5000 {
			token := iter.next() or { break }
			changed = true
			clipped := job.snapshot.owner.get().api.clip_point_utf16(PointUtf16{token.line, token.start}, .left)
			start_offset := job.snapshot.owner.get().api.point_utf16_to_offset_utf16(clipped)
			end_offset := start_offset + u64(token.length)
			start := job.snapshot.owner.get().api.offset_utf16_to_offset(start_offset)
			if start < job.last { continue }
			end := job.snapshot.owner.get().api.offset_utf16_to_offset(end_offset)
			job.last = end
			if start == end { continue }
			job.current << BufferSemanticToken{ range: job.snapshot.owner.get().api.anchor_range_inside(start, end), token_type: token.token_type, token_modifiers: token.token_modifiers }
		}
		job.token_offset = iter.offset
		job.previous = iter.previous
		if changed { return false }
		job.result << BufferServer{ id: job.raw.servers[job.server_index].id, tokens: token_slice(job.current) }
		job.current = []BufferSemanticToken{}
		job.server_index++
		job.token_offset = 0
		job.previous = none
		job.last = 0
	}
	job.finished = true
	return true
}

pub fn (job &ConversionJob) result() BufferSemanticTokens {
	assert job.finished
	mut values := []BufferServer{cap: job.result.len}
	for value in &job.result {
		values << BufferServer{ id: value.id, tokens: value.tokens.clone() }
	}
	return BufferSemanticTokens{ present: true, servers: values }
}

pub struct ConversionPoll implements Owned {
pub:
	ready bool
	value BufferSemanticTokens
}

// The native background task owns and drives the translated conversion job.
pub interface ConversionFuture {
mut:
	poll() ConversionPoll
	drop()
}
