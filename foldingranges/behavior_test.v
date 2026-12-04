// vtest vflags: -ownership
module foldingranges

import sync.arc

struct TestHost implements Owned {
mut:
	enabled      bool = true
	settings     map[u64]bool
	buffers      []arc.Arc[BufferHandle]
	batches      []TaskBatch
	log          []string
	has_ranges   bool
	fail_fetch   bool
	allow_update bool = true
	installed    map[u64]FoldingRanges
}

fn make_host() TestHost {
	return TestHost{
		settings: {
			u64(1): true
			u64(2): false
			u64(3): true
		}
		buffers:  [arc.new(BufferHandle{ id: 1, name: 'one' }),
			arc.new(BufferHandle{ id: 2, name: 'two' }), arc.new(BufferHandle{ id: 3, name: 'three' })]
	}
}

fn (mut host TestHost) lsp_data_enabled(editor_id u64) bool {
	host.log << 'enabled:${editor_id}'
	return host.enabled
}

fn (mut host TestHost) lsp_data_buffers(editor_id u64, for_buffer ?u64) BufferBatch {
	_ = editor_id
	host.log << 'query:${for_buffer or { 0 }}'
	mut result := []arc.Arc[BufferHandle]{}
	for index in 0 .. host.buffers.len {
		if requested := for_buffer {
			if host.buffers[index].get().id != requested { continue }
		}
		result << host.buffers[index].clone()
	}
	return BufferBatch{ buffers: result }
}

fn (mut host TestHost) all_buffers(editor_id u64) BufferBatch {
	host.log << 'all:${editor_id}'
	mut result := []arc.Arc[BufferHandle]{}
	for index in 0 .. host.buffers.len { result << host.buffers[index].clone() }
	return BufferBatch{ buffers: result }
}

fn (mut host TestHost) folding_setting_enabled(buffer_id u64) bool {
	host.log << 'setting:${buffer_id}'
	return host.settings[buffer_id] or { false }
}

fn (mut host TestHost) spawn_lsp_data_tasks(editor_id u64, kind LspDataKind, for_buffer ?u64, batch TaskBatch) {
	_ = editor_id
	assert kind == .folding_ranges
	host.log << 'spawn:${for_buffer or { 0 }}'
	host.batches << batch
}

fn (mut host TestHost) has_lsp_folding_ranges(editor_id u64) bool {
	host.log << 'has:${editor_id}'
	return host.has_ranges
}

fn (mut host TestHost) clear_lsp_folding_ranges(editor_id u64, buffer_id u64) {
	_ = editor_id
	host.log << 'clear:${buffer_id}'
	host.installed.delete(buffer_id)
}

fn (mut host TestHost) notify(editor_id u64) { host.log << 'notify:${editor_id}' }

fn (mut host TestHost) wait_for_debounce(milliseconds u64) { host.log << 'wait:${milliseconds}' }

fn (mut host TestHost) fetch_folding_ranges(project_id u64, buffer_id u64) !FetchRequest {
	host.log << 'fetch:${project_id}:${buffer_id}'
	if host.fail_fetch { return error('project update failed') }
	return FetchRequest{ id: buffer_id }
}

fn (mut host TestHost) await_folding_ranges(request FetchRequest) FoldingRanges {
	host.log << 'await:${request.id}'
	return FoldingRanges{ ranges: [FoldingRange{ start_line: 1, end_line: 4, collapsed_text: 'body' }] }
}

fn (mut host TestHost) begin_editor_update(editor_id u64) bool {
	host.log << 'update:${editor_id}'
	return host.allow_update
}

fn (mut host TestHost) set_lsp_folding_ranges(editor_id u64, buffer_id u64, ranges FoldingRanges) {
	host.log << 'set:${editor_id}:${buffer_id}'
	host.installed[buffer_id] = ranges
}

fn test_refresh_guards_and_project_availability() {
	mut host := make_host()
	mut editor := new_editor(7)
	editor.refresh_folding_ranges(none, mut host)
	assert host.log == ['enabled:7']
	host.log.clear()
	editor.use_document_folding_ranges = true
	host.enabled = false
	editor.refresh_folding_ranges(none, mut host)
	assert host.log == ['enabled:7']
	host.log.clear()
	host.enabled = true
	editor.refresh_folding_ranges(none, mut host)
	assert host.log == ['enabled:7'] && host.batches.len == 0
}

fn test_refresh_filters_and_shares_captured_buffers() {
	project := arc.new(ProjectHandle{ id: 9 })
	mut editor := new_editor_with_project(7, project.clone())
	editor.use_document_folding_ranges = true
	mut host := make_host()
	editor.refresh_folding_ranges(none, mut host)
	assert host.log == ['enabled:7', 'query:0', 'setting:1', 'setting:2', 'setting:3', 'spawn:0']
	assert host.batches.len == 1 && host.batches[0].tasks.len == 2
	assert host.batches[0].tasks[0].buffer_id == 1 && host.batches[0].tasks[1].buffer_id == 3
	assert arc.ptr_eq(&host.batches[0].tasks[0].buffer, &host.buffers[0])
	assert project.strong_count() == 2
	assert host.buffers[0].strong_count() == 2
	host.log.clear()
	editor.refresh_folding_ranges(u64(2), mut host)
	assert host.batches[1].tasks.len == 0
	assert host.log == ['enabled:7', 'query:2', 'setting:2', 'spawn:2']
	assert editor.id() == 7 && project.strong_count() == 2
}

fn test_enabled_query_short_circuits_and_borrows_editor() {
	mut editor := new_editor(7)
	mut host := make_host()
	host.has_ranges = true
	assert !editor.document_folding_ranges_enabled(mut host)
	assert host.log.len == 0
	editor.use_document_folding_ranges = true
	assert editor.document_folding_ranges_enabled(mut host)
	host.has_ranges = false
	assert !editor.document_folding_ranges_enabled(mut host)
	assert host.log == ['has:7', 'has:7'] && editor.id() == 7
}

fn test_clear_disabled_ranges_notifies_once_then_refreshes() {
	mut editor := new_editor_with_project(7, arc.new(ProjectHandle{ id: 9 }))
	editor.use_document_folding_ranges = true
	mut host := make_host()
	host.settings[3] = false
	editor.clear_disabled_lsp_folding_ranges(mut host)
	assert host.log == ['all:7', 'setting:1', 'setting:2', 'setting:3', 'clear:2', 'clear:3', 'notify:7',
		'enabled:7', 'query:0', 'setting:1', 'setting:2', 'setting:3', 'spawn:0']
	assert host.batches[0].tasks.len == 1
}

fn test_clear_without_disabled_buffers_still_refreshes() {
	mut editor := new_editor_with_project(7, arc.new(ProjectHandle{ id: 9 }))
	mut host := make_host()
	editor.clear_disabled_lsp_folding_ranges(mut host)
	assert host.log.len == 0
	editor.use_document_folding_ranges = true
	host.settings[2] = true
	editor.clear_disabled_lsp_folding_ranges(mut host)
	assert !host.log.any(it.starts_with('notify:'))
	assert host.batches.len == 1 && host.batches[0].tasks.len == 3
}

fn test_task_waits_fetches_installs_and_notifies_in_order() {
	project := arc.new(ProjectHandle{ id: 9 })
	mut editor := new_editor_with_project(7, project.clone())
	editor.use_document_folding_ranges = true
	mut host := make_host()
	editor.refresh_folding_ranges(u64(1), mut host)
	mut batch := host.batches.pop()
	task := batch.tasks.pop()
	buffer_lifetime := task.buffer.downgrade()
	host.buffers.clear()
	host.log.clear()
	task.run(mut host)
	assert host.log == ['wait:50', 'fetch:9:1', 'await:1', 'update:7', 'set:7:1', 'notify:7']
	assert host.installed[1].ranges[0].collapsed_text or { '' } == 'body'
	assert project.strong_count() == 2
	assert buffer_lifetime.upgrade() == none
	assert editor.id() == 7
}

fn test_task_does_not_keep_project_alive() {
	mut editor := new_editor_with_project(7, arc.new(ProjectHandle{ id: 9 }))
	editor.use_document_folding_ranges = true
	mut host := make_host()
	editor.refresh_folding_ranges(u64(1), mut host)
	mut batch := host.batches.pop()
	task := batch.tasks.pop()
	editor.clear_project()
	host.log.clear()
	task.run(mut host)
	assert host.log == ['wait:50']
}

fn queue_without_retaining_editor(project &arc.Arc[ProjectHandle], mut host TestHost) {
	mut editor := new_editor_with_project(7, project.clone())
	editor.use_document_folding_ranges = true
	editor.refresh_folding_ranges(u64(1), mut host)
}

fn test_task_does_not_keep_editor_alive() {
	project := arc.new(ProjectHandle{ id: 9 })
	mut host := make_host()
	queue_without_retaining_editor(&project, mut host)
	mut batch := host.batches.pop()
	task := batch.tasks.pop()
	host.log.clear()
	task.run(mut host)
	assert host.log == ['wait:50', 'fetch:9:1', 'await:1']
	assert project.strong_count() == 1
}

fn test_task_ignores_failed_project_and_editor_updates() {
	mut editor := new_editor_with_project(7, arc.new(ProjectHandle{ id: 9 }))
	editor.use_document_folding_ranges = true
	mut host := make_host()
	editor.refresh_folding_ranges(u64(1), mut host)
	mut first := host.batches.pop()
	host.log.clear()
	host.fail_fetch = true
	first.tasks.pop().run(mut host)
	assert host.log == ['wait:50', 'fetch:9:1']
	editor.refresh_folding_ranges(u64(1), mut host)
	mut second := host.batches.pop()
	host.log.clear()
	host.fail_fetch = false
	host.allow_update = false
	second.tasks.pop().run(mut host)
	assert host.log == ['wait:50', 'fetch:9:1', 'await:1', 'update:7']
}

fn test_editor_handle_borrows_real_shared_owner() {
	editor := new_editor(7)
	first := editor.handle()
	second := editor.handle()
	assert first.id == 7 && second.id == 7 && editor.id() == 7
}
