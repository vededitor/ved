// SPDX-License-Identifier: GPL-3.0-or-later
module messageeditor

pub fn (e &MessageEditor) contents(full_mention_content bool) ContentTask {
	// Snapshot validation inputs now, before awaiting the mention resolver. The
	// final text/crease snapshot is intentionally taken after resolution finishes.
	text := e.text()
	capabilities := e.session_capabilities.snapshot()
	mut task := e.build_content_blocks(full_mention_content)
	task.text = text
	task.commands = capabilities.commands.clone()
	task.skills = capabilities.skills.clone()
	task.agent_id = e.agent_id.clone()
	task.validate = true
	return task
}

pub fn (e &MessageEditor) draft_contents() ContentTask {
	mut task := e.build_content_blocks(false)
	task.draft_only = true
	return task
}

pub fn (e &MessageEditor) build_content_blocks(full_mention_content bool) ContentTask {
	mut reply := e.host.call(NativeRequest{ op: .mention_contents, handles: [e.mention_set.clone()], boolean: full_mention_content }) or { panic(err) }
	return ContentTask{ host: e.host.clone(), editor: e.editor_handle.clone(), pending: reply.handles, supports_embedded_context: e.session_capabilities.snapshot().supports_embedded_context() }
}

pub fn (mut task ContentTask) poll() ![]ContentResult {
	if task.done { return error('content task already completed') }
	if !task.checked {
		task.checked = true
		if task.validate {
			validate_slash_commands(&task.text, &task.commands, &task.skills, &task.agent_id, &task.host) or {
				task.done = true
				task.pending.clear()
				return err
			}
		}
	}
	if task.pending.len != 1 { return error('MentionSet.contents must return one task') }
	mut reply := task.host.call(NativeRequest{ op: .poll_task, handles: [task.pending[0].clone()] }) or {
		task.done = true
		task.pending.clear()
		return err
	}
	if !reply.ready { return []ContentResult{} }
	snapshot := task.host.snapshot(&task.editor)
	mut creases := []Crease{}
	// contents.remove(crease_id) consumes each resolution at most once.
	for crease in snapshot.creases {
		mut found := -1
		for i, candidate in reply.mentions {
			if candidate.id == crease.id {
				found = i
				break
			}
		}
		if found < 0 { continue }
		resolved := reply.mentions[found].clone()
		reply.mentions.delete(found)
		creases << Crease{ id: crease.id, range: crease.range, uri: resolved.uri.clone(), mention: resolved.mention.clone() }
	}
	task.done = true
	task.pending.clear()
	result := build_chunks_from_creases(&snapshot.text, &creases, task.supports_embedded_context)
	if task.draft_only { return [ContentResult{ blocks: result.blocks.clone() }] }
	return [result]
}

// A draft snapshot never waits on unresolved mentions. A known URI with no
// resolved payload is represented as a link, matching MentionSet's snapshot API.
// message_editor.rs adapted L968-L969
// Take the editor draft snapshot immediately without awaiting pending mention resolution; known unresolved mention URIs become resource links.
// end message_editor.rs adapted
pub fn (e &MessageEditor) draft_content_blocks_snapshot() []ContentBlock {
	snapshot := e.host.snapshot(&e.editor_handle)
	result := build_chunks_from_creases(&snapshot.text, &snapshot.creases, e.session_capabilities.snapshot().supports_embedded_context())
	return result.blocks
}

// message_editor.rs adapted L1756-L1757
// Programmatic message replacement uses set_text even for read-only transcript content. An ordinary editor clear action intentionally cannot edit those buffers.
// end message_editor.rs adapted
pub fn (mut e MessageEditor) set_message(message []ContentBlock) {
	// set_text is deliberately used for read-only transcript replacement: the
	// editor's ordinary input clear action cannot modify a read-only buffer.
	e.host.effect(NativeRequest{ op: .set_text, handles: [e.editor_handle.clone()], text: '' })
	e.clear_mentions()
	e.insert_message_blocks(message, false)
}

pub fn (mut e MessageEditor) set_source_message(source_blocks []ContentBlock) {
	mut all_convertible := true
	for block in source_blocks {
		if !block.can_convert_to_v1 {
			all_convertible = false
			break
		}
	}
	if all_convertible {
		e.set_message(source_blocks)
		return
	}
	mut visible := []ContentBlock{}
	for block in source_blocks {
		if block.can_convert_to_v1 || block.kind == .text { visible << block.clone() }
	}
	visible << ContentBlock{ kind: .text, text: '\n[Unsupported message content — this message cannot be edited or resent]' }
	e.set_message(visible)
}

pub fn (mut e MessageEditor) append_message(message []ContentBlock, separator ?string) {
	if message.len == 0 { return }
	if text := separator {
		if text.len > 0 && !e.is_empty() { e.host.insert(&e.editor_handle, &text) }
	}
	e.insert_message_blocks(message, true)
}

struct PendingMention {
	range   Range
	uri     Uri
	mention Mention
}

fn (host &Host) image_format_for_mime(mime &string) ?string {
	reply := host.call(NativeRequest{ op: .image_mime, text: mime.clone() }) or { panic(err) }
	if !reply.boolean { return none }
	if reply.text.len == 0 { panic('ImageFormat adapter must return its canonical MIME type') }
	return reply.text
}

fn normalize_segment(text &string) string { return text.replace('\r\n', '\n').replace('\r', '\n') }

pub fn (mut e MessageEditor) insert_message_blocks(message []ContentBlock, append_to_existing bool) {
	mut workspace := e.workspace.upgrade() or { return }
	defer { workspace.drop() }
	style := e.host.text_style(&workspace)
	mut text := ''
	mut mentions := []PendingMention{}
	for block in message {
		match block.kind {
			.text { text += normalize_segment(&block.text) }
			.resource {
				if !block.text_resource { continue }
				uri := e.host.parse_uri(&block.uri, style) or { continue }
				start := text.len
				text += normalize_segment(&uri.link)
				mentions << PendingMention{ range: Range{ start: start, end: text.len }, uri: uri, mention: Mention{ kind: .text, content: block.text.clone() } }
			}
			.resource_link {
				uri := e.host.parse_uri(&block.uri, style) or { continue }
				start := text.len
				text += normalize_segment(&uri.link)
				mentions << PendingMention{ range: Range{ start: start, end: text.len }, uri: uri, mention: Mention{ kind: .link } }
			}
			.image {
				uri := if block.has_uri {
					e.host.parse_uri(&block.uri, style) or { continue }
				} else {
					e.host.make_uri(.pasted_image, 'Image', '', Range{})
				}
				format := e.host.image_format_for_mime(&block.mime_type) or {
					e.host.log('failed to parse MIME type for image: ${block.mime_type}')
					continue
				}
				start := text.len
				text += normalize_segment(&uri.link)
				mentions << PendingMention{ range: Range{ start: start, end: text.len }, uri: uri, mention: Mention{ kind: .image, image_data: block.data.clone(), mime_type: format } }
			}
			.other {}
		}
	}
	if text.len == 0 && mentions.len == 0 { return }
	insertion_start := if append_to_existing { e.text().len } else { 0 }
	if append_to_existing {
		e.host.insert(&e.editor_handle, &text)
	} else {
		e.host.effect(NativeRequest{ op: .set_text, handles: [e.editor_handle.clone()], text: text })
	}
	for pending in mentions {
		mut anchor_reply := e.host.call(NativeRequest{ op: .anchor_before, handles: [e.editor_handle.clone()], number: insertion_start + pending.range.start }) or { panic(err) }
		anchor := take_anchor(mut anchor_reply) or { panic('missing message insertion anchor') }
		mut converted := e.host.call(NativeRequest{ op: .anchor_to_buffer, handles: [e.editor_handle.clone()], anchor: anchor }) or { panic(err) }
		buffer_anchor := take_anchor(mut converted) or { panic('non-singleton message editor') }
		mut previews := []Image{}
		if preview := image_preview_task_for_mention(&pending.mention) {
			previews << preview.get().clone()
		}
		mut crease := e.host.call(NativeRequest{ op: .insert_crease, handles: [e.editor_handle.clone()], weak_handles: [e.workspace.clone()], anchor: buffer_anchor, count: pending.range.end - pending.range.start, uri: pending.uri.clone(), images: previews }) or { panic(err) }
		if !crease.boolean { continue }
		// Release the one-shot sender before inserting the ready mention.
		mut resources := []NativeHandle{}
		for crease.handles.len > 0 {
			mut handle := crease.handles.pop_left()
			if handle.kind != .sender { resources << handle } else { handle.drop() }
		}
		resources << e.mention_set.clone()
		e.host.effect(NativeRequest{ op: .insert_mention, handles: resources, number: crease.number, uri: pending.uri.clone(), mention: pending.mention.clone(), boolean: true })
	}
	e.host.notify(&e.identity)
}
