// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module mentioncrease

import sync.arc

fn release_test(_ u64) {}
struct TestHost {
mut:
	calls []string
	local bool = true
	exists bool = true
	builtin []string
	slug []string = ['my-skill']
	read_fails bool
	panel ?u64 = 2
	thread_id ?u64
	entry ?u64 = 9
}
fn (mut h TestHost) open_abs_path_at_point(_ u64, path string, point ?Point) ! {
	if p := point { h.calls << 'point:${path}:${p.row}:${p.column}' } else { h.calls << 'point:${path}:none' }
}
fn (mut h TestHost) open_abs_path(_ u64, path string, focus bool) ! { h.calls << 'open:${path}:${focus}' }
fn (mut h TestHost) open_url(url string) ! { h.calls << 'url:${url}' }
fn (mut h TestHost) show_toast(_ u64, toast Toast) ! { assert toast.autohide; h.calls << 'toast:${toast.text}' }
fn (mut h TestHost) slugify_skill_name(_ &string) !OptionalText { return OptionalText{values: h.slug.clone()} }
fn (mut h TestHost) global_skills_dir() !string { return '/local/skills' }
fn (mut h TestHost) project_is_local(_ u64) !bool { return h.local }
fn (mut h TestHost) local_file_exists(path &string) !bool { h.calls << 'exists:${*path}'; return h.exists }
fn (mut h TestHost) load_local_file(path &string) !string { h.calls << 'read:${*path}'; if h.read_fails { return error('not readable') }; return '# Local skill' }
fn (mut h TestHost) builtin_skill_content(_ &string) !OptionalText { return OptionalText{values: h.builtin.clone()} }
fn (mut h TestHost) create_local_buffer(content string) !BufferHandle { h.calls << 'buffer:${content}'; return BufferHandle{resource: resource(10, release_test)} }
fn (mut h TestHost) schedule_language(buffer BufferHandle, language string) ! { assert buffer.resource.get().id == 10; h.calls << 'language:${language}' }
fn (mut h TestHost) create_editor(buffer BufferHandle, read_only bool, title string) !EditorHandle { h.calls << 'editor:${read_only}:${title}'; return EditorHandle{resource: resource(11, release_test), buffer: buffer} }
fn (mut h TestHost) active_pane(_ u64) !u64 { return 12 }
fn (mut h TestHost) add_item(_ u64, pane u64, editor EditorHandle, focus bool, activate bool) ! { assert editor.buffer.resource.get().id == 10; h.calls << 'add:${pane}:${focus}:${activate}' }
fn (mut h TestHost) find_project_entry(_ u64, _ &string) !OptionalId { return OptionalId{value: h.entry} }
fn (mut h TestHost) reveal_entry(_ u64, entry u64) ! { h.calls << 'reveal:${entry}' }
fn (mut h TestHost) agent_panel(_ u64) !OptionalId { return OptionalId{value: h.panel} }
fn (mut h TestHost) thread_id_for_session(_ &string) !OptionalId { return OptionalId{value: h.thread_id} }
fn (mut h TestHost) load_native_thread(_ u64, thread_id u64, name string, focus bool, source string) ! { h.calls << 'native:${thread_id}:${name}:${focus}:${source}' }
fn (mut h TestHost) open_thread(_ u64, session string, name string) ! { h.calls << 'thread:${session}:${name}' }

fn test_render_consumes_builder_and_keeps_weak_workspace() {
	workspace := new_workspace(1, release_test)
	crease := new('mention', 'file.svg', 'a\tb').mention_uri([MentionUri{kind: .symbol, path: '/file', line_start: 4}])
		.workspace([workspace.downgrade()]).is_toggled(true).is_loading(true).tooltip('Symbol')
	rendered := crease.render(&ThemeSettings{agent_buffer_font_size: 14, buffer_font: 'Mono'}, 20)
	assert rendered.label == 'a␉b'
	assert rendered.button_height == 19
	assert rendered.loading && rendered.toggled
	assert rendered.opacity_min == f32(0.4)
	assert rendered.tooltip_text() or { '' } == 'Symbol'
	assert workspace.strong_count() == 1
	mut host := TestHost{}
	rendered.click(mut host) or { panic(err) }
	assert host.calls == ['point:/file:4:0']
	assert workspace.strong_count() == 1
}
fn expired_workspace() arc.Weak[WorkspaceIdentity] { owner := new_workspace(5, release_test); return owner.downgrade() }
fn test_uri_routing_and_dead_workspace() {
	mut host := TestHost{}
	dead := expired_workspace()
	open_mention_uri(MentionUri{kind: .fetch, url: 'https://example.test'}, &dead, mut host) or { panic(err) }
	assert host.calls.len == 0
	owner := new_workspace(1, release_test)
	weak := owner.downgrade()
	open_mention_uri(MentionUri{kind: .selection, path: '/x', has_path: true, line_start: 3, column: 7}, &weak, mut host) or { panic(err) }
	open_mention_uri(MentionUri{kind: .selection, has_path: false}, &weak, mut host) or { panic(err) }
	open_mention_uri(MentionUri{kind: .directory, path: '/x'}, &weak, mut host) or { panic(err) }
	open_mention_uri(MentionUri{kind: .fetch, url: 'https://example.test'}, &weak, mut host) or { panic(err) }
	assert host.calls == ['point:/x:3:7', 'reveal:9', 'url:https://example.test']
}
fn test_local_remote_and_builtin_skill_paths() {
	mut local := TestHost{}
	name := 'My Skill'
	open_migrated_rule(1, &name, mut local) or { panic(err) }
	assert local.calls == ['toast:Rules have been migrated to Skills.', 'exists:/local/skills/my-skill/SKILL.md', 'open:/local/skills/my-skill/SKILL.md:true']
	mut remote := TestHost{local: false}
	open_migrated_rule(1, &name, mut remote) or { panic(err) }
	assert remote.calls == ['toast:Rules have been migrated to Skills.', 'read:/local/skills/my-skill/SKILL.md',
		'buffer:# Local skill', 'language:Markdown', 'editor:true:my-skill', 'add:12:true:true']
	mut builtin := TestHost{builtin: ['# Embedded']}
	path := '/builtin/demo/SKILL.md'
	open_skill_file(1, &path, mut builtin) or { panic(err) }
	assert builtin.calls == ['buffer:# Embedded', 'language:Markdown', 'editor:true:demo', 'add:12:true:true']
	bare_path := 'SKILL.md'
	root_path := '/SKILL.md'
	assert skill_content_buffer_title(&bare_path) == 'skill'
	assert skill_content_buffer_title(&root_path) == 'skill'
	for unusual_path in ['/skills/demo//SKILL.md', '/skills/demo/./SKILL.md'] {
		assert skill_content_buffer_title(&unusual_path) == 'demo'
	}
	parent_path := '/skills/demo/../SKILL.md'
	assert skill_content_buffer_title(&parent_path) == 'skill'
	mut unreadable := TestHost{local: false, read_fails: true}
	open_migrated_rule(1, &name, mut unreadable) or { panic(err) }
	assert unreadable.calls.len == 2
}
fn test_native_and_fallback_thread_routes() {
	session := 'session'
	name := 'Thread'
	mut host := TestHost{thread_id: 8}
	open_thread(1, &session, &name, mut host) or { panic(err) }
	assert host.calls == ['native:8:Thread:true:AgentPanel']
	host.thread_id = none
	open_thread(1, &session, &name, mut host) or { panic(err) }
	assert host.calls[1] == 'thread:session:Thread'
	host.panel = none
	open_thread(1, &session, &name, mut host) or { panic(err) }
	assert host.calls.len == 2
}
fn preview(captures &[]string, mut _ Ui2Host) !ViewHandle {
	assert *captures == ['image']
	return ViewHandle{resource: resource(99, release_test)}
}
fn test_image_preview_takes_precedence_over_text_tooltip() {
	rendered := new('id', 'image.svg', 'image').tooltip('text').image_preview(ImagePreviewBuilder{captures: ['image'], build: preview})
		.render(&ThemeSettings{}, 18)
	assert rendered.tooltip_text() == none
	mut host := TestHost{}
	result := rendered.image_tooltip(mut host) or { panic(err) }
	assert result.views.len == 1
	assert result.views[0].resource.get().id == 99
}
