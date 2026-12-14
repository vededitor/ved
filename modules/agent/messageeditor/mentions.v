// SPDX-License-Identifier: GPL-3.0-or-later
module messageeditor

fn newest(snapshot &Snapshot) Selection {
	if snapshot.selections.len == 0 { return Selection{} }
	assert snapshot.newest_selection >= 0 && snapshot.newest_selection < snapshot.selections.len
	return snapshot.selections[snapshot.newest_selection]
}

fn insertion_anchor(host &Host, editor &NativeHandle, head bool) ?Anchor {
	snapshot := host.snapshot(editor)
	if !snapshot.singleton { return none }
	selection := newest(&snapshot)
	anchor := if head { selection.head } else { selection.start_anchor }
	mut reply := host.call(NativeRequest{ op: .anchor_to_buffer, handles: [editor.clone()], anchor: anchor }) or { return none }
	buffer_anchor := take_anchor(mut reply) or { return none }
	mut biased := host.call(NativeRequest{ op: .bias_left, handles: [editor.clone()], anchor: buffer_anchor }) or { return none }
	return take_anchor(mut biased)
}

pub fn insert_mention_for_project_path(path &ProjectPath, editor &NativeHandle, mentions &NativeHandle, project &NativeHandle, workspace &NativeHandle, supports_images bool, host &Host) ?NativeHandle {
	entry := host.call(NativeRequest{ op: .project_entry, handles: [project.clone()], path: path.clone() }) or { return none }
	if !entry.ready { return none }
	uri := host.make_uri(if entry.boolean { .directory } else { .file }, entry.secondary.clone(), '', Range{})
	anchor := insertion_anchor(host, editor, false) or { return none }
	host.insert(editor, &uri.link)
	host.insert_space(editor)
	mut reply := host.call(NativeRequest{
		op:      .confirm_mention_completion
		handles: [
			mentions.clone(),
			editor.clone(),
			workspace.clone(),
		]
		anchor:  anchor
		count:   uri.link.len
		text:    entry.text.clone()
		uri:     uri
		boolean: supports_images
	}) or { return none }
	if reply.handles.len == 0 { return none }
	return take_handle(mut reply)
}

pub fn insert_project_path_as_context(path ProjectPath, editor &NativeHandle, mentions &NativeHandle, workspace &WeakHandle, supports_images bool, host &Host) ?NativeHandle {
	strong := workspace.upgrade() or { return none }
	project := host.workspace_project(&strong)
	return insert_mention_for_project_path(&path, editor, mentions, &project, &strong, supports_images, host)
}

pub fn (mut e MessageEditor) insert_thread_summary(session_id string, title ?string) {
	if e.thread_store.len == 0 { return }
	mut workspace := e.workspace.upgrade() or { return }
	defer { workspace.drop() }
	mut name := 'New Agent Thread'.to_owned()
	if given := title {
		if given.len > 0 { name = given.clone() }
	}
	uri := e.host.make_uri(.thread, session_id, name.clone(), Range{})
	e.host.effect(NativeRequest{ op: .set_text, handles: [e.editor_handle.clone()], text: uri.link + '\n' })
	mut anchor_reply := e.host.call(NativeRequest{ op: .anchor_before, handles: [e.editor_handle.clone()], number: 0 }) or { panic(err) }
	anchor := take_anchor(mut anchor_reply) or { panic('missing initial thread mention anchor') }
	mut buffer_reply := e.host.call(NativeRequest{ op: .anchor_to_buffer, handles: [e.editor_handle.clone()], anchor: anchor }) or { panic(err) }
	buffer_anchor := take_anchor(mut buffer_reply) or { panic('thread mention requires singleton editor') }
	mut reply := e.host.call(NativeRequest{
		op:      .confirm_mention_completion
		handles: [
			e.mention_set.clone(),
			e.editor_handle.clone(),
			workspace.clone(),
		]
		anchor:  buffer_anchor
		count:   uri.link.len
		text:    name
		uri:     uri
		boolean: e.session_capabilities.snapshot().supports_images()
	}) or { panic(err) }
	e.host.detach(BackgroundTask{ kind: .join, host: e.host.clone(), joined_tasks: reply.handles })
}

pub fn (mut e MessageEditor) insert_skill_crease(skill &AvailableSkill) {
	mut workspace := e.workspace.upgrade() or { return }
	defer { workspace.drop() }
	mut reply := e.host.call(NativeRequest{ op: .make_uri, uri_kind: .skill, text: skill.name.clone(), secondary: skill.source.clone(), path: ProjectPath{ path: skill.skill_file_path.clone() } }) or { panic(err) }
	if reply.uris.len == 0 { return }
	uri := reply.uris.pop()
	anchor := insertion_anchor(&e.host, &e.editor_handle, false) or { return }
	text := uri.link + ' '
	e.host.insert(&e.editor_handle, &text)
	mut confirmed := e.host.call(NativeRequest{
		op:      .confirm_mention_completion
		handles: [
			e.mention_set.clone(),
			e.editor_handle.clone(),
			workspace.clone(),
		]
		anchor:  anchor
		count:   uri.link.len
		text:    uri.name.clone()
		uri:     uri
		boolean: false
	}) or { panic(err) }
	e.host.detach(BackgroundTask{ kind: .join, host: e.host.clone(), joined_tasks: confirmed.handles })
}

pub fn (mut e MessageEditor) insert_selections(selection string) {
	snapshot := e.host.snapshot(&e.editor_handle)
	if !snapshot.singleton { return }
	cursor := newest(&snapshot).head
	mut anchored := e.host.call(NativeRequest{ op: .anchor_before, handles: [e.editor_handle.clone()], number: int_min(cursor.offset, snapshot.text.len) }) or { panic(err) }
	anchor := take_anchor(mut anchored) or { return }
	mut completion := e.host.call(NativeRequest{
		op:                .completion_for_selections
		weak_handles:      [
			e.editor_handle.downgrade(),
			e.mention_set.downgrade(),
			e.workspace.clone(),
		]
		anchor:            anchor
		selection_context: selection
	}) or { panic(err) }
	if !completion.boolean { return }
	e.host.effect(NativeRequest{ op: .apply_completion, handles: [e.editor_handle.clone()], anchor: cursor, text: completion.text.clone() })
	e.host.effect(NativeRequest{ op: .autoscroll, handles: [e.editor_handle.clone()] })
	if completion.handles.len > 0 {
		e.host.effect(NativeRequest{ op: .confirm_completion, handles: completion.handles, text: 'Complete' })
	}
}

pub fn (mut e MessageEditor) add_images_from_picker() {
	if !e.session_capabilities.snapshot().supports_images() { return }
	e.host.detach(BackgroundTask{ kind: .image_picker, host: e.host.clone(), editor: [e.editor_handle.clone()], mention_set: [e.mention_set.clone()], workspace: [e.workspace.clone()] })
}

pub fn (mut e MessageEditor) insert_branch_diff_crease() {
	mut workspace := e.workspace.upgrade() or { return }
	defer { workspace.drop() }
	mut project := e.host.workspace_project(&workspace)
	defer { project.drop() }
	mut reply := e.host.call(NativeRequest{ op: .active_repository, handles: [project.clone()] }) or { return }
	if reply.handles.len == 0 { return }
	mut repo := take_handle(mut reply)
	defer { repo.drop() }
	mut request := e.host.call(NativeRequest{ op: .default_branch, handles: [repo.clone()], boolean: false }) or { panic(err) }
	e.host.detach(BackgroundTask{ kind: .branch_diff, host: e.host.clone(), editor: [e.editor_handle.clone()], mention_set: [e.mention_set.clone()], workspace: [e.workspace.clone()], task_handles: request.handles })
}

pub fn (mut e MessageEditor) insert_dragged_files(paths []ProjectPath, added_worktrees []NativeHandle) {
	mut workspace := e.workspace.upgrade() or { return }
	defer { workspace.drop() }
	mut project := e.host.workspace_project(&workspace)
	defer { project.drop() }
	supports := e.session_capabilities.snapshot().supports_images()
	mut tasks := []NativeHandle{}
	for path in paths {
		if task := insert_mention_for_project_path(&path, &e.editor_handle, &e.mention_set, &project, &workspace, supports, &e.host) {
			tasks << task
		}
	}
	e.host.detach(BackgroundTask{ kind: .join, host: e.host.clone(), joined_tasks: tasks, added_worktrees: added_worktrees })
}
