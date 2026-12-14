// vtest vflags: -ownership -no-skip-unused
module skillcreatorpage

import modules.extensions.wasmhostv080 as api

#include "@VMODROOT/modules/extensions/wasmhostv080/runtime_fixture.h"

fn C.runtime_test_reset()
fn C.runtime_test_allocate(int, int, uint) u64
fn C.runtime_test_context(u64) voidptr
fn C.runtime_test_poll(u64) int
fn C.runtime_test_release(u64)
fn C.runtime_test_live() u32
fn C.runtime_test_cancelled() u32

struct PageNativeCaptures {
mut:
	owners []api.Handle
	weak   []api.WeakHandle
}

fn page_test_release(id u64) {
	mut captures := unsafe { &PageNativeCaptures(C.runtime_test_context(id)) }
	captures.owners = []
	captures.weak = []
	C.runtime_test_release(id)
}

fn page_test_native(kind api.NativeKind, outcome int, owners []api.Handle, weak []api.WeakHandle) api.Handle {
	id := C.runtime_test_allocate(int(kind == .future), outcome, uint(sizeof(PageNativeCaptures)))
	unsafe { *(&PageNativeCaptures(C.runtime_test_context(id))) = PageNativeCaptures{ owners: owners, weak: weak } }
	return api.handle(id, kind, page_test_release)
}

fn page_owner() api.Handle { return page_test_native(.state, 0, [], []) }

fn page_unit_poll(native &api.Handle) api.NativePoll[api.Unit] {
	if C.runtime_test_poll(native.id()) == 0 { return api.native_pending[api.Unit]() }
	return api.native_ready[api.Unit](api.Unit{})
}

fn page_language_poll(native &api.Handle) api.NativePoll[api.Handle] {
	if C.runtime_test_poll(native.id()) == 0 { return api.native_pending[api.Handle]() }
	return api.native_ready[api.Handle](page_owner())
}

fn page_path_poll(native &api.Handle) api.NativePoll[ImportedSkillPath] {
	result := C.runtime_test_poll(native.id())
	if result == 0 { return api.native_pending[ImportedSkillPath]() }
	if result == 2 { return api.native_failed[ImportedSkillPath](api.failure('write denied')) }
	return api.native_ready[ImportedSkillPath](ImportedSkillPath{ display: '/native/skills/new/SKILL.md', native: page_owner() })
}

fn page_http_poll(native &api.Handle) api.NativePoll[SkillHttpResponse] {
	result := C.runtime_test_poll(native.id())
	if result == 0 { return api.native_pending[SkillHttpResponse]() }
	if result == 2 { return api.native_failed[SkillHttpResponse](api.failure('offline')) }
	return api.native_ready[SkillHttpResponse](SkillHttpResponse{ status: 200, native: page_owner() })
}

fn page_bytes_poll(native &api.Handle) api.NativePoll[[]u8] {
	if C.runtime_test_poll(native.id()) == 0 { return api.native_pending[[]u8]() }
	return api.native_ready[[]u8]('---\nfixture frontmatter\n---\nfixture body'.bytes())
}

fn page_exists_poll(native &api.Handle) api.NativePoll[SkillPathExistence] {
	if C.runtime_test_poll(native.id()) == 0 { return api.native_pending[SkillPathExistence]() }
	return api.native_ready[SkillPathExistence](SkillPathExistence{})
}

struct PageFixture {
mut:
	entity               api.Handle
	settings             api.Handle
	projects             []api.Handle
	worktrees            []api.Handle
	remote               []api.Handle
	inputs               []InputOptions
	body_options         []BodyEditorOptions
	texts                map[u64]string
	paths                map[u64]string
	input_errors         map[u64]string
	log                  []string
	focused              u64
	markdown             []MarkdownTask
	deferred             []DeferredAction
	mutations            []PageMutation
	notifications        int
	events               []SkillCreatorEvent
	timers               []u64
	selected_project     bool
	selected_worktree_id u64 = 77
	matching_project     int = -1
	save_outcome         int = 1
	remote_start_failure bool
	saved_fields         []SkillFields
	save_scopes          []string
	saved_project_ids    []u64
	write_entries        []string
	hook_exists          bool
	hook_calls           int
	clipboard            ?string
	creator_visible      bool
	request_count        int
	http_outcome         int = 1
	frontmatter_error    bool
	set_languages        int
}

fn page_fixture() PageFixture { return PageFixture{ entity: page_owner(), settings: page_owner() } }

fn (mut host PageFixture) app_fs() api.Handle {
	host.log << 'fs'
	return page_owner()
}

fn (mut host PageFixture) app_languages() api.Handle {
	host.log << 'languages'
	return page_owner()
}

fn (mut host PageFixture) http_client() api.Handle {
	host.log << 'http'
	return page_owner()
}

fn (mut host PageFixture) new_focus_handle() api.Handle { return page_owner() }

fn (mut host PageFixture) new_input(options InputOptions) api.Handle {
	owner := page_owner()
	host.inputs << options
	host.texts[owner.id()] = ''.to_owned()
	return owner
}

fn (mut host PageFixture) new_local_buffer(text string, language_registry api.Handle) api.Handle {
	assert text == ''
	return page_test_native(.state, 0, [language_registry], [])
}

fn (mut host PageFixture) new_body_editor(buffer api.Handle, options BodyEditorOptions) api.Handle {
	host.body_options << options
	editor := page_test_native(.state, 0, [buffer], [])
	host.texts[editor.id()] = ''.to_owned()
	return editor
}

fn (mut host PageFixture) begin_language_for_name(registry api.Handle, name string) api.Job[api.Handle] {
	assert name == 'Markdown'
	return api.job[api.Handle](page_test_native(.future, 1, [registry], []), page_language_poll)
}

fn (mut host PageFixture) detach_markdown(task MarkdownTask) { host.markdown << task }

fn (mut host PageFixture) editor_buffer(editor &api.Handle) api.Handle { return editor.clone() }

fn (mut host PageFixture) singleton_buffer(buffer &api.Handle) ?api.Handle { return buffer.clone() }

fn (mut host PageFixture) set_buffer_language(buffer api.Handle, language api.Handle) ! {
	host.set_languages++
	drop_owned(buffer)
	drop_owned(language)
}

fn (mut host PageFixture) input_editor(field &api.Handle) api.Handle { return field.clone() }

fn (mut host PageFixture) current_page_weak() api.WeakHandle { return host.entity.downgrade() }

fn (mut host PageFixture) subscribe_editor(editor api.Handle, page api.WeakHandle, event PageEventKind) api.Handle {
	host.log << 'subscribe:${event}'
	return page_test_native(.state, 0, [editor], [page])
}

fn (mut host PageFixture) subscribe_body(editor &api.Handle, page api.WeakHandle) api.Handle {
	return page_test_native(.state, 0, [editor.clone()], [page])
}

fn (mut host PageFixture) install_page_wake(page api.WeakHandle) api.Handle {
	return page_test_native(.state, 0, [], [page])
}

fn (mut host PageFixture) schedule_page_poll() { host.log << 'poll scheduled' }

fn (mut host PageFixture) new_scroll_handle() api.Handle { return page_owner() }

fn (mut host PageFixture) editor_focus(editor &api.Handle) api.Handle { return editor.clone() }

fn (mut host PageFixture) is_focused(focus &api.Handle) bool { return host.focused == focus.id() }

fn (mut host PageFixture) contains_focused(focus &api.Handle) bool {
	return host.focused == focus.id()
}

fn (mut host PageFixture) focus_with_tab(focus api.Handle, index int, stop bool) api.Handle {
	assert index >= 0 && stop
	return focus
}

fn (mut host PageFixture) focus(focus &api.Handle) {
	host.focused = focus.id()
	host.log << 'focus'
}

fn (mut host PageFixture) focus_next() { host.log << 'next' }

fn (mut host PageFixture) focus_previous() { host.log << 'previous' }

fn (mut host PageFixture) editor_text(editor &api.Handle) string {
	return (host.texts[editor.id()] or { ''.to_owned() }).clone()
}

fn (mut host PageFixture) set_input_text(editor &api.Handle, text &string) {
	host.log << 'input:${host.focused == editor.id()}'
	host.texts[editor.id()] = text.clone()
}

fn (mut host PageFixture) set_body_text(editor &api.Handle, text string) {
	host.log << 'body'
	host.texts[editor.id()] = text
}

fn (mut host PageFixture) set_input_error(editor &api.Handle, error ?string) {
	host.input_errors[editor.id()] = error or { ''.to_owned() }
}

fn (mut host PageFixture) validate_name(name &string) ! {
	if name.len == 0 { return error('Name is required.') }
}

fn (mut host PageFixture) validate_description(description &string) ! {
	if description.len == 0 { return error('Description is required.') }
}

fn (mut host PageFixture) notify() { host.notifications++ }

fn (mut host PageFixture) emit(event SkillCreatorEvent) { host.events << event }

fn (mut host PageFixture) defer_action(action DeferredAction) { host.deferred << action }

fn (mut host PageFixture) update_page(page &api.WeakHandle, mutation PageMutation) ! {
	owner := page.upgrade() or { return error('page closed') }
	host.log << 'update'
	host.mutations << mutation
	drop_owned(owner)
}

fn (mut host PageFixture) log_error(error api.Failure) {
	host.log << error.display.clone()
	drop_owned(error)
}

fn (mut host PageFixture) begin_timer(milliseconds u64) api.Job[api.Unit] {
	host.timers << milliseconds
	return api.job[api.Unit](page_test_native(.future, 1, [], []), page_unit_poll)
}

fn (mut host PageFixture) settings_snapshot(window &api.Handle) SettingsSnapshot {
	assert window.id() == host.settings.id()
	return SettingsSnapshot{ project_file: host.selected_project, worktree_id: host.selected_worktree_id, original_window: [window.clone()] }
}

fn (mut host PageFixture) all_projects(original_window []api.Handle) []api.Handle {
	drop_owned(original_window)
	return host.projects.clone()
}

fn (mut host PageFixture) worktree_for_id(project &api.Handle, id u64) ?api.Handle {
	assert id == 77
	if host.matching_project >= 0 && project.id() == host.projects[host.matching_project].id() {
		return host.worktrees[0].clone()
	}
	return none
}

fn (mut host PageFixture) remote_global_project(window &api.Handle) ?api.Handle {
	assert window.id() == host.settings.id()
	if host.remote.len > 0 { return host.remote[0].clone() }
	return none
}

fn (mut host PageFixture) global_skills_dir() api.NativePath {
	return api.NativePath{ bytes: '/global/skills'.bytes() }
}

fn (mut host PageFixture) begin_write_disk(fs api.Handle, directory api.NativePath, fields SkillFields) api.Job[ImportedSkillPath] {
	assert directory.bytes == '/global/skills'.bytes()
	host.save_scopes << 'local'
	host.saved_fields << fields
	return api.job[ImportedSkillPath](page_test_native(.future, host.save_outcome, [fs], []), page_path_poll)
}

fn (mut host PageFixture) begin_remote_global(project api.Handle, fields SkillFields) !api.Job[ImportedSkillPath] {
	if host.remote_start_failure {
		drop_owned(project)
		drop_owned(fields)
		return error('context closed')
	}
	host.save_scopes << 'remote'
	host.saved_fields << fields
	host.saved_project_ids << project.id()
	return api.job[ImportedSkillPath](page_test_native(.future, host.save_outcome, [project], []), page_path_poll)
}

fn (mut host PageFixture) skills_updated_hook() ?api.Handle {
	if host.hook_exists { return page_owner() }
	return none
}

fn (mut host PageFixture) invoke_skills_updated(hook api.Handle) {
	host.hook_calls++
	drop_owned(hook)
}

fn (mut host PageFixture) clipboard_text() ?string {
	if value := host.clipboard { return value.clone() }
	return none
}

fn (mut host PageFixture) creator_page(window &api.Handle) ?api.Handle {
	assert window.id() == host.settings.id()
	if host.creator_visible { return host.entity.clone() }
	return none
}

fn (mut host PageFixture) theme() PageTheme { panic('render fixture supplies themes separately') }

fn (mut host PageFixture) boxed_clone_action(action &api.Handle) api.Handle {
	return page_test_native(.state, 0, [action.clone()], [])
}

fn (mut host PageFixture) dispatch_action(action api.Handle) { drop_owned(action) }

fn (mut host PageFixture) env_var(name &string) ?string {
	assert *name == 'GITHUB_TOKEN'
	return none
}

fn (mut host PageFixture) parse_url(input &string) !SkillUrl {
	parts := input.split('://')
	if parts.len != 2 { return error('invalid URL') }
	tail := parts[1].split('/')
	if tail.len == 0 { return error('invalid URL') }
	return SkillUrl{ canonical: input.clone(), scheme: parts[0].clone(), host: tail[0].clone(), hierarchical: true, path_segments: tail[1..].clone(), native: page_owner() }
}

fn (mut host PageFixture) max_skill_file_size() int { return 65536 }

fn (mut host PageFixture) max_skill_description_len() int { return 1024 }

fn (mut host PageFixture) build_get(url &string, redirects SkillRedirectPolicy, authorization ?string) !api.Handle {
	assert url.starts_with('https://raw.githubusercontent.com/')
	assert redirects == .follow_all && authorization == none
	host.request_count++
	return page_owner()
}

fn (mut host PageFixture) send_skill_request(http api.Handle, request api.Handle) api.Job[SkillHttpResponse] {
	return api.job[SkillHttpResponse](page_test_native(.future, host.http_outcome, [
		http,
		request,
	], []), page_http_poll)
}

fn (mut host PageFixture) read_skill_body(response SkillHttpResponse, maximum u64) api.Job[[]u8] {
	assert maximum == 65537
	return api.job[[]u8](page_test_native(.future, 1, [response.native], []), page_bytes_poll)
}

fn (mut host PageFixture) decode_skill_utf8(bytes []u8) !string { return bytes.bytestr() }

fn (mut host PageFixture) skill_utf8_lossy(bytes &[]u8) string { return bytes.bytestr() }

fn (mut host PageFixture) parse_skill_file(content &string) !ImportedSkill {
	assert content.trim_left(skill_whitespace).starts_with('---')
	if host.frontmatter_error { return error('invalid frontmatter') }
	return ImportedSkill{ name: 'imported-name', description: 'Imported description', body: '  imported body  ', disable_model_invocation: true }
}

fn (mut host PageFixture) slugify_skill_name(stem &string) ?string {
	return stem.to_lower().replace(' ', '-')
}

fn (mut host PageFixture) truncate_skill_description(description &string, maximum int) string {
	return if description.len <= maximum { description.clone() } else { description[..maximum] }
}

fn (mut host PageFixture) project_skills_relative_path() string {
	return '.agents/skills'.to_owned()
}

fn (mut host PageFixture) skill_file_name() string { return 'SKILL.md'.to_owned() }

fn (mut host PageFixture) skill_relative_path(value &string) !api.Handle {
	owner := page_owner()
	host.paths[owner.id()] = value.clone()
	return owner
}

fn (mut host PageFixture) join_skill_relative_path(parent &api.Handle, child &api.Handle) api.Handle {
	owner := page_owner()
	host.paths[owner.id()] = '${host.paths[parent.id()]}/${host.paths[child.id()]}'
	return owner
}

fn (mut host PageFixture) absolutize_skill_path(worktree &api.Handle, relative &api.Handle) ImportedSkillPath {
	return ImportedSkillPath{
		display: '/project/${host.paths[relative.id()]}'
		native:  page_test_native(.state, 0, [
			worktree.clone(),
			relative.clone(),
		], [])
	}
}

fn (mut host PageFixture) host_skill_path_is_dir(project api.Handle, absolute ImportedSkillPath) ?api.Job[SkillPathExistence] {
	host.saved_project_ids << project.id()
	return api.job[SkillPathExistence](page_test_native(.future, 1, [project, absolute.native], []), page_exists_poll)
}

fn (mut host PageFixture) existing_skill_path_error(name &string, absolute &ImportedSkillPath, is_directory bool) api.Failure {
	return api.failure('exists ${*name}: ${absolute.display}: ${is_directory}')
}

fn (mut host PageFixture) format_skill_file(name &string, description &string, body &string, disable_model_invocation bool) !string {
	host.saved_fields << SkillFields{ name: name.clone(), description: description.clone(), body: body.clone(), disable_model_invocation: disable_model_invocation }
	return '${*name}|${*description}|${*body}|${disable_model_invocation}'
}

fn (mut host PageFixture) create_skill_entry(worktree api.Handle, relative api.Handle, is_directory bool, content []u8) api.Job[api.Unit] {
	assert !is_directory
	host.save_scopes << 'project'
	host.write_entries << content.bytestr()
	return api.job[api.Unit](page_test_native(.future, 1, [worktree, relative], []), page_unit_poll)
}

fn page_fill(mut page SkillCreatorPage, mut host PageFixture) {
	host.texts[page.name_editor.id()] = 'new-skill'.to_owned()
	host.texts[page.description_editor.id()] = 'Description'.to_owned()
	host.texts[page.body_editor.id()] = 'Body'.to_owned()
}

fn page_flush_deferred(mut page SkillCreatorPage, mut host PageFixture, mut imports PageFixture) {
	for host.deferred.len > 0 {
		action := host.deferred.pop_left()
		action.run(mut host)
	}
	for host.mutations.len > 0 {
		page.apply_mutation(host.mutations.pop_left(), mut host, mut imports)
	}
}

fn page_drain(mut page SkillCreatorPage, mut host PageFixture, mut imports PageFixture, mut worktrees PageFixture) {
	for _ in 0 .. 12 { page.poll_pending(mut host, mut imports, mut worktrees) }
}

fn test_constructor_editor_configuration_focus_and_detached_markdown() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	page := new_skill_creator_page(host.settings.downgrade(), mut host)
	assert host.inputs.len == 3 && page.subscriptions.len == 4
	assert host.focused == page.name_editor.id()
	assert host.inputs[0].tab_index == 1 && host.inputs[0].tab_stop
	assert host.inputs[1].label or { '' } == 'Name'
	assert host.inputs[2].tab_index == 3
	assert host.body_options[0].soft_wrap_editor_width && host.body_options[0].modal_editing
	assert !host.body_options[0].show_gutter && !host.body_options[0].show_wrap_guides && !host.body_options[0].show_indent_guides
	assert host.body_options[0].current_line_highlight_none
	mut markdown := host.markdown.pop()
	assert !markdown.poll(mut host)
	assert markdown.poll(mut host) && host.set_languages == 1
	assert page.native_focus_lease().id == page.focus_owner.id()
}

fn test_editor_events_validate_only_edits_and_ignore_unfocused_url_changes() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	mut page := new_skill_creator_page(host.settings.downgrade(), mut host)
	page.save_error = 'old'.to_owned()
	page.handle_editor_event(.name, .other, mut host)
	assert page.save_error or { '' } == 'old'
	page.handle_editor_event(.name, .buffer_edited, mut host)
	assert host.input_errors[page.name_editor.id()] == 'Name is required.' && page.save_error == none
	page.handle_editor_event(.description, .buffer_edited, mut host)
	assert host.input_errors[page.description_editor.id()] == 'Description is required.'
	host.texts[page.body_editor.id()] = '\u2003\u00a0'.to_owned()
	page.handle_editor_event(.body, .buffer_edited, mut host)
	assert page.body_error or { '' } == 'Body is required.'
	host.texts[page.url_editor.id()] = 'https://github.com/o/r/blob/main/SKILL.md'.to_owned()
	page.handle_editor_event(.url, .buffer_edited, mut host)
	assert host.timers.len == 0
	host.focused = page.url_editor.id()
	page.handle_editor_event(.url, .buffer_edited, mut host)
	assert host.timers == [u64(300)]
	page_fill(mut page, mut host)
	assert page.is_valid(mut host)
}

fn test_open_url_defers_text_before_focus_and_explicit_start_cancels_debounce() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	mut page := new_skill_creator_page(host.settings.downgrade(), mut host)
	page.open_url_import('https://github.com/o/r/blob/main/SKILL.md', mut host)
	assert page.current_url(mut host) == '' && host.deferred.len == 1
	page_flush_deferred(mut page, mut host, mut imports)
	assert host.log.contains('input:false') && host.focused == page.url_editor.id()
	assert page.url_import_status.kind == .fetching && imports.request_count == 1
	page.schedule_url_import(mut host)
	before := C.runtime_test_cancelled()
	page.start_url_import(mut host, mut imports)
	assert C.runtime_test_cancelled() == before + 1
	page_drain(mut page, mut host, mut imports, mut worktrees)
	page_flush_deferred(mut page, mut host, mut imports)
	assert page.current_name(mut host) == 'imported-name' && page.current_body(mut host) == 'imported body'
	assert page.disable_model_invocation && host.focused == page.name_editor.id()
	assert page.body_error == none && page.url_import_status.kind == .idle
}

fn test_empty_open_url_clears_existing_text_and_empty_initial_state_only_focuses() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	mut page := new_skill_creator_page(host.settings.downgrade(), mut host)
	page.open_url_import(none, mut host)
	assert host.deferred.len == 0 && host.focused == page.url_editor.id()
	host.texts[page.url_editor.id()] = 'old'.to_owned()
	page.open_url_import(none, mut host)
	assert host.deferred.len == 1
	page_flush_deferred(mut page, mut host, mut imports)
	assert page.current_url(mut host) == '' && imports.request_count == 0
	page.schedule_url_import(mut host)
	assert host.timers.len == 0
}

fn test_inline_install_review_keeps_url_and_network_untouched_and_reports_parse_errors() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	mut page := new_skill_creator_page(host.settings.downgrade(), mut host)
	host.texts[page.url_editor.id()] = 'unchanged'.to_owned()
	page.apply_open_mode(OpenMode{ kind: .install, content: '---\nmetadata\n---\nbody' }, mut host, mut imports)
	page_flush_deferred(mut page, mut host, mut imports)
	assert page.current_url(mut host) == 'unchanged' && imports.request_count == 0
	assert page.current_name(mut host) == 'imported-name'
	imports.frontmatter_error = true
	page.open_install_review('---\ninvalid', mut host, mut imports)
	assert page.save_error or { '' } == "Couldn't read shared skill: invalid frontmatter"
}

fn test_debounce_fetch_errors_and_invalid_url_never_start_a_request() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	mut page := new_skill_creator_page(host.settings.downgrade(), mut host)
	host.texts[page.url_editor.id()] = 'http://github.com/o/r/blob/main/SKILL.md'.to_owned()
	page.start_url_import(mut host, mut imports)
	assert page.url_import_status.kind == .error && imports.request_count == 0
	host.texts[page.url_editor.id()] = '\u2003https://github.com/o/r/blob/main/SKILL.md\u00a0'.to_owned()
	imports.http_outcome = 2
	page.schedule_url_import(mut host)
	page_drain(mut page, mut host, mut imports, mut worktrees)
	assert imports.request_count == 1 && page.url_import_status.kind == .error
	assert page.url_import_status.error.contains('failed to fetch')
}

fn test_scope_lookup_prefers_matching_worktree_and_otherwise_remote_or_local() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	host.selected_project = true
	host.projects = [page_owner(), page_owner()]
	host.worktrees = [page_owner()]
	host.matching_project = 1
	window := host.settings.clone()
	project := location_for_settings_file(&window, [page_owner()], mut host)
	assert project.kind == .project && project.projects[0].id() == host.projects[1].id()
	host.matching_project = -1
	remote := page_owner()
	location := location_for_settings_file(&window, [remote.clone()], mut host)
	assert location.kind == .remote_global && location.projects[0].id() == remote.id()
	local := location_for_settings_file(&window, [], mut host)
	assert local.kind == .local
}

fn test_save_validates_blocks_dismissal_refreshes_hook_and_emits_saved() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	mut page := new_skill_creator_page(host.settings.downgrade(), mut host)
	page.save_skill(mut host, mut worktrees)
	assert !page.saving && host.save_scopes.len == 0
	page_fill(mut page, mut host)
	page.disable_model_invocation = true
	host.hook_exists = true
	page.save_skill(mut host, mut worktrees)
	page.cancel(mut host)
	assert page.saving && host.events.len == 0 && host.save_scopes == ['local']
	page.save_skill(mut host, mut worktrees)
	assert host.save_scopes.len == 1
	page_drain(mut page, mut host, mut imports, mut worktrees)
	assert !page.saving && host.events == [SkillCreatorEvent.saved] && host.hook_calls == 1
	assert host.saved_fields[0].disable_model_invocation && host.saved_fields[0].body == 'Body'
	page.cancel(mut host)
	assert host.events.last() == .dismissed
}

fn test_save_scope_is_resolved_at_click_and_remote_start_failures_are_reported() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	mut page := new_skill_creator_page(host.settings.downgrade(), mut host)
	page_fill(mut page, mut host)
	host.remote = [page_owner()]
	page.save_skill(mut host, mut worktrees)
	page_drain(mut page, mut host, mut imports, mut worktrees)
	assert host.save_scopes == ['remote'] && host.saved_project_ids[0] == host.remote[0].id()
	host.remote_start_failure = true
	page.save_skill(mut host, mut worktrees)
	assert page.saving
	page_drain(mut page, mut host, mut imports, mut worktrees)
	assert !page.saving && page.save_error or { '' } == 'context closed'
	host.remote_start_failure = false
	host.save_outcome = 2
	page.save_skill(mut host, mut worktrees)
	page_drain(mut page, mut host, mut imports, mut worktrees)
	assert page.save_error or { '' } == 'write denied'
}

fn test_project_save_uses_real_selected_worktree_and_translated_write_continuation() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	mut page := new_skill_creator_page(host.settings.downgrade(), mut host)
	page_fill(mut page, mut host)
	host.selected_project = true
	host.projects = [page_owner()]
	host.worktrees = [page_owner()]
	host.matching_project = 0
	page.save_skill(mut host, mut worktrees)
	page_drain(mut page, mut host, mut imports, mut worktrees)
	assert worktrees.save_scopes == ['project'] && worktrees.saved_project_ids[0] == host.projects[0].id()
	assert worktrees.write_entries == ['new-skill|Description|Body|false'] && host.events == [SkillCreatorEvent.saved]
}

fn test_dead_settings_window_falls_back_local_and_dropped_page_cancels_pending_jobs() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	mut page := new_skill_creator_page(host.settings.downgrade(), mut host)
	page_fill(mut page, mut host)
	host.settings = page_owner()
	page.save_skill(mut host, mut worktrees)
	assert host.save_scopes == ['local']
	host.texts[page.url_editor.id()] = 'https://github.com/o/r/blob/main/SKILL.md'.to_owned()
	page.schedule_url_import(mut host)
	before := C.runtime_test_cancelled()
	drop_owned(page)
	assert C.runtime_test_cancelled() >= before + 2
	mut markdown := host.markdown.pop()
	assert !markdown.poll(mut host)
	assert markdown.poll(mut host) && host.set_languages == 0
}

fn test_clipboard_filter_optional_subpage_and_toggle() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	mut page := new_skill_creator_page(host.settings.downgrade(), mut host)
	assert skill_url_from_clipboard(mut host, mut imports) == none
	host.clipboard = '\u2003https://github.com/o/r/blob/main/SKILL.md\u00a0'.to_owned()
	assert skill_url_from_clipboard(mut host, mut imports) or { '' } == 'https://github.com/o/r/blob/main/SKILL.md'
	window := host.settings.clone()
	assert render_skill_creator_page(&window, mut host).kind == .empty
	host.creator_visible = true
	element := render_skill_creator_page(&window, mut host)
	assert element.kind == .entity && element.entities[0].id() == host.entity.id()
	page.toggle_disable_model_invocation(mut host)
	assert page.disable_model_invocation
}

fn test_deferred_callbacks_keep_editors_but_only_weak_page_identity() {
	C.runtime_test_reset()
	mut host := page_fixture()
	mut imports := page_fixture()
	mut worktrees := page_fixture()
	mut page := new_skill_creator_page(host.settings.downgrade(), mut host)
	weak_name := page.name_editor.downgrade()
	page.apply_imported_skill(ImportedSkill{ name: 'name', description: 'description', body: 'body' }, mut host)
	drop_owned(page)
	host.entity = page_owner()
	action := host.deferred.pop()
	action.run(mut host)
	assert host.log.contains('page closed')
	mut retained := weak_name.upgrade() or { panic('deferred editor must remain alive') }
	retained.drop()
	drop_owned(action)
	assert weak_name.upgrade() == none
}

fn test_final_page_native_allocation_balance() {
	C.runtime_test_reset()
	assert C.runtime_test_live() == 0
}
