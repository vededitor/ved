// SPDX-License-Identifier: GPL-3.0-or-later
// Text cursor/streaming production logic: acp_thread.rs:3908-3986,6048-6182.
module acpthread

import math

pub struct TextCursor {
pub mut:
	source_index  int
	byte_offset   int
	pending_bytes int
}

// Rust TextCursor::take retains byte indexing while rounding upward to the next
// UTF-8 boundary, so a timer tick never slices a multibyte scalar in half.
pub fn (mut cursor TextCursor) take(sources &[]AcpContentBlock, requested_max_bytes int) ?string {
	max_bytes := if requested_max_bytes < cursor.pending_bytes {
		requested_max_bytes
	} else {
		cursor.pending_bytes
	}
	mut revealed := ''
	for revealed.len < max_bytes {
		if cursor.source_index < 0 || cursor.source_index >= sources.len { return none }
		if sources[cursor.source_index].kind != .text { return none }
		text := sources[cursor.source_index].text.text.clone()
		if cursor.byte_offset < 0 || cursor.byte_offset > text.len { return none }
		// Rust str.get also checks that the starting offset is a character boundary.
		if cursor.byte_offset < text.len && (text[cursor.byte_offset] & 0xc0) == 0x80 {
			return none
		}
		pending := text[cursor.byte_offset..]
		mut boundary := max_bytes - revealed.len
		if boundary > pending.len { boundary = pending.len }
		for boundary < pending.len && (pending[boundary] & 0xc0) == 0x80 { boundary++ }
		if boundary > cursor.pending_bytes { return none }
		cursor.pending_bytes -= boundary
		revealed += pending[..boundary]
		cursor.byte_offset += boundary
		if cursor.byte_offset == text.len {
			cursor.source_index++
			cursor.byte_offset = 0
		}
	}
	return revealed
}

pub struct StreamingTextTarget implements IClone {
pub mut:
	entry_index int
	chunk_index int
	markdown    &Markdown = &Markdown{}
}

pub fn (target &StreamingTextTarget) equals(other &StreamingTextTarget) bool {
	return target.entry_index == other.entry_index && target.chunk_index == other.chunk_index && target.markdown.id == other.markdown.id
}

pub fn (target &StreamingTextTarget) content(entries &[]AgentThreadEntry) ?MessageContent {
	if target.entry_index < 0 || target.entry_index >= entries.len { return none }
	if entries[target.entry_index].kind != .assistant_message { return none }
	if target.chunk_index < 0 || target.chunk_index >= entries[target.entry_index].assistant.chunks.len {
		return none
	}
	block := &entries[target.entry_index].assistant.chunks[target.chunk_index].block
	markdown := block.trailing_text() or { return none }
	// A removed entry's position can be reused before the next reveal tick.
	if markdown.id != target.markdown.id { return none }
	return block.clone()
}

pub struct StreamingTextBuffer implements IClone {
pub mut:
	cursor TextCursor
	// The number of bytes to reveal per timer turn.
	bytes_to_reveal_per_tick int
	target                   StreamingTextTarget
	reveal_task              Task
}

// The number of milliseconds between each timer tick, controlling how quickly
// text is revealed.
pub const streaming_task_update_ms = 16
// The time in milliseconds to reveal the entire pending text.
pub const streaming_reveal_target = f32(200.0)

pub fn (mut buffer StreamingTextBuffer) reveal(entries &[]AgentThreadEntry, max_bytes int, mut cx App) bool {
	content := buffer.target.content(entries) or { return false }
	sources := content.source_blocks()
	revealed := buffer.cursor.take(&sources, max_bytes) or {
		cx.log_error('Invalid source cursor for streaming agent text')
		return false
	}
	if revealed.len != 0 { buffer.target.markdown.append(revealed, mut cx) }
	return true
}

// Rust streaming_content_target returns a mutable content borrow alongside the
// target. Returning coordinates preserves that exclusive mutation in the caller.
fn (mut self AcpThread) streaming_content_target(message_id ?string, is_thought bool, indented bool) ?StreamingTextTarget {
	i := self.entries.len - 1
	if i < 0 || self.entries[i].kind != .assistant_message || self.entries[i].assistant.indented != indented {
		return none
	}
	j := self.entries[i].assistant.chunks.len - 1
	if j < 0 { return none }
	kind := if is_thought { MessageKind.thought } else { MessageKind.assistant }
	if self.entries[i].assistant.chunks[j].kind() != kind || self.entries[i].assistant.chunks[j].identity.kind != .legacy {
		return none
	}
	incoming := if id := message_id { ?string(id.clone()) } else { ?string(none) }
	if !can_merge_message_chunks(self.entries[i].assistant.chunks[j].identity.id, incoming) {
		return none
	}
	markdown := self.entries[i].assistant.chunks[j].block.trailing_text() or { return none }
	if self.entries[i].assistant.chunks[j].identity.id == none {
		self.entries[i].assistant.chunks[j].identity.id = message_id
	}
	return StreamingTextTarget{ entry_index: i, chunk_index: j, markdown: markdown }
}

// Add text to the streaming buffer. If the target changed (e.g. switching from
// thoughts to message text), flush the old buffer first.
fn (mut self AcpThread) buffer_streaming_text(target StreamingTextTarget, source_index int, text_len int, mut cx App) {
	if mut buffer := self.streaming_text_buffer {
		if buffer.target.equals(&target) {
			buffer.cursor.pending_bytes += text_len
			buffer.bytes_to_reveal_per_tick = int(math.ceil(f64(f32(buffer.cursor.pending_bytes) / streaming_reveal_target * f32(streaming_task_update_ms))))
			return
		}
	}
	self.flush_streaming_text(mut cx)
	task := self.start_streaming_reveal(mut cx)
	bytes_to_reveal := int(math.ceil(f64(f32(text_len) / streaming_reveal_target * f32(streaming_task_update_ms))))
	self.streaming_text_buffer = StreamingTextBuffer{
		cursor:                   TextCursor{ source_index: source_index, pending_bytes: text_len }
		bytes_to_reveal_per_tick: bytes_to_reveal
		target:                   target
		reveal_task:              task
	}
}

// Flush all buffered streaming text into the Markdown entity immediately.
fn (mut self AcpThread) flush_streaming_text(mut cx App) {
	if buffer := self.streaming_text_buffer {
		mut owned_buffer := buffer.clone()
		self.streaming_text_buffer = none
		cancel_owned_task(owned_buffer.reveal_task.id, mut cx)
		owned_buffer.reveal(&self.entries, 2147483647, mut cx)
	}
}

fn (mut self AcpThread) shrink_message_source_capacity(first_entry_index int) {
	for i := first_entry_index; i < self.entries.len; i++ {
		if i < 0 { continue }
		match self.entries[i].kind {
			.user_message { self.entries[i].user.content.shrink_source_capacity() }
			.assistant_message {
				for j in 0 .. self.entries[i].assistant.chunks.len {
					self.entries[i].assistant.chunks[j].block.shrink_source_capacity()
				}
			}
			else {}
		}
	}
}

// Reveals retained source text gradually without changing its content.
fn (self &AcpThread) start_streaming_reveal(mut cx App) Task {
	// GPUI's timer/executor is an external boundary. The embedding host calls
	// reveal_tick every 16 ms while it returns true; queuing never fabricates
	// a completed timer or advances retained source ahead of the visible view.
	return cx.queue_task('streaming_reveal:16ms')
}

// This is the body of Rust start_streaming_reveal's asynchronous timer loop.
// A missing buffer, invalid source cursor or a replaced Markdown entity stops it.
pub fn (mut self AcpThread) reveal_tick(mut cx App) bool {
	if buffer := self.streaming_text_buffer {
		mut owned_buffer := buffer.clone()
		valid := owned_buffer.reveal(&self.entries, owned_buffer.bytes_to_reveal_per_tick, mut cx)
		if !valid { cancel_owned_task(owned_buffer.reveal_task.id, mut cx) }
		self.streaming_text_buffer = if valid {
			?StreamingTextBuffer(owned_buffer)
		} else {
			?StreamingTextBuffer(none)
		}
		return valid
	}
	return false
}

// Dropping Rust's reveal Task cancels it. Mark the adapter task accordingly when
// its owning buffer is replaced, flushed, or invalidated.
fn cancel_owned_task(task_id u64, mut cx App) {
	for index in 0 .. cx.tasks.len {
		if cx.tasks[index].id == task_id && cx.tasks[index].state == .pending {
			cx.tasks[index].state = .cancelled
			return
		}
	}
}

pub fn (mut self AcpThread) reveal_tick_for_task(task_id u64, mut cx App) bool {
	if buffer := self.streaming_text_buffer {
		if buffer.reveal_task.id != task_id { return false }
	} else {
		return false
	}
	return self.reveal_tick(mut cx)
}
