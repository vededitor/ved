// SPDX-License-Identifier: GPL-3.0-or-later
module reploutputs

import modules.terminal.repltable
import sync.arc

// Retained GPUI entity. The integration layer supplies a release hook; Arc
// clones share entity identity, and Weak workspace links never keep it alive.
@[noinit]
pub struct NativeEntity implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn no_release(_ u64) {}

fn (mut entity NativeEntity) drop() { entity.release(entity.id) }

pub fn entity(id u64, release fn (u64)) arc.Arc[NativeEntity] {
	return arc.new(NativeEntity{ id: id, release: release })
}

pub enum ContentKind {
	plain
	stream
	image
	table
	markdown
	json
	error_output
	message
	clear_wait
}

pub enum MediaKind {
	unsupported
	plain
	markdown
	jpeg
	png
	json
	html
	data_table
}

pub struct MediaItem implements IClone {
pub:
	kind  MediaKind
	value string
}

pub struct Media implements IClone {
pub:
	items []MediaItem
}

pub struct ClipboardItem implements IClone {
pub:
	text  string
	bytes []u8
	mime  string
}

pub struct Settings {
pub:
	inline_output            bool
	inline_output_max_length int = 80
	max_columns              int = 80
}

pub enum MessageKind {
	execute_result
	display_data
	stream_content
	error_output
	execute_reply
	clear_output
	input_request
	status
	other
}

pub enum KernelState {
	busy
	idle
	unknown
	starting
	restarting
	terminating
	auto_restarting
	dead
	other
}

pub struct MessageContent implements IClone {
pub:
	kind       MessageKind
	data       Media
	display_id ?string
	text       string
	ename      string
	evalue     string
	traceback  []string
	pages      []Media
	wait       bool
	prompt     string
	password   bool
	state      KernelState
}

pub struct JupyterMessage implements IClone {
pub:
	// Serialized header/parent-header/metadata and routing fields are preserved
	// unchanged by the Jupyter adapter; replies retain the complete message.
	envelope string
	content  MessageContent
}

pub struct InputReplyEvent {
pub:
	value          string
	parent_message JupyterMessage
}

pub enum StatusKind {
	unknown
	connecting_to_kernel
	queued
	executing
	finished
	shutting_down
	shutdown
	kernel_errored
	restarting
}

pub struct ExecutionStatus implements IClone {
pub:
	kind    StatusKind
	message string
}

// Missing native/sibling module API. Implementations own resources returned as
// Arc handles. Text/media inputs are borrowed for each synchronous call.
pub interface Host {
mut:
	new_terminal(text &string) arc.Arc[NativeEntity]
	append_terminal(id u64, text &string)
	full_text(id u64) string
	new_markdown(text &string) arc.Arc[NativeEntity]
	new_image(data &string) !arc.Arc[NativeEntity]
	new_json(data &string) !arc.Arc[NativeEntity]
	table_text_width(text &string) f32
	new_table(view repltable.TableView) arc.Arc[NativeEntity]
	html_to_markdown(html &string) !string
	clipboard_content(id u64) ?ClipboardItem
	has_clipboard_content(id u64) bool
	has_buffer_content(id u64) bool
	buffer_content(id u64) ?arc.Arc[NativeEntity]
	write_to_clipboard(item ClipboardItem)
	new_local_buffer(text string, plain_text bool, read_only bool) arc.Arc[NativeEntity]
	new_multibuffer(buffer arc.Arc[NativeEntity]) arc.Arc[NativeEntity]
	set_multibuffer_title(id u64, title &string)
	new_editor(multibuffer arc.Arc[NativeEntity]) arc.Arc[NativeEntity]
	add_item_to_active_pane(workspace u64, editor arc.Arc[NativeEntity], focus bool)
	new_single_line_editor(placeholder &string, masked bool) arc.Arc[NativeEntity]
	editor_text(id u64) string
	render_error(ename &string, evalue &string, traceback u64) ?arc.Arc[NativeEntity]
	emit_input_reply(event InputReplyEvent)
	emit_finished_empty()
	emit_finished_small(text string)
	notify()
	notify_terminal(id u64)
	settings() Settings
	max_width_for_columns(columns int) ?f32
	line_height() f32
}

// The trait's defaults are concrete so unsupported capabilities remain false.
pub struct DefaultOutputContent {}

pub fn (_ &DefaultOutputContent) clipboard_content() ?ClipboardItem { return none }

pub fn (_ &DefaultOutputContent) has_clipboard_content() bool { return false }

pub fn (_ &DefaultOutputContent) has_buffer_content() bool { return false }

pub fn (_ &DefaultOutputContent) buffer_content() ?arc.Arc[NativeEntity] { return none }

pub struct EntityOutputContent {
pub:
	handle arc.Arc[NativeEntity]
}

pub fn (content &EntityOutputContent) clipboard_content(mut host Host) ?ClipboardItem {
	return host.clipboard_content(content.handle.get().id)
}

pub fn (content &EntityOutputContent) has_clipboard_content(mut host Host) bool {
	return host.has_clipboard_content(content.handle.get().id)
}

pub fn (content &EntityOutputContent) has_buffer_content(mut host Host) bool {
	return host.has_buffer_content(content.handle.get().id)
}

pub fn (mut content EntityOutputContent) buffer_content(mut host Host) ?arc.Arc[NativeEntity] {
	return host.buffer_content(content.handle.get().id)
}
