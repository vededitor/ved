module mentionset

import modules.agent.acp.acpmention
import log
import sync.arc

// poll resumes the owned future with the still-live mention set, corresponding
// to Rust's WeakEntity::update. Dropping the future cancels its loading sender.
pub struct CompletionTask {
mut:
	task []MentionTask
	editor []arc.Arc[Entity]
	workspace []arc.Weak[Entity]
	sender []LoadingSender
	range AnchorRange
	crease_id u64
	done bool
}
pub fn (mut task CompletionTask) poll(mut mentions MentionSet) bool {
	if task.done { return true }
	if task.task.len == 0 { task.done = true; return true }
	response := task.task[0].poll()
	if response.pending { return false }
	if response.failure.len > 0 && task.workspace.len > 0 {
		if mut workspace := task.workspace[0].upgrade() { workspace.get().runtime.get().api.notify_error(workspace.get().id, &response.failure); workspace.drop() }
	}
	task.sender = []LoadingSender{}
	if response.failure.len > 0 {
		empty := ''
		task.editor[0].get().runtime.get().api.edit(task.editor[0].get().id, task.range, &empty)
		mentions.remove_without_disambiguation(task.crease_id)
	}
	task.task = []MentionTask{}
	task.editor = []arc.Arc[Entity]{}
	task.workspace = []arc.Weak[Entity]{}
	task.done = true
	return true
}
pub fn (mut mentions MentionSet) confirm_mention_completion(crease_text string, start Anchor,
	content_len int, uri acpmention.MentionUri, supports_images bool, editor arc.Arc[Entity],
	workspace &arc.Arc[Entity]) CompletionTask {
	mut editors := [editor]
	defer { editors = []arc.Arc[Entity]{} }
	mut project := mentions.project.upgrade() or { return CompletionTask{ done: true } }
	defer { project.drop() }
	start_anchor := mentions.runtime.get().api.anchor_in_excerpt(editors[0].get().id, start) or { return CompletionTask{ done: true } }
	end_anchor := mentions.runtime.get().api.anchor_before(editors[0].get().id, start_anchor.offset + content_len + 1)
	mut previews := []ImagePreviewTask{}
	mut label := crease_text
	icon_host := acpmention.IconHost{}
	mut icon := uri.icon_path(&icon_host)
	if uri.kind == .file && is_raster_image_path(&mentions.runtime, &uri.path) {
		project_path := mentions.runtime.get().api.project_path(project.get().id, &uri.path) or {
			log.error('project path not found for image mention ${uri.path}')
			return CompletionTask{ done: true }
		}
		previews << open_image_preview(&mentions.runtime, &project, project_path)
		label = uri.name()
		icon = 'icons/image.svg'
	}
	mut crease := insert_crease_for_mention(start, content_len, label, icon, uri.tooltip_text(),
		[uri.clone()], [workspace.downgrade()], previews, editors[0].clone()) or { return CompletionTask{ done: true } }
	task := match uri.kind {
		.fetch {
			client := own_entity(&mentions.runtime, mentions.runtime.get().api.http_client(workspace.get().id), .http_client)
			mentions.confirm_mention_for_fetch(uri.url.clone(), client)
		}
		.directory { ready_mention(link_mention()) }
		.thread { mentions.confirm_mention_for_thread(uri.thread_id.clone()) }
		.file { mentions.confirm_mention_for_file(uri.path.clone(), supports_images) }
		.symbol { mentions.confirm_mention_for_symbol(uri.path.clone(), uri.line_range) }
		.skill { mentions.confirm_mention_for_skill(uri.source.clone(), uri.path.clone()) }
		.diagnostics { mentions.confirm_mention_for_diagnostics(uri.include_errors, uri.include_warnings) }
		.git_diff { mentions.confirm_mention_for_git_diff(uri.base_ref.clone()) }
		.pasted_image { failed_mention('pasted imaged URI should not be included in completions') }
		.selection { failed_mention('unexpected selection URI') }
		.terminal_selection { failed_mention('unexpected terminal URI') }
		.merge_conflict { failed_mention('unexpected merge conflict URI') }
		.rule { failed_mention('unexpected rule URI') }
	}
	mentions.insert_mention(crease.id, uri, task.clone(), [crease.context.pop()])
	return CompletionTask{ task: [task], editor: [editors.pop()], workspace: [workspace.downgrade()], sender: [crease.sender.pop()],
		range: AnchorRange{ start: start_anchor, end: end_anchor }, crease_id: crease.id }
}

pub struct BufferSelection {
pub:
	buffer arc.Arc[Entity] @[required]
	selection_range AnchorRange
	range_to_fold OffsetRange
}
fn row_for_offset(text &string, offset int) u32 {
	mut row := u32(0)
	for byte in (*text)[..int_max(0, int_min(offset, text.len))] { if byte == `\n` { row++ } }
	return row
}
fn int_min(left int, right int) int { return if left < right { left } else { right } }
fn int_max(left int, right int) int { return if left > right { left } else { right } }
pub fn (mut mentions MentionSet) confirm_mention_for_selection(source_range AnchorRange,
	selections []BufferSelection, editor arc.Arc[Entity], workspace arc.Weak[Entity]) {
	mut owned_selections := selections
	mut owned_editor := editor
	mut owned_workspace := workspace
	defer { owned_selections = []BufferSelection{}; owned_editor.drop(); owned_workspace.drop() }
	mut project := mentions.project.upgrade() or { return }
	defer { project.drop() }
	start := mentions.runtime.get().api.anchor_in_excerpt(owned_editor.get().id, source_range.start) or { return }
	icon_host := acpmention.IconHost{}
	for selection in &owned_selections {
		range := AnchorRange{ start: mentions.runtime.get().api.anchor_after(owned_editor.get().id, start.offset + selection.range_to_fold.start),
			end: mentions.runtime.get().api.anchor_after(owned_editor.get().id, start.offset + selection.range_to_fold.end) }
		path := mentions.runtime.get().api.buffer_absolute_path(project.get().id, selection.buffer.get().id)
		snapshot := mentions.runtime.get().api.buffer_snapshot(selection.buffer.get().id)
		selection_start := int_max(0, int_min(selection.selection_range.start.offset, snapshot.text.len))
		selection_end := int_max(selection_start, int_min(selection.selection_range.end.offset, snapshot.text.len))
		text := snapshot.text[selection_start..selection_end].clone()
		lines := acpmention.LineRange{ start: row_for_offset(&snapshot.text, selection_start), end: row_for_offset(&snapshot.text, selection_end) }
		uri := acpmention.MentionUri{ kind: .selection, path: path or { '' }, has_path: path != none, line_range: lines }
		crease := crease_for_mention(acpmention.selection_name(if uri.has_path { ?string(uri.path.clone()) } else { none }, lines), uri.icon_path(&icon_host), uri.tooltip_text(),
			[uri.clone()], [owned_workspace.clone()], range, owned_editor.downgrade())
		id := mentions.runtime.get().api.insert_crease(owned_editor.get().id, &crease)
		mentions.runtime.get().api.fold_crease(owned_editor.get().id, &crease)
		mentions.store_mention(StoredMention{ id: id, uri: uri, task: ready_mention(text_mention(text, [selection.buffer.clone()])) })
	}
	mentions.runtime.get().api.request_autoscroll_after_frames(&owned_editor, 2)
}
