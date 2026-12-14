// SPDX-License-Identifier: GPL-3.0-or-later
// crates/agent_ui/src/ui/mention_crease.rs at 1ee5d079, rank 841.
module mentioncrease

import modules.ui.controlcharacters
import os
import sync.arc

pub enum MentionKind { file symbol selection directory thread skill rule fetch pasted_image diagnostics terminal_selection git_diff merge_conflict }
// Typed snapshot of the sibling acp_thread::MentionUri payload used here.
pub struct MentionUri implements IClone {
pub:
	kind MentionKind
	path string
	has_path bool
	line_start u32
	column ?u32
	session_id string
	name string
	url string
}
pub struct Point { pub: row u32 column u32 }
pub struct NativeResource implements Drop { pub: id u64 release fn (u64) @[required] }
pub fn (mut resource NativeResource) drop() { resource.release(resource.id) }
pub struct WorkspaceIdentity implements Drop { pub: id u64 release fn (u64) @[required] }
pub fn (mut workspace WorkspaceIdentity) drop() { workspace.release(workspace.id) }
pub fn new_workspace(id u64, release fn (u64)) arc.Arc[WorkspaceIdentity] { return arc.new(WorkspaceIdentity{id: id, release: release}) }
pub fn resource(id u64, release fn (u64)) arc.Arc[NativeResource] { return arc.new(NativeResource{id: id, release: release}) }
pub struct BufferHandle implements IClone { pub: resource arc.Arc[NativeResource] }
pub struct EditorHandle { pub: resource arc.Arc[NativeResource] buffer BufferHandle }
pub struct ViewHandle { pub: resource arc.Arc[NativeResource] }
pub struct OptionalText { pub: values []string }
pub struct OptionalId { pub: value ?u64 }
pub struct PreviewResult { pub: views []ViewHandle }
pub struct Toast { pub: id string text string action_label string action_url string autohide bool }
pub struct ImagePreviewBuilder {
pub:
	captures []string
	build fn (&[]string, mut Ui2Host) !ViewHandle @[required]
}
pub struct ThemeSettings { pub: agent_buffer_font_size f32 buffer_font string }

pub interface Ui2Host {
mut:
	open_abs_path_at_point(workspace u64, path string, point ?Point) !
	open_abs_path(workspace u64, path string, focus bool) !
	open_url(url string) !
	show_toast(workspace u64, toast Toast) !
	slugify_skill_name(name &string) !OptionalText
	global_skills_dir() !string
	project_is_local(workspace u64) !bool
	local_file_exists(path &string) !bool
	load_local_file(path &string) !string
	builtin_skill_content(path &string) !OptionalText
	create_local_buffer(content string) !BufferHandle
	schedule_language(buffer BufferHandle, language string) !
	create_editor(buffer BufferHandle, read_only bool, title string) !EditorHandle
	active_pane(workspace u64) !u64
	add_item(workspace u64, pane u64, editor EditorHandle, focus bool, activate bool) !
	find_project_entry(workspace u64, path &string) !OptionalId
	reveal_entry(workspace u64, entry u64) !
	agent_panel(workspace u64) !OptionalId
	thread_id_for_session(session &string) !OptionalId
	load_native_thread(panel u64, thread_id u64, name string, focus bool, source string) !
	open_thread(panel u64, session string, name string) !
}

pub struct MentionCrease {
	id string
	icon string
	label string
mut:
	uris []MentionUri
	workspaces []arc.Weak[WorkspaceIdentity]
	toggled bool
	loading bool
	tooltips []string
	previews []ImagePreviewBuilder
}
pub fn new(id string, icon string, label string) MentionCrease {
	owner := controlcharacters.text_owner(label)
	clean := controlcharacters.replace_control_characters(&owner)
	return MentionCrease{id: id, icon: icon, label: clean.str()}
}
pub fn (crease MentionCrease) mention_uri(uri []MentionUri) MentionCrease { assert uri.len <= 1; mut next := crease; next.uris = uri; return next }
pub fn (crease MentionCrease) workspace(workspace []arc.Weak[WorkspaceIdentity]) MentionCrease { assert workspace.len <= 1; mut next := crease; next.workspaces = workspace; return next }
pub fn (crease MentionCrease) is_toggled(toggled bool) MentionCrease { mut next := crease; next.toggled = toggled; return next }
pub fn (crease MentionCrease) is_loading(loading bool) MentionCrease { mut next := crease; next.loading = loading; return next }
pub fn (crease MentionCrease) tooltip(text string) MentionCrease { mut next := crease; next.tooltips = [text]; return next }
pub fn (crease MentionCrease) image_preview(builder ImagePreviewBuilder) MentionCrease { mut next := crease; next.previews = [builder]; return next }

pub struct RenderedCrease {
pub:
	id string
	icon string
	label string
	font string
	font_size f32
	button_height f32
	style string = 'outlined'
	size string = 'compact'
	selected_style string = 'tinted_accent'
	icon_size string = 'xsmall'
	icon_color string = 'muted'
	padding_bottom_px f32 = 1
	gap_rems f32 = 0.25
	toggled bool
	loading bool
	animation_id string = 'loading-context-crease'
	animation_seconds f64 = 2
	animation_repeat bool = true
	opacity_min f32 = 0.4
	opacity_max f32 = 0.8
	easing string = 'pulsating_between'
	uris []MentionUri
	workspaces []arc.Weak[WorkspaceIdentity]
	tooltips []string
	previews []ImagePreviewBuilder
}
pub fn (crease MentionCrease) render(settings &ThemeSettings, line_height f32) RenderedCrease {
	return RenderedCrease{id: crease.id, icon: crease.icon, label: crease.label,
		font: settings.buffer_font.clone(), font_size: settings.agent_buffer_font_size, button_height: line_height - 1,
		toggled: crease.toggled, loading: crease.loading, uris: crease.uris, workspaces: crease.workspaces,
		tooltips: crease.tooltips, previews: crease.previews}
}
pub fn (rendered &RenderedCrease) click(mut host Ui2Host) ! {
	if rendered.uris.len > 0 && rendered.workspaces.len > 0 {
		open_mention_uri(rendered.uris[0].clone(), &rendered.workspaces[0], mut host)!
	}
}
pub fn (rendered &RenderedCrease) tooltip_text() ?string {
	if rendered.previews.len > 0 || rendered.tooltips.len == 0 { return none }
	return rendered.tooltips[0].clone()
}
pub fn (rendered &RenderedCrease) image_tooltip(mut host Ui2Host) !PreviewResult {
	if rendered.previews.len == 0 { return PreviewResult{} }
	return PreviewResult{views: [rendered.previews[0].build(&rendered.previews[0].captures, mut host)!]}
}

pub fn open_mention_uri(uri MentionUri, workspace &arc.Weak[WorkspaceIdentity], mut host Ui2Host) ! {
	strong := workspace.upgrade() or { return }
	id := strong.get().id
	match uri.kind {
		.file { host.open_abs_path_at_point(id, uri.path.clone(), none)! }
		.symbol { host.open_abs_path_at_point(id, uri.path.clone(), Point{row: uri.line_start})! }
		.selection { if uri.has_path { host.open_abs_path_at_point(id, uri.path.clone(), Point{row: uri.line_start, column: uri.column or { 0 }})! } }
		.directory { reveal_in_project_panel(id, &uri.path, mut host)! }
		.thread { open_thread(id, &uri.session_id, &uri.name, mut host)! }
		.skill { open_skill_file(id, &uri.path, mut host)! }
		.rule { open_migrated_rule(id, &uri.name, mut host)! }
		.fetch { host.open_url(uri.url.clone())! }
		.pasted_image, .diagnostics, .terminal_selection, .git_diff, .merge_conflict {}
	}
}

pub fn open_migrated_rule(workspace u64, name &string, mut host Ui2Host) ! {
	host.show_toast(workspace, Toast{id: 'RulesMigratedToSkillsToast', text: 'Rules have been migrated to Skills.',
		action_label: 'View docs', action_url: 'https://zed.dev/docs/ai/skills', autohide: true})!
	slug := host.slugify_skill_name(name)!
	if slug.values.len == 0 { return }
	directory := host.global_skills_dir()!
	path := os.join_path(directory, slug.values[0], 'SKILL.md')
	if host.project_is_local(workspace)! {
		if host.local_file_exists(&path)! { open_skill_file(workspace, &path, mut host)! }
		return
	}
	content := host.load_local_file(&path) or { return }
	open_read_only_markdown_buffer(workspace, skill_content_buffer_title(&path), content, mut host)!
}

pub fn open_skill_file(workspace u64, path &string, mut host Ui2Host) ! {
	builtin := host.builtin_skill_content(path)!
	if builtin.values.len > 0 {
		open_read_only_markdown_buffer(workspace, skill_content_buffer_title(path), builtin.values[0].clone(), mut host)!
		return
	}
	host.open_abs_path(workspace, path.clone(), true)!
}
pub fn skill_content_buffer_title(path &string) string {
	// Match Path::parent().and_then(Path::file_name): normalize separators and
	// current-directory components without resolving parent-directory entries.
	mut native := path.clone()
	$if windows {
		prefix := os.volume_name(native)
		native = native[prefix.len..].replace('\\', '/')
	}
	mut parts := []string{}
	for part in native.split('/') {
		if part != '' && part != '.' { parts << part.clone() }
	}
	if parts.len < 2 { return 'skill' }
	name := parts[parts.len - 2]
	return if name == '..' { 'skill'.to_owned() } else { name.clone() }
}

pub fn open_read_only_markdown_buffer(workspace u64, title string, content string, mut host Ui2Host) ! {
	buffer := host.create_local_buffer(content)!
	// Language lookup is scheduled independently; opening does not wait for it.
	host.schedule_language(buffer.clone(), 'Markdown') or {}
	editor := host.create_editor(buffer, true, title)!
	pane := host.active_pane(workspace)!
	host.add_item(workspace, pane, editor, true, true)!
}
pub fn reveal_in_project_panel(workspace u64, path &string, mut host Ui2Host) ! {
	result := host.find_project_entry(workspace, path)!
	entry := result.value or { return }
	host.reveal_entry(workspace, entry)!
}
pub fn open_thread(workspace u64, session &string, name &string, mut host Ui2Host) ! {
	result := host.agent_panel(workspace)!
	panel := result.value or { return }
	thread_info := host.thread_id_for_session(session)!
	if thread_id := thread_info.value {
		host.load_native_thread(panel, thread_id, name.clone(), true, 'AgentPanel')!
	} else {
		host.open_thread(panel, session.clone(), name.clone())!
	}
}
