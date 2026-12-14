// SPDX-License-Identifier: GPL-3.0-or-later
module editoritems

pub fn (editor &Editor) act_as_type(kind ItemType) ?Entity {
	return match kind {
		.editor { editor.entity.clone() }
		.multibuffer { editor.multibuffer.clone() }
		else { none }
	}
}

pub fn (mut editor Editor) navigate(data NavigationData) !bool {
	if !data.is_navigation { return false }
	snapshot := editor.host.snapshot(editor.entity.id())!
	core := editor.host.core.get()
	offset := core.api.anchor_offset(core.id, &snapshot, data.cursor_anchor) or {
		point_to_offset(&snapshot.text, data.cursor_position, .left)
	}
	destination := anchor_at(&editor.host, &snapshot, offset, .left)!
	mut scroll := data.scroll_anchor
	if core.api.anchor_offset(core.id, &snapshot, scroll.anchor) == none {
		fallback := point_to_offset(&snapshot.text, Point{ row: data.scroll_top_row }, .left)
		scroll = ScrollAnchor{ anchor: anchor_at(&editor.host, &snapshot, fallback, .left)!, x: scroll.x, y: scroll.y }
	}
	mut folded := false
	for range in snapshot.folded_ranges {
		if range.start <= offset && offset <= range.end {
			folded = true
			break
		}
	}
	buffer_folded := destination.text.buffer_id in snapshot.folded_buffers
	if selection := editor.newest_selection() {
		newest := anchor_offset(&editor.host, &snapshot, selection.head())!
		if newest == offset && !folded && !buffer_folded { return false }
	}
	editor.scroll = scroll
	editor.host.command(Command{ kind: .scroll_local, target: editor.entity.id(), scroll: scroll })!
	editor.selections = [Selection{ start: destination, end: destination }]
	editor.host.command(Command{
		kind:          .select_ranges
		target:        editor.entity.id()
		anchor_ranges: [AnchorRange{ start: destination, end: destination }]
		flag:          true
		other_flag:    false
	})!
	return true
}

pub fn (editor &Editor) tab_tooltip_text() !Text {
	snapshot := editor.host.snapshot(editor.entity.id())!
	if snapshot.singleton && snapshot.buffers.len == 1 {
		file := &snapshot.buffers[0].file
		if file.present && file.is_project_file {
			core := editor.host.core.get()
			return some_text(core.api.compact_path(core.id, &file.abs_path)!)
		}
	}
	if snapshot.title.len > 0 { return some_text(snapshot.title.clone()) }
	return Text{}
}

pub fn (editor &Editor) telemetry_event_text() Text { return Text{} }

pub fn (editor &Editor) tab_content_text(detail int) !string {
	snapshot := editor.host.snapshot(editor.entity.id())!
	if path := path_for_buffer(&snapshot, detail, true) { return path }
	// Use the same logic as the displayed title for consistency.
	return snapshot.title.clone()
}

pub fn (editor &Editor) suggested_filename() !string {
	snapshot := editor.host.snapshot(editor.entity.id())!
	if snapshot.singleton && snapshot.buffers.len == 1 {
		buffer := &snapshot.buffers[0]
		if !buffer.file.present && buffer.language.present && buffer.language.value != 'Plain Text' && buffer.path_suffixes.len > 0 {
			suffix := buffer.path_suffixes[0].clone()
			if suffix.len > 0 && !snapshot.title.ends_with('.${suffix}') {
				return '${snapshot.title}.${suffix}'
			}
		}
	}
	return snapshot.title.clone()
}

pub fn (editor &Editor) tab_icon() !Text {
	settings := editor.host.settings()!
	if !settings.file_icons { return Text{} }
	snapshot := editor.host.snapshot(editor.entity.id())!
	if path := path_for_buffer(&snapshot, 0, true) {
		core := editor.host.core.get()
		return core.api.icon_path(core.id, &path)
	}
	return Text{}
}

pub fn (editor &Editor) tab_content(params TabContentParams) !TabContent {
	snapshot := editor.host.snapshot(editor.entity.id())!
	settings := editor.host.settings()!
	mut color := entry_label_color(params.selected)
	if settings.git_status && editor.has_project && snapshot.singleton && snapshot.buffers.len == 1 {
		buffer := &snapshot.buffers[0]
		if buffer.file.project_path.present && buffer.has_git_status {
			color = entry_git_aware_label_color(buffer.git_status, buffer.file.is_ignored, params.selected)
		}
	}
	core := editor.host.core.get()
	mut description := Text{}
	if params.has_detail {
		value := editor.tab_description(params.detail)!
		if value.present {
			description = some_text(core.api.truncate(core.id, &value.value, params.max_title_len)!)
		}
	}
	// Whether the file was saved in the past but is now deleted.
	deleted := snapshot.singleton && snapshot.buffers.len == 1 && snapshot.buffers[0].file.deleted
	title := if params.truncate_title_middle {
		snapshot.title.clone()
	} else {
		core.api.truncate(core.id, &snapshot.title, params.max_title_len)!
	}
	return TabContent{
		title:                      title
		description:                description
		color:                      color
		track_focus:                !params.selected
		truncate_middle:            params.truncate_title_middle
		width_full:                 params.truncate_title_middle
		min_width_zero:             params.truncate_title_middle
		overflow_hidden:            params.truncate_title_middle
		title_flex_one:             params.truncate_title_middle
		italic:                     params.preview
		strikethrough:              deleted
		description_truncate_start: params.truncate_title_middle
		description_flex_shrink:    params.truncate_title_middle
	}
}

// Borrowed visitor calls cannot escape the snapshot. A visitor that retains a
// project item must explicitly retain its entity, just like cloning Entity.
pub fn (editor &Editor) for_each_project_item(visitor fn (u64, &BufferSnapshot)) ! {
	snapshot := editor.host.snapshot(editor.entity.id())!
	for buffer in snapshot.buffers { visitor(buffer.id, &buffer) }
}

pub fn (editor &Editor) buffer_kind() !BufferKind {
	snapshot := editor.host.snapshot(editor.entity.id())!
	return if snapshot.singleton { .singleton } else { .multibuffer }
}

pub fn (editor &Editor) active_project_path() !Text {
	snapshot := editor.host.snapshot(editor.entity.id())!
	if !snapshot.active_buffer.present { return Text{} }
	id := snapshot.active_buffer.value
	for buffer in snapshot.buffers {
		if buffer.id == id { return buffer.file.project_path.clone() }
	}
	return Text{}
}

pub fn (editor &Editor) can_save_as() !bool {
	snapshot := editor.host.snapshot(editor.entity.id())!
	return snapshot.singleton
}

pub fn (editor &Editor) can_split() bool { return true }

pub fn (editor &Editor) clone_on_split() !Editor {
	core := editor.host.core.get()
	ids := core.api.clone_editor(core.id, editor.entity.id())!
	if ids.len != 2 {
		return error('clone_editor must return editor and multibuffer retained identities')
	}
	return new_editor(editor.host.clone(), adopt_entity(&editor.host, .editor, ids[0]), editor.project.clone(), adopt_entity(&editor.host, .multibuffer, ids[1]))
}

pub fn (mut editor Editor) set_nav_history(history Entity) { editor.nav_history = [history] }

pub fn (editor &Editor) on_removed() ! {
	editor.host.command(Command{ kind: .report_closed, target: editor.entity.id() })!
}

pub fn (mut editor Editor) deactivated() ! {
	if selection := editor.newest_selection() {
		editor.host.command(Command{
			kind:       .push_navigation
			target:     editor.entity.id()
			anchors:    [selection.head()]
			flag:       true
			other_flag: false
		})!
	}
}

pub fn (mut editor Editor) workspace_deactivated() ! {
	editor.host.command(Command{ kind: .hide_hovered_link, target: editor.entity.id() })!
}

pub fn (editor &Editor) is_dirty() !bool {
	snapshot := editor.host.snapshot(editor.entity.id())!
	return snapshot.dirty
}

pub fn (editor &Editor) capability() !Capability {
	snapshot := editor.host.snapshot(editor.entity.id())!
	return if snapshot.read_only { .read } else { .read_write }
}

pub fn (editor &Editor) read_only_toggle_buffer() ![]Entity {
	snapshot := editor.host.snapshot(editor.entity.id())!
	if snapshot.singleton && snapshot.buffers.len == 1 {
		return [retain_entity(&editor.host, .buffer, snapshot.buffers[0].id)!]
	}
	return []Entity{}
}

pub fn (editor &Editor) has_deleted_file() !bool {
	snapshot := editor.host.snapshot(editor.entity.id())!
	return snapshot.deleted_file
}

pub fn (editor &Editor) has_conflict() !bool {
	snapshot := editor.host.snapshot(editor.entity.id())!
	return snapshot.conflict
}

pub fn (editor &Editor) can_save() !bool {
	snapshot := editor.host.snapshot(editor.entity.id())!
	if snapshot.read_only { return false }
	if snapshot.singleton {
		return snapshot.buffers.len == 1 && snapshot.buffers[0].file.project_path.present
	}
	return true
}

struct SaveWork implements Owned {
	host           Host
	project        Entity
	editor         WeakEntity
	buffers        []BufferSnapshot
	buffer_handles []Entity
	options        SaveOptions
}

pub struct SaveTask implements Owned, Drop {
mut:
	work []SaveWork
}

pub fn (editor &Editor) save(options SaveOptions) !SaveTask {
	snapshot := editor.host.snapshot(editor.entity.id())!
	if snapshot.read_only { return SaveTask{} }
	mut buffers := []BufferSnapshot{}
	mut handles := []Entity{}
	if !snapshot.read_only {
		// Add metadata tracking the number of automatic saves.
		editor.host.command(Command{ kind: .report_saved, target: editor.entity.id(), flag: options.autosave })!
		mut seen := []u64{}
		for source in snapshot.buffers {
			mut buffer := source.clone()
			if buffer.base_id != 0 {
				base := editor.host.snapshot(buffer.base_id)!
				if base.buffers.len != 1 { return error('base buffer snapshot missing') }
				buffer = base.buffers[0].clone()
			}
			if buffer.id in seen { continue }
			seen << buffer.id
			// Untitled excerpts can only be persisted by save_as. Skipping them
			// prevents one untitled result from aborting a whole multibuffer save.
			if (snapshot.singleton && !options.autosave) || (buffer.dirty && !buffer.read_only && buffer.file.present) {
				handles << retain_entity(&editor.host, .buffer, buffer.id)!
				buffers << buffer
			}
		}
	}
	return SaveTask{
		work: [SaveWork{
			host:           editor.host.clone()
			project:        editor.project.clone()
			editor:         editor.entity.downgrade()!
			buffers:        buffers
			buffer_handles: handles
			options:        options
		}]
	}
}

pub fn (task SaveTask) run() ! {
	mut owned := task
	defer { owned.drop() }
	if owned.work.len == 0 { return }
	owned.work[0].run()!
}

fn (work &SaveWork) run() ! {
	trigger := if work.options.force_format { FormatTrigger.manual } else { FormatTrigger.save }
	if work.options.format {
		mut entity := work.editor.upgrade() or { return error('editor dropped before formatting') }
		defer { entity.drop() }
		snapshot := work.host.snapshot(entity.id())!
		mut fresh := []BufferSnapshot{}
		for buffer in work.buffer_handles {
			current := work.host.snapshot(buffer.id())!
			if current.buffers.len != 1 { return error('format buffer snapshot missing') }
			fresh << current.buffers[0].clone()
		}
		targets := compute_format_target(&work.host, &fresh, trigger, &snapshot)!
		if targets.len > 0 {
			await_request(&work.host, Request{
				kind:      .format
				target:    entity.id()
				secondary: work.project.id()
				format:    targets[0].clone()
				trigger:   trigger
			}, [work.project.clone()])!
		}
	}
	if work.buffers.len > 0 {
		mut ids := []u64{}
		for buffer in work.buffers { ids << buffer.id }
		await_request(&work.host, Request{ kind: .save_buffers, target: work.project.id(), ids: ids }, [work.project.clone()])!
	}
}

pub fn (editor &Editor) save_as(path string) !Task {
	snapshot := editor.host.snapshot(editor.entity.id())!
	if !snapshot.singleton || snapshot.buffers.len != 1 {
		return error('cannot call save_as on an excerpt list')
	}
	mut extension := ''
	if dot := path.last_index('.') {
		if !path[dot..].contains('/') { extension = path[dot + 1..].clone() }
	}
	editor.host.command(Command{ kind: .report_saved, target: editor.entity.id(), text: extension, flag: false })!
	return start_task(&editor.host, Request{ kind: .save_as, target: editor.project.id(), secondary: snapshot.buffers[0].id, text: path }, []Entity{})
}

pub struct ReloadTask implements Owned {
	host   Host
	editor WeakEntity
	buffer Entity
mut:
	task     Task
	consumed bool
}

pub fn (editor &Editor) reload() !ReloadTask {
	snapshot := editor.host.snapshot(editor.entity.id())!
	mut ids := []u64{}
	for buffer in snapshot.buffers { ids << buffer.id }
	task := start_task(&editor.host, Request{ kind: .reload, target: editor.project.id(), ids: ids, flag: true }, []Entity{})!
	return ReloadTask{ host: editor.host.clone(), editor: editor.entity.downgrade()!, buffer: editor.multibuffer.clone(), task: task }
}

pub fn (mut task ReloadTask) run() ! {
	if task.consumed { return error('reload continuation already consumed') }
	task.consumed = true
	mut transactions := []u64{}
	if reply := task.task.wait() {
		transactions = reply.transaction.clone()
	} else {
		task.host.command(Command{ kind: .log_error, text: err.msg() })!
	}
	mut entity := task.editor.upgrade() or { return error('editor dropped during reload') }
	defer { entity.drop() }
	task.host.command(Command{ kind: .autoscroll_fit, target: entity.id() })!
	snapshot := task.host.snapshot(task.buffer.id())!
	if transactions.len > 0 && !snapshot.singleton {
		task.host.command(Command{ kind: .push_transaction, target: task.buffer.id(), ids: transactions })!
	}
}

pub fn (editor &Editor) as_searchable() Entity { return editor.entity.clone() }

pub fn (editor &Editor) pixel_position_of_cursor() []f32 { return editor.pixel_position.clone() }

pub fn (editor &Editor) breadcrumb_location() !ToolbarLocation {
	snapshot := editor.host.snapshot(editor.entity.id())!
	return if editor.breadcrumbs_visible && snapshot.singleton { .primary_left } else { .hidden }
}

// Non-singleton breadcrumbs are displayed on sticky file headers instead.
pub fn (editor &Editor) breadcrumbs() ![]Breadcrumbs {
	snapshot := editor.host.snapshot(editor.entity.id())!
	if !snapshot.singleton { return []Breadcrumbs{} }
	settings := editor.host.settings()!
	core := editor.host.core.get()
	return [Breadcrumbs{ items: core.api.breadcrumbs(core.id, editor.entity.id())!, font: some_text(settings.buffer_font.clone()) }]
}

pub fn (editor &Editor) breadcrumb_prefix() !Text {
	settings := editor.host.settings()!
	if settings.tab_bar_show || !settings.file_icons { return Text{} }
	return editor.tab_icon()
}

pub fn (mut editor Editor) added_to_workspace(workspace Entity, database_id OptionalId) ! {
	editor.workspace = [workspace.downgrade()!]
	editor.workspace_id = database_id
	editor.host.command(Command{ kind: .subscribe_workspace_modal, target: editor.entity.id(), secondary: workspace.id() })!
	// Load persisted folds only when the editor has none. This also handles
	// manually opened files, outside the workspace restoration flow.
	snapshot := editor.host.snapshot(editor.entity.id())!
	if snapshot.folded_ranges.len == 0 && database_id.present && snapshot.singleton && snapshot.buffers.len == 1 {
		file := &snapshot.buffers[0].file
		if file.present && file.is_project_file {
			editor.host.command(Command{ kind: .load_folds, target: editor.entity.id(), number: database_id.value, text: file.abs_path.clone() })!
		}
	}
}

pub fn (mut editor Editor) workspace_modal_opened() ! {
	editor.host.command(Command{ kind: .close_mouse_menu, target: editor.entity.id() })!
	editor.host.command(Command{ kind: .hide_blame_popover, target: editor.entity.id(), flag: true })!
}

pub fn (mut editor Editor) pane_changed(new_pane_id u64) ! {
	if editor.active_debug_rows && editor.breakpoint_store.len > 0 {
		editor.host.command(Command{ kind: .set_active_debug_pane, target: editor.breakpoint_store[0].id(), number: new_pane_id })!
	}
}

pub fn to_item_events(event &EditorEvent) []ItemEvent {
	return match event.kind {
		.saved, .title_changed { [.update_tab, .update_breadcrumbs] }
		.reparsed, .breadcrumbs_changed, .outline_symbols_changed { [.update_breadcrumbs] }
		.selections_changed {
			if event.local { [ItemEvent.update_breadcrumbs] } else { []ItemEvent{} }
		}
		.dirty_changed, .capability_changed { [.update_tab] }
		.buffer_edited { [.edit, .update_breadcrumbs] }
		.buffer_ranges_updated, .buffers_removed { [.edit] }
		else { []ItemEvent{} }
	}
}

pub fn (editor &Editor) tab_extra_context_menu_actions() ![]PreviewAction {
	snapshot := editor.host.snapshot(editor.entity.id())!
	mut result := []PreviewAction{}
	if !snapshot.singleton || snapshot.buffers.len != 1 { return result }
	buffer := &snapshot.buffers[0]
	if buffer.language.present && buffer.language.value == 'Markdown' {
		result << PreviewAction{ label: 'Open Markdown Preview', markdown: true }
	}
	if buffer.file.present && buffer.file.path.to_lower().ends_with('.svg') {
		result << PreviewAction{ label: 'Open SVG Preview' }
	}
	return result
}

pub fn (editor &Editor) preserve_preview() !bool {
	snapshot := editor.host.snapshot(editor.entity.id())!
	return snapshot.preserve_preview
}

// Panes increase detail until tabs with the same filename become distinct.
pub fn (editor &Editor) tab_description(detail int) !Text {
	snapshot := editor.host.snapshot(editor.entity.id())!
	if path := path_for_buffer(&snapshot, detail, false) {
		description := trim_unicode(&path)
		if description.len > 0 { return some_text(description.clone()) }
	}
	return Text{}
}

@[markused]
pub fn (mut owner SaveTask) drop() {
	owner.work = []SaveWork{}
}
