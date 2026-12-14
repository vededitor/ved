// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module svgpreviewview

import sync.arc

__global released_resources []u64
fn release_test(id u64) { released_resources << id }
struct RenderRequest { content string generation u64 scale f32 }
struct TestHost {
mut:
	next u64 = 1000
	notifications int
	requests []RenderRequest
	images_dropped []u64
	active []MultiBuffer
	items []PreviewItem
	actions []Action
	log []string
	added []SvgPreviewView
}
fn (mut h TestHost) lease() arc.Arc[Resource] { h.next++; return resource(h.next, release_test) }
fn (mut h TestHost) create_focus() !arc.Arc[Resource] { return h.lease() }
fn (mut h TestHost) subscribe_workspace(_ u64) !arc.Arc[Resource] { h.log << 'workspace_subscription'; return h.lease() }
fn (mut h TestHost) subscribe_buffer(buffer u64) !arc.Arc[Resource] { h.log << 'buffer_subscription:${buffer}'; return h.lease() }
fn (mut h TestHost) buffer_snapshot(buffer &Buffer) !string { return '<svg id="${buffer.owner.get().id}"/>' }
fn (mut h TestHost) start_render(content string, scale f32, generation u64) !arc.Arc[Resource] {
	h.requests << RenderRequest{content: content, scale: scale, generation: generation}
	return h.lease()
}
fn (mut h TestHost) drop_image(image Image) ! { drop_test_image(mut h, image) }
fn drop_test_image(mut h TestHost, image Image) { h.images_dropped << image.owner.get().id }
fn (mut h TestHost) notify() { h.notifications++ }
fn (mut h TestHost) open_buffer(_ ProjectPath) !Buffer { if h.active.len == 0 { return error('no buffer') }; return h.active[0].buffers[0].clone() }
fn (mut h TestHost) active_pane(_ u64) !u64 { return 4 }
fn (mut h TestHost) pane_items(_ u64) ![]PreviewItem { return h.items.clone() }
fn (mut h TestHost) active_buffer(_ u64) ![]MultiBuffer { return h.active.clone() }
fn (mut h TestHost) item_for_action(_ u64) !ActionItem { return ActionItem{buffers: h.active.clone(), pane: 4} }
fn (mut h TestHost) adjacent_pane(_ u64, _ u64) !u64 { return 5 }
fn (mut h TestHost) activate_item(pane u64, index int, focus bool, activate bool) ! { h.log << 'activate:${pane}:${index}:${focus}:${activate}' }
fn (mut h TestHost) add_preview(pane u64, view SvgPreviewView, focus bool, activate bool) ! {
	h.log << 'add:${pane}:${focus}:${activate}'
	h.added << view
}
fn (mut h TestHost) register_action(_ u64, action Action) ! { h.actions << action }
fn (mut h TestHost) file_icon(_ &string) !TextOption { return TextOption{} }
fn buffer(id u64, file_name string) Buffer {
	return Buffer{owner: resource(id, release_test), has_file: true, path: '/project/${file_name}', file_name: file_name}
}
// The render description owns the resources it presents. Consume it in a named
// scope so the test checks the same lifetime as the UI2 renderer's frame.
fn rendered_text(view &SvgPreviewView) string {
	frame := view.render()
	return frame.text.clone()
}
fn rendered_image_count(view &SvgPreviewView) int {
	frame := view.render()
	return frame.images.len
}

fn test_path_detection_and_singleton_selection() {
	for path in ['/a/test.svg', 'test.SVG', '/a.b/test.SvG', 'icon.svg/', 'icon.svg/.', '/a//icon.svg/./'] { assert is_svg_path(&path) }
	for path in ['test.svgz', '.svg', '/test.svg/file', 'svg', 'file.svg.', 'icon.svg/..'] { assert !is_svg_path(&path) }
	one := MultiBuffer{buffers: [buffer(1, 'file.svg')]}
	assert is_svg_file(&one)
	many := MultiBuffer{buffers: [buffer(2, 'file.svg'), buffer(3, 'file.svg')]}
	assert !is_svg_file(&many)
	items := [PreviewItem{index: 6, buffer_id: 1}]
	assert find_existing_preview_item_idx(&items, &one) or { -1 } == 6
	assert find_existing_preview_item_idx(&items, &many) == none
}

fn test_refresh_replacement_stale_results_and_render_states() {
	released_resources = []u64{}
	workspace := workspace_identity(20, release_test)
	weak_workspace := workspace.downgrade()
	active := MultiBuffer{buffers: [buffer(1, 'test.svg')]}
	mut host := TestHost{}
	mut view := new(.default_mode, &active, &weak_workspace, mut host) or { panic(err) }
	assert rendered_text(&view) == 'No SVG file selected'
	assert host.requests[0].content == '<svg id="1"/>'
	assert host.requests[0].scale == 1.0
	old_task := view.refresh[0].downgrade()
	view.buffer_event(.edited, mut host) or { panic(err) }
	assert old_task.upgrade() == none
	assert view.render_generation() == 2
	late := resource(50, release_test)
	late_weak := late.downgrade()
	assert !view.complete_render(1, image_result(Image{owner: late}), mut host)
	assert late_weak.upgrade() == none
	image_owner := resource(51, release_test)
	image_weak := image_owner.downgrade()
	assert view.complete_render(2, image_result(Image{owner: image_owner, width: 10, height: 20}), mut host)
	assert rendered_image_count(&view) == 1
	assert view.tab_content_text() == 'Preview test.svg'
	assert view.tab_icon(mut host) or { panic(err) } == 'Image'
	assert view.complete_render(2, error_result('bad SVG'), mut host)
	assert host.images_dropped == [u64(51)]
	assert image_weak.upgrade() == none
	assert rendered_text(&view) == 'bad SVG'
}

fn test_follow_changes_buffer_only_for_different_svg() {
	workspace := workspace_identity(20, release_test)
	weak := workspace.downgrade()
	active := MultiBuffer{buffers: [buffer(1, 'first.svg')]}
	mut host := TestHost{}
	mut view := new(.follow, &active, &weak, mut host) or { panic(err) }
	assert host.log[0] == 'workspace_subscription'
	view.active_item_changed(&[active.clone()], mut host) or { panic(err) }
	assert host.requests.len == 1
	view.active_item_changed(&[MultiBuffer{buffers: [buffer(2, 'second.svg')]}], mut host) or { panic(err) }
	assert host.requests.len == 2
	assert view.tab_content_text() == 'Preview second.svg'
	view.active_item_changed(&[]MultiBuffer{}, mut host) or { panic(err) }
	assert rendered_text(&view) == 'No SVG file selected'
	assert view.tab_content_text() == 'Preview second.svg'
	assert workspace.strong_count() == 1
}

fn test_open_actions_reuse_panes_and_follow_registration() {
	workspace := workspace_identity(20, release_test)
	weak := workspace.downgrade()
	mut host := TestHost{active: [MultiBuffer{buffers: [buffer(1, 'test.svg')]}], items: [PreviewItem{index: 7, buffer_id: 1}]}
	register(20, mut host) or { panic(err) }
	assert host.actions == [Action.open_preview, .open_preview_to_the_side, .open_following_preview]
	handle_action(.open_preview, &weak, mut host) or { panic(err) }
	assert host.log[0] == 'activate:4:7:true:true'
	host.items = []
	handle_action(.open_preview_to_the_side, &weak, mut host) or { panic(err) }
	assert 'add:5:false:false' in host.log
	handle_action(.open_following_preview, &weak, mut host) or { panic(err) }
	assert host.added.len == 2
	assert host.added[1].workspace_subscription.len == 1
	assert workspace.strong_count() == 1
	open_for_project_path(ProjectPath{worktree_id: 1, path: 'test.svg'}, &weak, mut host) or { panic(err) }
	assert host.added.len == 3
}

fn closed_view_resources() []arc.Weak[Resource] {
	workspace := workspace_identity(20, release_test)
	weak := workspace.downgrade()
	active := MultiBuffer{buffers: [buffer(1, 'file.svg')]}
	mut host := TestHost{}
	view := new(.follow, &active, &weak, mut host) or { panic(err) }
	return [view.focus.downgrade(), view.refresh[0].downgrade(), view.buffer_subscription[0].downgrade(), view.workspace_subscription[0].downgrade(), view.buffer[0].owner.downgrade()]
}
fn test_automatic_scope_cleanup_releases_all_leases() {
	weak := closed_view_resources()
	for resource in weak { assert resource.upgrade() == none }
}
