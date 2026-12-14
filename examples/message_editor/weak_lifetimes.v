// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.agent.messageeditor as me

fn assert_temporary_resources_released(after u64) {
	for id, kind in message_harness.created_handles {
		if id > after && kind in [.project, .language_registry, .language, .task] {
			assert message_harness.released_handles[id] == 1
		}
	}
}

fn check_temporary_weak_upgrades(host &me.Host) {
	mut target := handle(.message_editor)
	target_id := target.id
	weak_target := target.downgrade()
	shared_caps := me.new_shared_capabilities(capabilities())
	delegate := me.MessageEditorCompletionDelegate{ session_capabilities: shared_caps.clone(), message_editor: weak_target.clone(), local_commands: me.new_local_commands(), host: host.clone() }
	for _ in 0 .. 16 {
		delegate.confirm_command()
		assert target.strong_count() == 1
		delegate.run_local_command(me.LocalCommand{ name: 'feedback' })
		assert target.strong_count() == 1
		delegate.slash_autocomplete_invoked()
		assert target.strong_count() == 1
	}
	// The adapter may retain its own clone. The caller's temporary owner must
	// still disappear, and queued work releases the final owner when consumed.
	message_harness.retain_deferred = true
	delegate.slash_autocomplete_invoked()
	assert target.strong_count() == 2
	target.drop()
	if mut queued := weak_target.upgrade() {
		queued.drop()
	} else {
		panic('queued callback lost its owner')
	}
	deferred_callbacks.clear()
	message_harness.retain_deferred = false
	assert weak_target.upgrade() == none
	assert message_harness.released_handles[target_id] == 1
	delegate.confirm_command()
	delegate.slash_autocomplete_invoked()
	drop_owned(delegate)
	assert shared_caps.strong_count() == 1

	mut workspace := handle(.workspace)
	mut project := handle(.project)
	workspace_id := workspace.id
	project_id := project.id
	weak_workspace := workspace.downgrade()
	weak_project := project.downgrade()
	// NativeRequest cleanup must consume nested owners as well as its top-level
	// handles. A callback error has the same request lifetime as success.
	request_result := host.call(me.NativeRequest{ op: .theme, handles: [project.clone()], mention: me.Mention{ tracked_buffers: [project.clone()] }, style: me.RenderSpec{ editor: [project.clone()] }, completion: [me.MessageEditorCompletionDelegate{ session_capabilities: shared_caps.clone(), message_editor: weak_target.clone(), local_commands: me.new_local_commands(), host: host.clone() }] }) or { panic(err) }
	drop_owned(request_result)
	assert project.strong_count() == 1 && shared_caps.strong_count() == 1
	message_harness.fail_repository = true
	mut failed := false
	host.call(me.NativeRequest{ op: .active_repository, handles: [project.clone()] }) or { failed = true }
	assert failed && project.strong_count() == 1
	message_harness.fail_repository = false

	before := message_harness.next_id
	message_harness.provide_registry = true
	mut editor := me.MessageEditor.new(handle(.message_editor), workspace.downgrade(), project.downgrade(), [handle(.thread_store)], shared_caps.clone(), 'agent', 'Ask', .full, host.clone())
	message_harness.provide_registry = false
	subscription_id := message_harness.last_subscription
	assert message_harness.released_handles[subscription_id] == 0
	assert project.strong_count() == 1 && workspace.strong_count() == 1
	weak_identity := editor.identity.downgrade()
	weak_editor := editor.editor_handle.downgrade()
	weak_mentions := editor.mention_set.downgrade()

	// The free optional-return helper already emits cleanup; keep it covered
	// on successful insertion and an early missing-entry result.
	if mut task := me.insert_project_path_as_context(me.ProjectPath{ path: '/project/file.rs' }, &editor.editor_handle, &editor.mention_set, &weak_workspace, true, host) {
		task.drop()
	} else {
		panic('context insertion failed')
	}
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	message_harness.project_entry_ready = false
	assert me.insert_project_path_as_context(me.ProjectPath{ path: '/missing.rs' }, &editor.editor_handle, &editor.mention_set, &weak_workspace, true, host) == none
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	message_harness.project_entry_ready = true

	editor.chat_with_follow()
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	editor.insert_message_blocks([]me.ContentBlock{}, false)
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	editor.insert_message_blocks([me.ContentBlock{ kind: .text, text: 'normal message' }], false)
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	editor.paste_item(&me.ClipboardItem{ entries: [me.ClipboardEntry{ kind: .text, text: 'ordinary text' }] })
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	editor.paste_item(&me.ClipboardItem{ entries: [me.ClipboardEntry{ kind: .text, text: 'selection', has_selection_metadata: true, selections: [me.ClipboardSelection{ file_path: '/project/file.rs', has_path: true, has_lines: true, start_line: 1, end_line: 3 }] }] })
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	message_harness.project_local = false
	editor.set_session_capabilities(me.new_shared_capabilities(me.SessionCapabilities.from_acp_commands(me.PromptCapabilities{}, []me.Command{})))
	assert !editor.handle_pasted_context(&me.ClipboardItem{ entries: [me.ClipboardEntry{ kind: .image }] })
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	message_harness.project_local = true
	editor.set_session_capabilities(shared_caps.clone())
	assert editor.handle_pasted_context(&me.ClipboardItem{ entries: [me.ClipboardEntry{ kind: .image, image: me.Image{ bytes: [u8(1)], format: 'image/png' } }] })
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	editor.add_images_from_picker()
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	editor.insert_thread_summary('thread', 'Title')
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	message_harness.omit_uri = true
	editor.insert_skill_crease(&me.AvailableSkill{ name: 'skill' })
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	message_harness.omit_uri = false
	message_harness.singleton = false
	editor.insert_skill_crease(&me.AvailableSkill{ name: 'skill' })
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	message_harness.singleton = true
	editor.insert_skill_crease(&me.AvailableSkill{ name: 'skill' })
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	editor.insert_branch_diff_crease()
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	message_harness.fail_repository = true
	editor.insert_branch_diff_crease()
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	message_harness.fail_repository = false
	message_harness.repository_available = true
	message_harness.crease_resources = true
	editor.insert_branch_diff_crease()
	assert message_harness.released_handles[message_harness.last_crease_sender] == 1
	assert message_harness.released_handles[message_harness.last_crease] == 1
	message_harness.crease_resources = false
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	message_harness.repository_available = false
	editor.insert_dragged_files([me.ProjectPath{ path: '/project/dragged.rs' }], []me.NativeHandle{})
	assert workspace.strong_count() == 1
	assert editor.mention_set.strong_count() == 1
	assert_temporary_resources_released(before)
	drop_owned(editor)
	assert message_harness.released_handles[subscription_id] == 1
	assert shared_caps.strong_count() == 1
	assert weak_identity.upgrade() == none
	assert weak_editor.upgrade() == none
	assert weak_mentions.upgrade() == none
	workspace.drop()
	project.drop()
	assert weak_workspace.upgrade() == none && weak_project.upgrade() == none
	assert message_harness.released_handles[workspace_id] == 1
	assert message_harness.released_handles[project_id] == 1
	mut buffer := handle(.buffer)
	weak_buffer := buffer.downgrade()
	mentions := [me.Mention{ kind: .text, content: 'context', tracked_buffers: [buffer.clone()] }]
	mut tracked := []me.NativeHandle{}
	block := me.mention_to_content_block(&me.Uri{ kind: .file, uri: 'file:///x' }, &mentions, true, mut tracked)
	assert block.kind == .resource && buffer.strong_count() == 3
	drop_owned(block)
	drop_owned(mentions)
	tracked.clear()
	assert buffer.strong_count() == 1
	buffer.drop()
	assert weak_buffer.upgrade() == none
	println('messageeditor: temporary weak upgrades, nested requests and deferred callback lifetimes passed')
}
