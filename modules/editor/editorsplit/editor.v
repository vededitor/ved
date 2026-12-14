// SPDX-License-Identifier: GPL-3.0-or-later
module editorsplit

import modules.text.multibuffer

struct LhsEditor implements Owned, Drop {
mut:
	multibuffer NativeHandle
	editor NativeHandle
	was_last_focused bool
	subscriptions []NativeHandle
	disposed bool
}

@[markused]
fn (mut lhs LhsEditor) drop() {
	if lhs.disposed { return }
	lhs.disposed = true
	for index in 0 .. lhs.subscriptions.len { lhs.subscriptions[index].drop() }
	// Native fields have already been destroyed; release their array storage.
	unsafe { lhs.subscriptions.free() }
	lhs.editor.drop()
	lhs.multibuffer.drop()
}

pub struct SplittableEditor implements Owned, Drop {
	host Host
mut:
	owner WeakHandle
	rhs_multibuffer NativeHandle
	rhs NativeHandle
	// A private zero-or-one array represents Option<LhsEditor>. Its populated
	// element can be borrowed directly without moving an owning Option payload.
	lhs []LhsEditor
	workspace WeakHandle
	split_state NativeHandle
	searched_side ?SplitSide
	// The preferred diff style is independent of the currently realized layout.
	preferred_style DiffViewStyle
	// Width below the threshold suppresses splitting for either preference.
	too_narrow_for_split bool
	last_width ?f32
	subscriptions []NativeHandle
	released bool
	disposed bool
}

// The named-lifetime view keeps the owning editor in the borrow graph. It
// exposes native operations without returning an untracked raw field pointer.
pub struct EditorRef['a] {
	owner &'a SplittableEditor
	side SplitSide
	present bool = true
}

fn (view &EditorRef['a]) native['a]() &'a NativeHandle {
	assert view.present, 'no editor exists for this borrowed view'
	if view.side == .left { return &view.owner.lhs[0].editor }
	return &view.owner.rhs
}

pub fn (view &EditorRef['a]) is_some['a]() bool { return view.present }
pub fn (view &EditorRef['a]) id['a]() u64 { return view.native().id }
pub fn (view &EditorRef['a]) strong_count['a]() u64 { return view.native().strong_count() }
pub fn (view &EditorRef['a]) retain['a]() NativeHandle { return view.native().clone() }
pub fn (view &EditorRef['a]) downgrade['a]() WeakHandle { return view.native().downgrade() }
pub fn (view &EditorRef['a]) invoke['a](host &Host, request HostCall) !HostReply { return host.invoke_editor(view.native(), request) }

pub fn (editor &'a SplittableEditor) rhs_editor['a]() EditorRef['a] { return EditorRef['a]{owner: editor, side: .right} }

pub fn (editor &'a SplittableEditor) lhs_editor['a]() EditorRef['a] {
	return EditorRef['a]{owner: editor, side: .left, present: editor.lhs.len > 0}
}

pub fn (editor &SplittableEditor) update_editors(update fn (&NativeHandle, &Host) !) ! {
	if editor.lhs.len > 0 { update(&editor.lhs[0].editor, &editor.host)! }
	update(&editor.rhs, &editor.host)!
}

pub fn (editor &SplittableEditor) diff_view_style() DiffViewStyle { return editor.preferred_style }
pub fn (editor &SplittableEditor) is_split() bool { return editor.lhs.len > 0 }

pub fn (editor &SplittableEditor) set_diff_hunk_renderer(renderer ?NativeHandle) ! {
	mut related := []NativeHandle{}
	if value := renderer { related << value }
	editor.host.command(&editor.rhs, HostCall{kind: .set_renderer, related: related})!
}

pub fn (editor &SplittableEditor) focused_side() SplitSide {
	return if editor.lhs.len > 0 && editor.lhs[0].was_last_focused { .left } else { .right }
}

pub fn (editor &'a SplittableEditor) focused_editor['a]() EditorRef['a] {
	return EditorRef['a]{owner: editor, side: editor.focused_side()}
}

fn (editor &SplittableEditor) focused_handle() &NativeHandle {
	if editor.lhs.len > 0 && editor.lhs[0].was_last_focused { return &editor.lhs[0].editor }
	return &editor.rhs
}

// The caller owns the native Entity registration and stores the returned state
// in that registration. State keeps only a weak self handle, so its destructor
// can run when the final external Entity owner is released.
pub fn new_splittable_editor(style DiffViewStyle, rhs_multibuffer NativeHandle, project &NativeHandle, workspace &NativeHandle, owner &NativeHandle, host Host) !SplittableEditor {
	assert rhs_multibuffer.kind == .multibuffer && owner.kind == .split_editor
	rhs := host.handle(&rhs_multibuffer, HostCall{kind: .create_editor, related: [project.clone()], editor_configuration: EditorConfiguration{ expand_all_diff_hunks: true, runnables: false, code_lens: false, inline_diagnostics: false, minimap: false, default_diff_renderer: true }})!
	mut subscriptions := []NativeHandle{}
	// Editor events retain the source's forwarding rule; only excerpt expansion
	// is handled locally. Search forwarding follows the selected side.
	for kind in [SubscriptionKind.rhs_editor_event, .rhs_search_event, .settings, .release] {
		subscriptions << host.handle(&rhs, HostCall{kind: .subscribe, subscription: kind, owner: owner.downgrade()})!
	}
	// Either editor can outlive its peer. Drop unshares scroll anchors before
	// releasing the split state needed to convert the other display map's anchor.
	host.command(owner, HostCall{kind: .defer_init, init: DeferredInit{owner: owner.downgrade(), workspace: workspace.downgrade(), rhs_editor: rhs.downgrade(), style: style}})!
	split_state := host.handle(owner, HostCall{kind: .create_split_state})!
	return SplittableEditor{ host: host, owner: owner.downgrade(), rhs_multibuffer: rhs_multibuffer, rhs: rhs, workspace: workspace.downgrade(), split_state: split_state, preferred_style: style, subscriptions: subscriptions }
}

pub fn (mut editor SplittableEditor) complete_deferred_init(init &DeferredInit) ! {
	mut owner := init.owner.upgrade() or { return }
	defer { owner.drop() }
	if owner.id != editor.owner.id { return error('deferred initialization belongs to another editor') }
	if mut workspace := init.workspace.upgrade() {
		defer { workspace.drop() }
		if mut rhs := init.rhs_editor.upgrade() {
			defer { rhs.drop() }
			editor.host.command(&rhs, HostCall{kind: .added_to_workspace, related: [workspace.clone()]})!
		}
	}
	if init.style == .split { editor.split()! }
}

pub fn (mut editor SplittableEditor) split() ! {
	if editor.is_split() { return }
	mut workspace := editor.workspace.upgrade() or { return }
	defer { workspace.drop() }
	project := editor.host.handle(&workspace, HostCall{kind: .workspace_project})!
	all_paths := editor.diff_paths()!
	rhs_snapshot := editor.host.snapshot(&editor.rhs_multibuffer)!
	if all_paths.len == 0 && rhs_snapshot.all_buffer_ids().len > 0 { return }
	lhs_buffer := editor.host.handle_weak(&editor.owner, HostCall{kind: .create_multibuffer, multibuffer_configuration: MultiBufferConfiguration{show_headers: rhs_snapshot.show_headers()}})!
	rhs_info := editor.host.editor_info(&editor.rhs)!
	lhs_editor := editor.host.handle(&lhs_buffer, HostCall{kind: .create_editor, related: [project.clone()], editor_configuration: EditorConfiguration{
		number_deleted_lines: true, delegate_expand_excerpts: true, lhs_diff_renderer: true,
		delegate_open_excerpts: true, vertical_scrollbar: false, lsp_data: false, runnables: false,
		diagnostics: false, minimap: false, mouse_wheel_zoom: rhs_info.mouse_wheel_zoom,
		rhs_action_target: editor.rhs.downgrade(), splittable_target: editor.owner.clone()
	}})!
	mut subscriptions := []NativeHandle{}
	for kind in [SubscriptionKind.lhs_editor_event, .lhs_search_event, .focus_left] {
		subscriptions << editor.host.handle(&lhs_editor, HostCall{kind: .subscribe, subscription: kind, owner: editor.owner.clone()})!
	}
	subscriptions << editor.host.handle(&editor.rhs, HostCall{kind: .subscribe, subscription: .focus_right, owner: editor.owner.clone()})!
	editor.host.command(&editor.rhs, HostCall{kind: .set_delegate_expand, boolean: true})!
	editor.host.command(&editor.rhs_multibuffer, HostCall{kind: .set_show_deleted_hunks, boolean: false})!
	editor.host.command(&editor.rhs_multibuffer, HostCall{kind: .set_extended_diff_range, boolean: true})!
	editor.lhs << LhsEditor{multibuffer: lhs_buffer, editor: lhs_editor, subscriptions: subscriptions}
	editor.sync_lhs_for_paths(all_paths)!
	editor.host.command(&editor.rhs, HostCall{kind: .set_companion, related: [editor.lhs[0].editor.clone()]})!
	editor.host.command(&editor.rhs, HostCall{kind: .inlay_hint_visibility_changed})!
	editor.host.command(&editor.lhs[0].editor, HostCall{kind: .share_scroll_anchor, related: [editor.rhs.clone()]})!
	editor.host.command(&editor.rhs, HostCall{kind: .install_selection_callback, owner: editor.owner.clone(), rhs: true})!
	editor.host.command(&editor.lhs[0].editor, HostCall{kind: .install_selection_callback, owner: editor.owner.clone(), rhs: false})!
	// Copy soft wrap from the right editor, the source of truth at split time.
	editor.host.command(&editor.lhs[0].editor, HostCall{kind: .set_soft_wrap, soft_wrap: rhs_info.soft_wrap_override})!
	editor.host.command(&editor.lhs[0].editor, HostCall{kind: .notify})!
	editor.host.command_weak(&editor.owner, HostCall{kind: .notify})!
}

pub fn (editor &SplittableEditor) diff_paths() ![]PathDiff {
	snapshot := editor.host.snapshot(&editor.rhs_multibuffer)!
	mut paths := []PathDiff{}
	for entry in snapshot.buffers_with_paths() {
		mut found := editor.host.lookup(&editor.rhs_multibuffer, HostCall{kind: .diff_for, buffer_id: entry.buffer_id})!
		if diff := found.take() { paths << PathDiff{path: entry.path.clone(), diff: diff} }
	}
	return paths
}

pub fn (editor &SplittableEditor) activate_pane_left() !Propagation {
	if editor.lhs.len > 0 && !editor.lhs[0].was_last_focused {
		editor.host.command(&editor.lhs[0].editor, HostCall{kind: .focus})!
		editor.host.command(&editor.lhs[0].editor, HostCall{kind: .request_autoscroll})!
		return .stop
	}
	return .propagate
}

pub fn (editor &SplittableEditor) activate_pane_right() !Propagation {
	if editor.lhs.len > 0 && editor.lhs[0].was_last_focused {
		editor.host.command(&editor.rhs, HostCall{kind: .focus})!
		editor.host.command(&editor.rhs, HostCall{kind: .request_autoscroll})!
		return .stop
	}
	return .propagate
}

pub fn (mut editor SplittableEditor) on_focus(side SplitSide) ! {
	if editor.lhs.len == 0 { return }
	wanted := side == .left
	if editor.lhs[0].was_last_focused != wanted {
		editor.lhs[0].was_last_focused = wanted
		editor.host.command_weak(&editor.owner, HostCall{kind: .notify})!
	}
}

pub fn (editor &SplittableEditor) sync_cursor_to_other_side(from_rhs bool, source_point multibuffer.Point) ! {
	if editor.lhs.len == 0 { return }
	source := if from_rhs { &editor.rhs } else { &editor.lhs[0].editor }
	target := if from_rhs { &editor.lhs[0].editor } else { &editor.rhs }
	display := editor.host.request(source, HostCall{kind: .point_to_display, point: source_point}, .point)!.point
	clipped := editor.host.request(target, HostCall{kind: .clip_display_point, point: display}, .point)!.point
	point := editor.host.request(target, HostCall{kind: .display_to_point, point: clipped}, .point)!.point
	editor.host.command(target, HostCall{kind: .set_suppress_selection, boolean: true})!
	editor.host.command(target, HostCall{kind: .select_ranges, ranges: [multibuffer.PointRange{start: point, end: point}]}) or {
		editor.host.command(target, HostCall{kind: .set_suppress_selection, boolean: false}) or {}
		return err
	}
	editor.host.command(target, HostCall{kind: .set_suppress_selection, boolean: false})!
}

pub fn (mut editor SplittableEditor) toggle_split() ! {
	match editor.preferred_style {
		.unified { editor.preferred_style = .split; if !editor.too_narrow_for_split { editor.split()! } }
		.split { editor.preferred_style = .unified; if editor.is_split() { editor.unsplit()! } }
	}
}

// Only breakpoint actions aimed at the read-only left editor are intercepted.
pub fn (editor &SplittableEditor) intercept_toggle_breakpoint() Propagation { return editor.breakpoint_propagation() }
pub fn (editor &SplittableEditor) intercept_enable_breakpoint() Propagation { return editor.breakpoint_propagation() }
pub fn (editor &SplittableEditor) intercept_disable_breakpoint() Propagation { return editor.breakpoint_propagation() }
pub fn (editor &SplittableEditor) intercept_edit_log_breakpoint() Propagation { return editor.breakpoint_propagation() }
fn (editor &SplittableEditor) breakpoint_propagation() Propagation { return if editor.focused_side() == .left { .stop } else { .propagate } }
pub fn (editor &SplittableEditor) intercept_inline_assist() Propagation { return if editor.is_split() { .stop } else { .propagate } }

pub fn (editor &SplittableEditor) toggle_soft_wrap() !Propagation {
	if editor.lhs.len == 0 { return .propagate }
	focused := editor.focused_handle()
	other := if editor.focused_side() == .left { &editor.rhs } else { &editor.lhs[0].editor }
	// Toggle the focused editor, then copy the actual resulting override.
	editor.host.command(focused, HostCall{kind: .toggle_soft_wrap})!
	soft_wrap := editor.host.editor_info(focused)!.soft_wrap_override
	editor.host.command(other, HostCall{kind: .set_soft_wrap, soft_wrap: soft_wrap})!
	editor.host.command(other, HostCall{kind: .notify})!
	return .stop
}

pub fn (mut editor SplittableEditor) unsplit() ! {
	if editor.lhs.len == 0 { return }
	mut lhs := editor.lhs.pop()
	defer { lhs.drop() }
	// Convert scroll anchors before clearing the companion display-map state.
	unshare_scroll_anchors(&lhs.editor, &editor.rhs, &editor.host)!
	editor.host.command(&lhs.editor, HostCall{kind: .remove_selection_callback})!
	editor.host.command(&editor.rhs, HostCall{kind: .remove_selection_callback})!
	editor.host.command(&editor.rhs, HostCall{kind: .set_delegate_expand, boolean: false})!
	editor.host.command(&editor.rhs_multibuffer, HostCall{kind: .set_show_deleted_hunks, boolean: true})!
	editor.host.command(&editor.rhs_multibuffer, HostCall{kind: .set_extended_diff_range, boolean: false})!
	editor.host.command(&editor.rhs, HostCall{kind: .clear_companion})!
	editor.host.command(&editor.rhs, HostCall{kind: .inlay_hint_visibility_changed})!
	editor.host.command_weak(&editor.owner, HostCall{kind: .notify})!
}

pub fn unshare_scroll_anchors(lhs &NativeHandle, rhs &NativeHandle, host &Host) ! {
	host.command(lhs, HostCall{kind: .unshare_scroll_anchor})!
	host.command(rhs, HostCall{kind: .normalize_scroll_anchor})!
}

pub fn (mut editor SplittableEditor) width_changed(width f32, metrics WidthMetrics) ! {
	editor.last_width = width
	em_advance := metrics.em_advance or { metrics.font_size_pixels }
	minimum := em_advance * metrics.minimum_columns
	editor.too_narrow_for_split = metrics.minimum_columns > 0 && width < minimum
	if editor.preferred_style == .split {
		if editor.too_narrow_for_split && editor.is_split() { editor.unsplit()! }
		else if !editor.too_narrow_for_split && !editor.is_split() { editor.split()! }
	}
}

pub fn (editor &SplittableEditor) is_too_narrow() bool { return editor.too_narrow_for_split }

pub fn (mut editor SplittableEditor) release() ! {
	if editor.released { return }
	editor.released = true
	if editor.lhs.len > 0 { unshare_scroll_anchors(&editor.lhs[0].editor, &editor.rhs, &editor.host)! }
}

@[markused]
fn (mut editor SplittableEditor) drop() {
	if editor.disposed { return }
	editor.disposed = true
	editor.release() or { editor.host.report_error(editor.host.context_id, err.msg()) }
	// A custom destructor releases its owned native fields explicitly. In
	// particular, both editors remain alive until scroll-anchor conversion ends.
	for index in 0 .. editor.lhs.len { editor.lhs[index].drop() }
	for index in 0 .. editor.subscriptions.len { editor.subscriptions[index].drop() }
	unsafe {
		editor.lhs.free()
		editor.subscriptions.free()
	}
	editor.rhs.drop()
	editor.rhs_multibuffer.drop()
	editor.split_state.drop()
	editor.workspace.drop()
	editor.owner.drop()
}
