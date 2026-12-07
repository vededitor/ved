// SPDX-License-Identifier: GPL-3.0-or-later
module filediffview

import sync.arc

pub fn (view &FileDiffView) focus_handle(mut host Host) Handle {
	return host.focus_handle(&view.data.get().editor)
}

pub fn (view &FileDiffView) tab_icon() ?Icon { return Icon{ name: .diff, color: .muted } }

fn title_text(buffer &Handle, mut host Host) string {
	path := host.full_path(buffer) or { return default_title.to_owned() }
	mut path_owner := arc.new(path)
	defer { path_owner.drop() }
	return host.file_name(path_owner.get()) or { default_title.to_owned() }
}

fn paired_title(old_text &string, new_text &string) string {
	return '${*old_text} ↔ ${*new_text}'
}

pub fn (view &FileDiffView) tab_content_text(_ int, mut host Host) string {
	return tab_content_for_buffers(&view.data.get().old_buffer, &view.data.get().new_buffer, mut host)
}

fn tab_content_for_buffers(old_buffer &Handle, new_buffer &Handle, mut host Host) string {
	mut old_name := arc.new(title_text(old_buffer, mut host))
	defer { old_name.drop() }
	mut new_name := arc.new(title_text(new_buffer, mut host))
	defer { new_name.drop() }
	return paired_title(old_name.get(), new_name.get())
}

fn tooltip_path(buffer &Handle, mut host Host) string {
	path := host.full_path(buffer) or { return default_title.to_owned() }
	mut path_owner := arc.new(path)
	defer { path_owner.drop() }
	return host.compact_path(path_owner.get())
}

pub fn (view &FileDiffView) tab_tooltip_text(mut host Host) ?string {
	return tab_tooltip_for_buffers(&view.data.get().old_buffer, &view.data.get().new_buffer, mut host)
}

fn tab_tooltip_for_buffers(old_buffer &Handle, new_buffer &Handle, mut host Host) string {
	mut old_path := arc.new(tooltip_path(old_buffer, mut host))
	defer { old_path.drop() }
	mut new_path := arc.new(tooltip_path(new_buffer, mut host))
	defer { new_path.drop() }
	return paired_title(old_path.get(), new_path.get())
}

pub fn to_item_events(event &EditorEvent, mut sink ItemEventSink, mut host Host) {
	host.to_item_events(event, mut sink)
}

pub fn (view &FileDiffView) telemetry_event_text() ?string { return 'Diff View Opened' }

pub fn (view &FileDiffView) deactivated(mut host Host) { host.deactivated(&view.data.get().editor) }

pub fn (view &FileDiffView) act_as_type(type_id u64, self_handle &arc.Arc[FileDiffView], mut host Host) ?AnyEntity {
	if type_id == file_diff_type_id {
		return AnyEntity(FileDiffEntity{ view: self_handle.clone() })
	}
	return host.act_as_type(&view.data.get().editor, type_id)
}

pub fn (view &FileDiffView) as_searchable() Handle { return view.data.get().editor.clone() }

pub fn (view &FileDiffView) for_each_project_item(mut visitor ProjectItemVisitor, mut host Host) {
	host.for_each_project_item(&view.data.get().editor, mut visitor)
}

pub fn (view &FileDiffView) active_project_path(mut host Host) ?ProjectPath {
	return host.active_project_path(&view.data.get().editor)
}

pub fn (view &FileDiffView) set_nav_history(history Handle, mut host Host) {
	mut rhs := arc.new(host.rhs_editor(&view.data.get().editor))
	defer { rhs.drop() }
	host.set_nav_history(rhs.get(), history)
}

pub fn (view &FileDiffView) navigate(data Handle, mut host Host) bool {
	mut rhs := arc.new(host.rhs_editor(&view.data.get().editor))
	defer { rhs.drop() }
	return host.navigate(rhs.get(), data)
}

pub fn (view &FileDiffView) breadcrumb_location() ToolbarItemLocation { return .primary_left }

pub fn (view &FileDiffView) breadcrumbs(mut host Host) ?Breadcrumbs {
	return host.breadcrumbs(&view.data.get().editor)
}

pub fn (view &FileDiffView) added_to_workspace(workspace &Handle, mut host Host) {
	mut rhs := arc.new(host.rhs_editor(&view.data.get().editor))
	defer { rhs.drop() }
	host.added_to_workspace(rhs.get(), workspace)
}

pub fn (view &FileDiffView) can_save(mut host Host) bool {
	mut rhs := arc.new(host.rhs_editor(&view.data.get().editor))
	defer { rhs.drop() }
	return host.can_save(rhs.get())
}

pub fn (view &FileDiffView) save(options SaveOptions, project Handle, mut host Host) Handle {
	return host.save(&view.data.get().editor, options, project)
}

pub fn (view &FileDiffView) render() EditorElement {
	return EditorElement{ editor: view.data.get().editor.clone() }
}

// Zero or one weak entry represents Rust's Option<WeakEntity<FileDiffView>>.
// Keeping the weak owner in storage avoids extracting an owning Option while
// rendering through a shared borrow.
pub struct FileDiffStyleToolbar {
mut:
	file_diffs []arc.Weak[FileDiffView]
}

pub fn new_toolbar() FileDiffStyleToolbar { return FileDiffStyleToolbar{} }

pub fn (toolbar &FileDiffStyleToolbar) file_diff() ?arc.Arc[FileDiffView] {
	if toolbar.file_diffs.len == 0 { return none }
	return toolbar.file_diffs[0].upgrade()
}

pub fn (mut toolbar FileDiffStyleToolbar) set_active_pane_item(active_pane_item ?Handle, mut host Host) ToolbarItemLocation {
	toolbar.file_diffs = active_item_weak(active_pane_item, mut host)
	return if toolbar.file_diffs.len > 0 {
		ToolbarItemLocation.primary_left
	} else {
		ToolbarItemLocation.hidden
	}
}

fn active_item_weak(active_pane_item ?Handle, mut host Host) []arc.Weak[FileDiffView] {
	if item := active_pane_item {
		mut item_owner := arc.new(item)
		defer { item_owner.drop() }
		if mut view := host.act_as_file_diff(item_owner.get()) {
			defer { view.drop() }
			return [view.downgrade()]
		}
	}
	return []arc.Weak[FileDiffView]{}
}

pub fn (toolbar &FileDiffStyleToolbar) render() ToolbarElement {
	mut view := toolbar.file_diff() or { return ToolbarElement{ empty: true } }
	defer { view.drop() }
	// Pinned GPUI style suffixes: pl_0p5 = 0.125rem, gap_1 = 0.25rem.
	return ToolbarElement{ horizontal: true, padding_left_rem: 0.125, gap_rem: 0.25, controls: [view.get().data.get().editor.clone()] }
}
