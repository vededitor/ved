// SPDX-License-Identifier: GPL-3.0-or-later
module editorsplit

// One toolbar implementation is shared by project, branch and solo diff views.
pub struct DiffStyleControls {
	owner NativeHandle
}

pub fn new_diff_style_controls(editor &SplittableEditor) !DiffStyleControls {
 owner := editor.owner.upgrade() or { return error('split entity has been released') }
 return DiffStyleControls{owner: owner}
}

pub fn (controls &DiffStyleControls) set_diff_view_style(style DiffViewStyle, mut editor SplittableEditor) ! {
	if controls.owner.id != editor.owner.id { return error('diff controls belong to another editor') }
	editor.host.command(&controls.owner, HostCall{kind: .persist_diff_style, style: style})!
	if editor.diff_view_style() != style { editor.toggle_split()! }
}

pub fn (controls &DiffStyleControls) click_split(secondary_modifier bool, mut editor SplittableEditor) ! {
	if controls.owner.id != editor.owner.id { return error('diff controls belong to another editor') }
	if secondary_modifier { editor.host.command(&controls.owner, HostCall{kind: .open_minimum_split_width, settings_path: 'minimum_split_diff_width'})! }
	else { controls.set_diff_view_style(.split, mut editor)! }
}

pub fn (controls DiffStyleControls) render(editor &SplittableEditor, minimum_columns u32) !UiElement {
	if controls.owner.id != editor.owner.id { return error('diff controls belong to another editor') }
	is_split_set := editor.diff_view_style() == .split
	pending := is_split_set && !editor.is_split()
	message := if pending { 'Split when wider than ${minimum_columns} columns' } else { 'Split' }
	return UiElement{kind: .container, layout: .horizontal_flex, gap: 1, children: [
		UiElement{kind: .icon_button, id: 'diff-style-unified', icon: 'DiffUnified', small_icon: true, selected: editor.diff_view_style() == .unified, action: .unified, target: controls.owner.clone(), children: [UiElement{kind: .tooltip, text: 'Unified'}]},
		UiElement{kind: .icon_button, id: 'diff-style-split', icon: if pending { 'DiffSplitAuto' } else { 'DiffSplit' }, small_icon: true, selected: is_split_set, action: .split, secondary_action: .open_minimum_split_width, target: controls.owner.clone(), children: [
			UiElement{kind: .tooltip, layout: .vertical_flex, children: [UiElement{kind: .text, text: message}, UiElement{kind: .container, layout: .horizontal_flex, gap: 0.5, muted: true, small_text: true, children: [UiElement{kind: .modifiers, text: 'secondary', small_text: true}, UiElement{kind: .text, text: 'click to change min width'}]}]}
		]}
	]}
}

pub fn (editor &SplittableEditor) render() !SplitRender {
	inner := if editor.is_split() {
		info := editor.host.editor_info(&editor.rhs)!
		owner := editor.owner.upgrade() or { return error('split entity has been released') }
		UiElement{kind: .split_view, target: owner, style: info.style, resources: [editor.split_state.clone()]}
	} else { UiElement{kind: .native_editor, target: editor.rhs.clone()} }
	return SplitRender{
		owner: editor.owner.clone()
		last_width: editor.last_width
		element: UiElement{ kind: .container, id: 'splittable-editor', full_size: true, action: .toggle_soft_wrap, capture_action: true,
			actions: [.toggle_split, .activate_left, .activate_right, .toggle_breakpoint, .enable_breakpoint, .disable_breakpoint, .edit_log_breakpoint, .inline_assist],
			children: [inner, UiElement{kind: .canvas, absolute: true, full_size: true}]
		}
	}
}

pub fn (render &SplitRender) bounds_changed(width f32, host &Host) ! {
	if render.last_width == ?f32(width) { return }
	mut owner := render.owner.upgrade() or { return }
	defer { owner.drop() }
	host.command(&owner, HostCall{kind: .defer_width, width: DeferredWidth{owner: render.owner.clone(), width: width}})!
}

pub fn (mut editor SplittableEditor) complete_deferred_width(change &DeferredWidth, metrics WidthMetrics) ! {
	mut owner := change.owner.upgrade() or { return }
	defer { owner.drop() }
	if owner.id != editor.owner.id { return error('width update belongs to another editor') }
	editor.width_changed(change.width, metrics)!
}
