// SPDX-License-Identifier: GPL-3.0-or-later
module messageeditor

pub fn (mut e MessageEditor) paste() {
	mut reply := e.host.call(NativeRequest{ op: .clipboard_read }) or { panic(err) }
	if reply.clipboards.len == 0 { return }
	clipboard := reply.clipboards.pop()
	snapshot := e.host.snapshot(&e.editor_handle)
	if snapshot.read_only {
		e.host.emit(&e.identity, Event{ kind: .input_attempted, attempt: InputAttempt{ is_paste: true, clipboard: clipboard }, cursor_offset: newest(&snapshot).head.offset })
		e.host.effect(NativeRequest{ op: .stop_propagation })
		return
	}
	e.host.effect(NativeRequest{ op: .stop_propagation })
	e.paste_item(&clipboard)
}

pub fn (mut e MessageEditor) paste_item(clipboard &ClipboardItem) {
	mut workspace := e.workspace.upgrade() or { return }
	defer { workspace.drop() }
	mut project := e.host.workspace_project(&workspace)
	defer { project.drop() }
	mut selections := []ClipboardSelection{}
	for entry in clipboard.entries {
		if entry.kind == .text && entry.has_selection_metadata {
			selections = entry.selections.clone()
			break
		}
	}
	// A crease is inserted only for one multiline selection with a file path
	// belonging to the current project. Ordinary single-line text stays text.
	// message_editor.rs adapted L1145-L1149
	// A pasted selection becomes a crease only when there is exactly one selection, an associated file path, more than one source line, and a matching file in the current project.
	// end message_editor.rs adapted
	mut should_insert := false
	if selections.len == 1 {
		selection := selections[0].clone()
		if selection.has_path && selection.has_lines && selection.start_line != selection.end_line {
			reply := e.host.call(NativeRequest{ op: .project_path_for_absolute_path, handles: [project.clone()], text: selection.file_path.clone() }) or { panic(err) }
			should_insert = reply.paths.len > 0
		}
	}
	if should_insert {
		snapshot := e.host.snapshot(&e.editor_handle)
		mut converted := e.host.call(NativeRequest{ op: .anchor_to_buffer, handles: [e.editor_handle.clone()], anchor: newest(&snapshot).start_anchor }) or { panic(err) }
		insertion_target := take_anchor(mut converted) or { panic('pasted selection requires singleton buffer') }
		for selection in selections {
			if !selection.has_path || !selection.has_lines { continue }
			uri := e.host.make_uri(.selection, selection.file_path.clone(), '', Range{ start: int(selection.start_line), end: int(selection.end_line) })
			mut biased := e.host.call(NativeRequest{ op: .bias_left, handles: [e.editor_handle.clone()], anchor: insertion_target }) or { panic(err) }
			anchor := take_anchor(mut biased) or { panic('missing pasted selection anchor') }
			e.host.insert(&e.editor_handle, &uri.link)
			e.host.insert_space(&e.editor_handle)
			mut crease := e.host.call(NativeRequest{ op: .insert_crease, handles: [e.editor_handle.clone()], weak_handles: [e.workspace.clone()], anchor: anchor, count: uri.link.len, uri: uri.clone() }) or { panic(err) }
			if !crease.boolean { continue }
			mut crease_entities := []NativeHandle{}
			// Dropping the sender marks the crease ready before mention resolution.
			for crease.handles.len > 0 {
				mut handle := crease.handles.pop_left()
				if handle.kind != .sender { crease_entities << handle } else { handle.drop() }
			}
			mut promise := e.host.call(NativeRequest{ op: .new_mention_task }) or { panic(err) }
			mut sender := []NativeHandle{}
			for promise.handles.len > 0 {
				handle := promise.handles.pop_left()
				if handle.kind == .sender { sender << handle } else { crease_entities << handle }
			}
			crease_entities << e.mention_set.clone()
			e.host.effect(NativeRequest{ op: .insert_mention, handles: crease_entities, uri: uri, number: crease.number, boolean: false })
			e.host.detach(BackgroundTask{ kind: .selection_mention, host: e.host.clone(), project: [project.clone()], paths: [selection.file_path.clone()], range: Range{ start: int(selection.start_line), end: int(selection.end_line) }, sender: sender })
		}
		return
	}
	// Markdown mention text takes precedence over bitmap/path clipboard context.
	// message_editor.rs adapted L1271-L1272
	// Handle text containing Markdown mention links before clipboard context entries, so Markdown text remains text even when bitmap or file entries coexist.
	// end message_editor.rs adapted
	mut clipboard_text := []string{}
	for entry in clipboard.entries {
		if entry.kind == .text {
			clipboard_text << entry.text.clone()
			break
		}
	}
	if clipboard_text.len > 0 && clipboard_text[0].contains('[@') {
		before := e.host.snapshot(&e.editor_handle)
		mut anchors := []Anchor{}
		for selection in before.selections {
			mut left := e.host.call(NativeRequest{ op: .bias_left, handles: [e.editor_handle.clone()], anchor: selection.start_anchor }) or { panic(err) }
			mut right := e.host.call(NativeRequest{ op: .bias_right, handles: [e.editor_handle.clone()], anchor: selection.end_anchor }) or { panic(err) }
			anchors << take_anchor(mut left) or { panic('missing left-biased selection anchor') }
			anchors << take_anchor(mut right) or { panic('missing right-biased selection anchor') }
		}
		pasted_text := clipboard_text[0].clone()
		e.host.insert(&e.editor_handle, &pasted_text)
		after := e.host.snapshot(&e.editor_handle)
		style := e.host.text_style(&workspace)
		mut all_mentions := []ParsedMention{}
		for i := 0; i < anchors.len; i += 2 {
			start_reply := e.host.call(NativeRequest{ op: .resolve_anchor, handles: [e.editor_handle.clone()], anchor: anchors[i] }) or { panic(err) }
			end_reply := e.host.call(NativeRequest{ op: .resolve_anchor, handles: [e.editor_handle.clone()], anchor: anchors[i + 1] }) or { panic(err) }
			start := start_reply.number
			end := end_reply.number
			// Read actual inserted text: editor autoindent can change clipboard bytes.
			// message_editor.rs adapted L1306-L1306
			// Parse the actual inserted buffer text using resolved biased selection anchors; autoindent can make it differ from the original clipboard bytes.
			// end message_editor.rs adapted
			inserted := after.text[start..end]
			for parsed in parse_mention_links(&inserted, style, &e.host) {
				all_mentions << ParsedMention{ range: Range{ start: start + parsed.range.start, end: start + parsed.range.end }, uri: parsed.uri.clone() }
			}
		}
		if all_mentions.len > 0 {
			supports := e.session_capabilities.snapshot().supports_images()
			for parsed in all_mentions {
				mut anchored := e.host.call(NativeRequest{ op: .anchor_before, handles: [e.editor_handle.clone()], number: parsed.range.start }) or { panic(err) }
				anchor := take_anchor(mut anchored) or { panic('missing markdown mention anchor') }
				mut converted := e.host.call(NativeRequest{ op: .anchor_to_buffer, handles: [e.editor_handle.clone()], anchor: anchor }) or { panic(err) }
				buffer_anchor := take_anchor(mut converted) or { panic('markdown mention requires singleton buffer') }
				crease := e.host.call(NativeRequest{ op: .insert_crease, handles: [e.editor_handle.clone()], weak_handles: [e.workspace.clone()], anchor: buffer_anchor, count: parsed.range.end - parsed.range.start, uri: parsed.uri.clone() }) or { panic(err) }
				if !crease.boolean { continue }
				// URI-specific confirmation loads files, URLs and other contexts using
				// MentionSet's primitive resolver; its future is retained by the store.
				// message_editor.rs adapted L1340-L1341
				// Dispatch confirmation by MentionUri through the external MentionSet resolver, which loads file contents, fetches URLs and resolves the appropriate context.
				// end message_editor.rs adapted
				confirmation := e.host.call(NativeRequest{
					op:      .confirm_mention_uri
					handles: [
						e.mention_set.clone(),
						workspace.clone(),
					]
					uri:     parsed.uri.clone()
					boolean: supports
				}) or { panic(err) }
				mut resources := [e.mention_set.clone()]
				for i in 0 .. crease.handles.len {
					if crease.handles[i].kind != .sender { resources << crease.handles[i].clone() }
				}
				for i in 0 .. confirmation.handles.len {
					resources << confirmation.handles[i].clone()
				}
				// message_editor.rs adapted L1364-L1364
				// Keep the crease readiness sender alive through mention insertion, then drop it to signal that the crease is ready.
				// end message_editor.rs adapted
				e.host.effect(NativeRequest{ op: .insert_mention, handles: resources, number: crease.number, uri: parsed.uri.clone(), boolean: false })
				// The crease sender is dropped after insertion, signaling readiness.
				drop_owned(confirmation)
				drop_owned(crease)
			}
			return
		}
	}
	if e.handle_pasted_context(clipboard) { return }
	e.host.effect(NativeRequest{ op: .paste_item, handles: [e.editor_handle.clone()], clipboard: clipboard.clone() })
}

pub fn (mut e MessageEditor) handle_pasted_context(clipboard &ClipboardItem) bool {
	if clipboard.entries.len == 0 || clipboard.entries[0].kind == .text { return false }
	mut workspace := e.workspace.upgrade() or { return false }
	defer { workspace.drop() }
	mut project := e.host.workspace_project(&workspace)
	reply := e.host.call(NativeRequest{ op: .project_is_local, handles: [project.clone()] }) or { panic(err) }
	local := reply.boolean
	supports := e.session_capabilities.snapshot().supports_images()
	if !local && !supports {
		project.drop()
		return false
	}
	e.host.detach(resolve_pasted_context_items(project, local, supports, clipboard.entries.clone(), e.editor_handle.clone(), e.mention_set.clone(), e.workspace.clone(), e.host.clone()))
	return true
}

pub fn resolve_pasted_context_items(project NativeHandle, project_is_local bool, supports_images bool, entries []ClipboardEntry, editor NativeHandle, mentions NativeHandle, workspace WeakHandle, host Host) BackgroundTask {
	mut has_image := false
	for entry in entries {
		if entry.kind == .image {
			has_image = true
			break
		}
	}
	return BackgroundTask{ kind: .clipboard_context, host: host, project: [project], project_is_local: project_is_local, supports_images: supports_images, entries: entries, editor: [editor], mention_set: [mentions], workspace: [workspace], has_clipboard_image: has_image }
}

pub fn insert_resolved_pasted_context_items(items []ResolvedContextItem, added_worktrees []NativeHandle, editor NativeHandle, mentions NativeHandle, workspace WeakHandle, supports_images bool, host Host) BackgroundTask {
	return BackgroundTask{ kind: .insert_context, host: host, items: items, added_worktrees: added_worktrees, editor: [editor], mention_set: [mentions], workspace: [workspace], supports_images: supports_images }
}
