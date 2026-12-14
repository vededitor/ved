// SPDX-License-Identifier: GPL-3.0-or-later
// Link every production declaration and exercise owned APIs from all ten ports.
module main

import modules.agent.agentdiff
import modules.editor.codecontextmenus
import modules.debugger.debuggerpanel
import modules.agent.edit_prediction.editpredictionbutton
import modules.extensions.extensionhost
import modules.agent.inlineassistant
import modules.terminal.notebookui
import sync.arc
import modules.vim.vimcore
import modules.editor.wrapmap
import modules.application.zedbootstrap

fn retained_wrap_snapshot() wrapmap.WrapSnapshot {
	tab := wrapmap.tab_snapshot(wrapmap.TabData{ text: 'retained é🙂'.to_owned() }, 0, 4)
	view := wrapmap.new_snapshot(tab)
	return view.clone()
}

fn check_shared_editor_data() {
	buffer := agentdiff.buffer(1, agentdiff.BufferData{ text: 'retained buffer'.repeat(4) })
	retained := buffer.clone()
	assert buffer.strong_count() == 2
	drop_owned(buffer)
	snapshot := retained.get().state.snapshot()
	assert snapshot.text == 'retained buffer'.repeat(4)
	resource := debuggerpanel.native_handle(.project, 42, debuggerpanel.NativeResource{})
	weak := resource.downgrade()
	project_copy := resource.clone()
	drop_owned(resource)
	assert project_copy.id == 42
	drop_owned(project_copy)
	assert weak.upgrade() == none
}

fn check_notebook_item() {
	entity := notebookui.native_handle(.notebook, 4, notebookui.NativeResource{})
	weak := entity.downgrade()
	item := notebookui.new_notebook_item(notebookui.ProjectPath{ worktree_id: 7, path: 'book.ipynb'.to_owned() },
		notebookui.native_handle(.languages, 2, notebookui.NativeResource{}), notebookui.NotebookData{}, 3, entity.clone())
	item_copy := item.clone()
	retained := item_copy.entity().clone()
	drop_owned(item)
	drop_owned(item_copy)
	drop_owned(entity)
	assert retained.id == 4
	drop_owned(retained)
	assert weak.upgrade() == none
}

fn check_assistant_captures() {
	fs := arc.new(inlineassistant.Resource{ id: 1, name: 'owned filesystem'.to_owned() })
	builder := arc.new(inlineassistant.Resource{ id: 2, name: 'owned prompt builder'.to_owned() })
	host := inlineassistant.backend(inlineassistant.Backend{ name: 'owned backend'.to_owned() })
	mut assistant := inlineassistant.new_assistant(fs.clone(), builder.clone(), host.clone())
	assert fs.strong_count() == 2 && builder.strong_count() == 2 && host.strong_count() == 2
	assert *assistant.service_name() == 'owned backend'
	assistant.drop()
	assert fs.strong_count() == 1 && builder.strong_count() == 1 && host.strong_count() == 1
}

fn check_missing_native_startup() {
	mut task := zedbootstrap.new_task(zedbootstrap.JobSpec{ kind: .system_id }, arc.new(zedbootstrap.Backend{}))
	defer { task.drop() }
	if result := task.poll() {
		drop_owned(result)
		panic('unconnected native UUID service unexpectedly succeeded')
	} else {
		assert err.msg().contains('zedbootstrap: connect native uuid')
	}
}

fn main() {
	item := editpredictionbutton.MenuItem{ title: 'owned label'.repeat(8) }
	retained_item := item.clone()
	drop_owned(item)
	assert retained_item.label() == 'owned label'.repeat(8)
	view := retained_wrap_snapshot()
	assert *view.deref().text() == 'retained é🙂'
	assert view.max_point().column() == u32('retained é🙂'.len)
	check_shared_editor_data()
	check_notebook_item()
	check_assistant_captures()
	check_missing_native_startup()

	service := extensionhost.service(extensionhost.ServiceResource{ kind: 'filesystem'.to_owned(), state: 'retained service'.repeat(3) })
	retained_service := service.clone()
	drop_owned(service)
	assert retained_service.resource().state == 'retained service'.repeat(3)
	assert extensionhost.remote_sync_retry_delay(1000) == extensionhost.remote_sync_retry_delay(30)

	label := '&some_str: String'
	parts := codecontextmenus.split_completion_label(&label, &codecontextmenus.ByteRange{ start: 1, end: 9 }, &[]codecontextmenus.Highlight{})
	assert parts.main_text == '&some_str' && parts.suffix_text == ': String'
	query := 'é🙂'
	candidate := codecontextmenus.StringMatch{ string: 'xé🙂', positions: [1, 3] }
	assert codecontextmenus.exact_case_match_count(&query, &candidate) == 2
	assert vimcore.Mode.visual.is_visual()
	assert vimcore.Mode.helix_normal.has_selection()
	assert vimcore.Mode.helix_select.has_selection()
	println('All ten ownership translations linked; retained data, local policies and explicit missing-service errors passed.')
}
