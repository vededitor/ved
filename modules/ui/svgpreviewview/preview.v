// SPDX-License-Identifier: GPL-3.0-or-later
// crates/svg_preview/src/svg_preview_view.rs at 1ee5d079, rank 837.
module svgpreviewview

import os
import sync.arc

pub struct Resource implements Drop { pub: id u64 release fn (u64) @[required] }
pub fn (mut value Resource) drop() { value.release(value.id) }
pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] { return arc.new(Resource{id: id, release: release}) }
pub struct WorkspaceIdentity implements Drop { pub: id u64 release fn (u64) @[required] }
pub fn (mut value WorkspaceIdentity) drop() { value.release(value.id) }
pub fn workspace_identity(id u64, release fn (u64)) arc.Arc[WorkspaceIdentity] { return arc.new(WorkspaceIdentity{id: id, release: release}) }
pub struct Buffer implements IClone {
pub:
	owner arc.Arc[Resource]
	has_file bool
	file_name string
	path string
}
pub struct MultiBuffer implements IClone { pub: buffers []Buffer }
pub struct Image implements IClone { pub: owner arc.Arc[Resource] width u32 height u32 }
pub struct SvgResult { pub: images []Image failure []string }
pub fn image_result(image Image) SvgResult { return SvgResult{images: [image]} }
pub fn error_result(message string) SvgResult { return SvgResult{failure: [message]} }
pub enum SvgPreviewMode {
	// The preview will always show the contents of the provided editor.
	default_mode
	// The preview will "follow" the last active editor of an SVG file.
	follow
}
pub enum BufferEvent { edited saved other }
pub enum Action { open_preview open_preview_to_the_side open_following_preview }
pub struct ProjectPath { pub: worktree_id u64 path string }
pub struct PreviewItem { pub: index int buffer_id ?u64 }
pub struct ActionItem { pub: buffers []MultiBuffer pane ?u64 }
pub struct TextOption { pub: values []string }

// Native UI2 contexts implement this boundary. start_render schedules work and
// returns its cancellation owner; completion must call complete_render with the
// generation supplied here. None of these methods imports or constructs GPUI.
pub interface Ui2Host {
mut:
	create_focus() !arc.Arc[Resource]
	subscribe_workspace(workspace u64) !arc.Arc[Resource]
	subscribe_buffer(buffer u64) !arc.Arc[Resource]
	buffer_snapshot(buffer &Buffer) !string
	start_render(content string, scale f32, generation u64) !arc.Arc[Resource]
	drop_image(image Image) !
	notify()
	open_buffer(path ProjectPath) !Buffer
	active_pane(workspace u64) !u64
	pane_items(pane u64) ![]PreviewItem
	active_buffer(workspace u64) ![]MultiBuffer
	item_for_action(workspace u64) !ActionItem
	adjacent_pane(workspace u64, pane u64) !u64
	activate_item(pane u64, index int, focus bool, activate bool) !
	add_preview(pane u64, view SvgPreviewView, focus bool, activate bool) !
	register_action(workspace u64, action Action) !
	file_icon(path &string) !TextOption
}

pub struct SvgPreviewView {
	focus arc.Arc[Resource]
mut:
	buffer []Buffer
	current []SvgResult
	refresh []arc.Arc[Resource]
	buffer_subscription []arc.Arc[Resource]
	workspace_subscription []arc.Arc[Resource]
	generation u64
}

pub fn new(mode SvgPreviewMode, active &MultiBuffer, workspace &arc.Weak[WorkspaceIdentity], mut host Ui2Host) !SvgPreviewView {
	mut workspace_subscription := []arc.Arc[Resource]{}
	if mode == .follow {
		if mut owner := workspace.upgrade() {
			defer { owner.drop() }
			workspace_subscription << subscribe_to_workspace(&owner, mut host)!
		}
	}
	mut buffer := []Buffer{}
	mut buffer_subscription := []arc.Arc[Resource]{}
	if active.buffers.len == 1 {
		buffer << active.buffers[0].clone()
		buffer_subscription << create_buffer_subscription(&active.buffers[0], mut host)!
	}
	mut view := SvgPreviewView{focus: host.create_focus()!, buffer: buffer,
		buffer_subscription: buffer_subscription, workspace_subscription: workspace_subscription}
	view.render_image(mut host)!
	return view
}

pub fn subscribe_to_workspace(workspace &arc.Arc[WorkspaceIdentity], mut host Ui2Host) !arc.Arc[Resource] {
	return host.subscribe_workspace(workspace.get().id)!
}

pub fn (mut view SvgPreviewView) active_item_changed(active &[]MultiBuffer, mut host Ui2Host) ! {
	active_item_changed_impl(mut view, active, mut host)!
}
fn active_item_changed_impl(mut view SvgPreviewView, active &[]MultiBuffer, mut host Ui2Host) ! {
	if active.len > 0 {
		candidate := active[0].clone()
		if is_svg_file(&candidate) {
			buffer := candidate.buffers[0].clone()
			if view.buffer.len == 0 || view.buffer[0].owner.get().id != buffer.owner.get().id {
				view.buffer_subscription = [create_buffer_subscription(&buffer, mut host)!]
				view.buffer = [buffer]
				view.render_image(mut host)!
				host.notify()
			}
			return
		}
	}
	view.set_current([], mut host)
}

pub fn (mut view SvgPreviewView) render_image(mut host Ui2Host) ! {
	if view.buffer.len == 0 { return }
	content := host.buffer_snapshot(&view.buffer[0])!
	view.generation++
	view.refresh = [host.start_render(content, 1.0, view.generation)!]
}
pub fn (view &SvgPreviewView) render_generation() u64 { return view.generation }
pub fn (mut view SvgPreviewView) complete_render(generation u64, result SvgResult, mut host Ui2Host) bool {
	return complete_render_impl(mut view, generation, result, mut host)
}
fn complete_render_impl(mut view SvgPreviewView, generation u64, result SvgResult, mut host Ui2Host) bool {
	if generation != view.generation { return false }
	view.set_current([result], mut host)
	return true
}
pub fn (mut view SvgPreviewView) buffer_event(event BufferEvent, mut host Ui2Host) ! {
	if event in [.edited, .saved] { view.render_image(mut host)! }
}

pub fn open_for_project_path(path ProjectPath, workspace &arc.Weak[WorkspaceIdentity], mut host Ui2Host) ! {
	// open_buffer represents the completed async project operation. Its error is
	// returned to the UI2 task owner for the source workspace-error notification.
	buffer := host.open_buffer(path)!
	mut owner := workspace.upgrade() or { return }
	defer { owner.drop() }
	pane := host.active_pane(owner.get().id)!
	open_preview_in_pane(workspace, MultiBuffer{buffers: [buffer]}, pane, mut host)!
}

pub fn (mut view SvgPreviewView) set_current(current []SvgResult, mut host Ui2Host) {
	set_current_impl(mut view, current, mut host)
}
fn set_current_impl(mut view SvgPreviewView, current []SvgResult, mut host Ui2Host) {
	assert current.len <= 1
	if current.len > 0 { assert current[0].images.len + current[0].failure.len == 1 }
	mut old := []SvgResult{}
	for view.current.len > 0 { old << view.current.pop() }
	view.current = current
	if old.len > 0 {
		mut result := old.pop()
		if result.images.len > 0 { host.drop_image(result.images.pop()) or {} }
	}
	host.notify()
}

pub fn find_existing_preview_item_idx(items &[]PreviewItem, buffer &MultiBuffer) ?int {
	if buffer.buffers.len != 1 { return none }
	id := buffer.buffers[0].owner.get().id
	for item in items { if other := item.buffer_id { if other == id { return item.index } } }
	return none
}
pub fn resolve_active_item_as_svg_buffer(workspace u64, mut host Ui2Host) ![]MultiBuffer {
	active := host.active_buffer(workspace)!
	if active.len > 0 && is_svg_file(&active[0]) { return [active[0].clone()] }
	return []
}
pub fn create_svg_view(mode SvgPreviewMode, workspace &arc.Weak[WorkspaceIdentity], buffer MultiBuffer, mut host Ui2Host) !SvgPreviewView {
	return new(mode, &buffer, workspace, mut host)!
}
pub fn create_buffer_subscription(buffer &Buffer, mut host Ui2Host) !arc.Arc[Resource] {
	return host.subscribe_buffer(buffer.owner.get().id)!
}
pub fn is_svg_path(path &string) bool {
	name := source_file_name(path)
	dot := name.last_index('.') or { return false }
	return dot > 0 && name[dot + 1..].to_lower() == 'svg'
}
// Rust Path components ignore redundant separators and current-directory
// components, but a final parent-directory component has no file name.
fn source_file_name(path &string) string {
	mut native := path.clone()
	$if windows {
		prefix := os.volume_name(native)
		native = native[prefix.len..].replace('\\', '/')
	}
	parts := native.split('/')
	for index := parts.len - 1; index >= 0; index-- {
		part := parts[index]
		if part == '' || part == '.' { continue }
		return if part == '..' { ''.to_owned() } else { part.clone() }
	}
	return ''
}
pub fn is_svg_file(buffer &MultiBuffer) bool {
	return buffer.buffers.len == 1 && buffer.buffers[0].has_file && is_svg_path(&buffer.buffers[0].file_name)
}
pub fn open_preview_in_pane(workspace &arc.Weak[WorkspaceIdentity], buffer MultiBuffer, pane u64, mut host Ui2Host) ! {
	activate_or_add_preview(workspace, buffer, pane, true, mut host)!
}
pub fn open_preview_to_the_side_of_pane(workspace &arc.Weak[WorkspaceIdentity], buffer MultiBuffer, origin_pane u64, mut host Ui2Host) ! {
	mut owner := workspace.upgrade() or { return }
	defer { owner.drop() }
	pane := host.adjacent_pane(owner.get().id, origin_pane)!
	activate_or_add_preview(workspace, buffer, pane, false, mut host)!
}
pub fn activate_or_add_preview(workspace &arc.Weak[WorkspaceIdentity], buffer MultiBuffer, pane u64, focus bool, mut host Ui2Host) ! {
	items := host.pane_items(pane)!
	if index := find_existing_preview_item_idx(&items, &buffer) {
		host.activate_item(pane, index, focus, focus)!
	} else {
		view := create_svg_view(.default_mode, workspace, buffer, mut host)!
		host.add_preview(pane, view, focus, focus)!
	}
	host.notify()
}
pub fn register(workspace u64, mut host Ui2Host) ! {
	for action in [Action.open_preview, .open_preview_to_the_side, .open_following_preview] { host.register_action(workspace, action)! }
}
pub fn handle_action(action Action, workspace &arc.Weak[WorkspaceIdentity], mut host Ui2Host) ! {
	mut owner := workspace.upgrade() or { return }
	defer { owner.drop() }
	id := owner.get().id
	match action {
		.open_preview {
			item := host.item_for_action(id)!
			if item.buffers.len > 0 && is_svg_file(&item.buffers[0]) {
				if pane := item.pane { open_preview_in_pane(workspace, item.buffers[0].clone(), pane, mut host)! }
			}
		}
		.open_preview_to_the_side {
			active := resolve_active_item_as_svg_buffer(id, mut host)!
			if active.len > 0 { open_preview_to_the_side_of_pane(workspace, active[0].clone(), host.active_pane(id)!, mut host)! }
		}
		.open_following_preview {
			active := resolve_active_item_as_svg_buffer(id, mut host)!
			if active.len > 0 {
				view := create_svg_view(.follow, workspace, active[0].clone(), mut host)!
				host.add_preview(host.active_pane(id)!, view, true, true)!
				host.notify()
			}
		}
	}
}

pub struct RenderedPreview {
pub:
	id string = 'SvgPreview'
	key_context string = 'SvgPreview'
	focus arc.Arc[Resource]
	size_full bool = true
	background string = 'editor_background'
	justify_center bool = true
	items_center bool = true
	image_max_width_full bool = true
	image_max_height_full bool = true
	images []Image
	text string
	padding_rems f32 = 1
	fallback_icon string = 'Warning'
	fallback_text string = 'Failed to load SVG image'
	fallback_gap_rems f32 = 0.5
}
pub fn (view &SvgPreviewView) render() RenderedPreview {
	mut text := 'No SVG file selected'.to_owned()
	mut images := []Image{}
	if view.current.len > 0 {
		if view.current[0].images.len > 0 { images << view.current[0].images[0].clone(); text = ''.to_owned() }
		else { text = view.current[0].failure[0].clone() }
	}
	return RenderedPreview{focus: view.focus.clone(), images: images, text: text}
}
pub fn (view &SvgPreviewView) focus_handle() arc.Arc[Resource] { return view.focus.clone() }
pub fn (view &SvgPreviewView) tab_icon(mut host Ui2Host) !string {
	if view.buffer.len > 0 && view.buffer[0].has_file {
		icon := host.file_icon(&view.buffer[0].path)!
		if icon.values.len > 0 { return icon.values[0].clone() }
	}
	return 'Image'
}
pub fn (view &SvgPreviewView) tab_content_text() string {
	if view.buffer.len > 0 && view.buffer[0].has_file { return 'Preview ${view.buffer[0].file_name}' }
	return 'SVG Preview'
}
pub fn (view &SvgPreviewView) telemetry_event_text() ?string { return 'svg preview: open' }
pub fn (view &SvgPreviewView) to_item_events() []string { return [] }
