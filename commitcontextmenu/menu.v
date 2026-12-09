// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/git_ui/src/commit_context_menu.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 986).
module commitcontextmenu

pub const commit_tag_list_width_in_rems = f32(10)
pub const custom_git_commands_docs_slug = 'tasks#custom-git-commands'
pub const git_command_task_tag = 'git-command'

pub struct WeakEntity {
pub:
	id u64
	generation u64
}

pub struct CommitContextMenuData {
pub:
	sha string
	tag_names []string
}

pub enum CommitContextMenuSource { git_graph git_panel }

pub struct RepositorySnapshot {
pub:
	work_directory_abs_path string
	// The path adapter preserves file_name().and_then(to_str()) failure.
	file_name_utf8 ?string
}

pub struct TaskContext implements IClone {
pub:
	cwd string
	task_variables map[string]string
}

pub struct ResolvedTask implements IClone {
pub:
	source_kind string
	display_label string
	// The task module owns interpretation of this lossless serialized payload.
	payload string
}

pub enum EntryKind { action separator header submenu }
pub enum Action {
	none
	// Copies the SHA of the selected commit to the clipboard.
	copy_commit_sha
	// Copies a tag from the selected commit to the clipboard.
	copy_commit_tag
	// Opens the commit view for the selected commit.
	open_commit_view
	copy_ref_name
	create_tag
	show_in_git_graph
	learn_more
	custom_command
}

pub struct Ui2MenuEntry {
pub:
	kind EntryKind
	label string
	action Action
	disabled bool
	icon string
	icon_color string
	icon_position string
	submenu_width_rems f32
	submenu_labels []string
	text string
	task ?ResolvedTask
}

// This is a ui2-facing menu contract: the host renders the entries with ui2
// and routes selected item indexes to activate(). It imports no Rust UI types.
pub struct Ui2Menu {
pub:
	focus_handle u64
	header string
	entries []Ui2MenuEntry
	sha string
	repository ?WeakEntity
	workspace WeakEntity
}

pub interface Host {
	display_short(sha &string) string
	upgrade_repository(entity WeakEntity) ?RepositorySnapshot
	upgrade_workspace(entity WeakEntity) bool
	task_inventory(workspace WeakEntity) ?u64
mut:
	resolve_global_tasks_with_tag(inventory u64, tag &string, context &TaskContext) ![]ResolvedTask
	open_commit_view(sha string, repository WeakEntity, workspace WeakEntity) !
	write_to_clipboard(text string) !
	create_tag_at_commit(sha &string, option bool, repository WeakEntity, workspace WeakEntity) !
	open_at_commit(sha string) !
	docs_url(slug &string) !string
	open_url(url &string) !
	schedule_resolved_task(workspace WeakEntity, task ResolvedTask, option bool) !
	log_error(message &string)
}

pub fn commit_context_menu(commit CommitContextMenuData, source CommitContextMenuSource,
	ref_name ?string, focus_handle u64, repository ?WeakEntity, workspace WeakEntity,
	mut host Host) !Ui2Menu {
	sha_short := host.display_short(&commit.sha)
	// Rust lends ref_name.as_deref() to the context builder. The V boundary
	// owns its optional argument, so retain an independent copy for the menu.
	mut context_ref := ?string(none)
	if name := ref_name { context_ref = name.clone() }
	context := git_task_context(repository, &commit.sha, context_ref, &host)
	tasks := git_context_menu_tasks(context, workspace, mut host)!
	header := if name := ref_name { 'Ref ${name}' } else { 'Commit ${sha_short}' }
	mut entries := [Ui2MenuEntry{label: 'View Diff', action: .open_commit_view},
		Ui2MenuEntry{label: 'Copy SHA', action: .copy_commit_sha}]
	if name := ref_name {
		entries << Ui2MenuEntry{label: 'Copy Ref Name', action: .copy_ref_name, text: name.clone()}
	} else {
		match commit.tag_names.len {
			0 { entries << Ui2MenuEntry{label: 'Copy Tag', action: .copy_commit_tag, disabled: true} }
			1 { entries << Ui2MenuEntry{label: 'Copy Tag: ${commit.tag_names[0]}', action: .copy_commit_tag,
				text: commit.tag_names[0].clone()} }
			else { entries << Ui2MenuEntry{kind: .submenu, label: 'Copy Tag', action: .copy_commit_tag,
				submenu_width_rems: commit_tag_list_width_in_rems, submenu_labels: commit.tag_names.clone()} }
		}
	}
	entries << Ui2MenuEntry{label: 'Create Tag…', action: .create_tag}
	if source == .git_panel { entries << Ui2MenuEntry{label: 'Show in Git Graph', action: .show_in_git_graph} }
	entries << Ui2MenuEntry{kind: .separator}
	entries << Ui2MenuEntry{kind: .header, label: 'Custom Commands'}
	if tasks.len == 0 {
		entries << Ui2MenuEntry{label: 'Learn More', action: .learn_more, icon: 'ArrowUpRight',
			icon_color: 'Muted', icon_position: 'End'}
	} else {
		for task in tasks {
			entries << Ui2MenuEntry{label: task.display_label.clone(), action: .custom_command, task: task.clone()}
		}
	}
	return Ui2Menu{focus_handle: focus_handle, header: header, entries: entries,
		sha: commit.sha.clone(), repository: repository, workspace: workspace}
}

pub fn (menu &Ui2Menu) activate(index int, submenu_index ?int, mut host Host) ! {
	if index < 0 || index >= menu.entries.len { return error('invalid menu entry index') }
	entry := &menu.entries[index]
	if entry.disabled || entry.kind in [.separator, .header] { return }
	match entry.action {
		.none {}
		.open_commit_view {
			repository := menu.repository or { return }
			host.open_commit_view(menu.sha.clone(), repository, menu.workspace)!
		}
		.copy_commit_sha { host.write_to_clipboard(menu.sha.clone())! }
		.copy_ref_name { host.write_to_clipboard(entry.text.clone())! }
		.copy_commit_tag {
			if entry.kind == .submenu {
				selected := submenu_index or { return error('missing tag submenu selection') }
				if selected < 0 || selected >= entry.submenu_labels.len { return error('invalid tag submenu selection') }
				host.write_to_clipboard(entry.submenu_labels[selected].clone())!
			} else { host.write_to_clipboard(entry.text.clone())! }
		}
		.create_tag {
			repository := menu.repository or { return }
			_ := host.upgrade_repository(repository) or { return }
			if !host.upgrade_workspace(menu.workspace) {
				message := 'workspace was released before creating a tag'
				host.log_error(&message)
				return
			}
			host.create_tag_at_commit(&menu.sha, false, repository, menu.workspace) or {
				message := err.msg()
				host.log_error(&message)
			}
		}
		.show_in_git_graph { host.open_at_commit(menu.sha.clone())! }
		.learn_more {
			url := host.docs_url(&custom_git_commands_docs_slug)!
			host.open_url(&url)!
		}
		.custom_command {
			if !host.upgrade_workspace(menu.workspace) { return }
			task := entry.task or { return error('custom command has no resolved task') }
			host.schedule_resolved_task(menu.workspace, task.clone(), false) or {}
		}
	}
}

pub fn git_task_context(repository ?WeakEntity, commit_sha &string, ref_name ?string, host &Host) ?TaskContext {
	weak := repository or { return none }
	repo := host.upgrade_repository(weak) or { return none }
	mut variables := {
		'ZED_GIT_SHA': commit_sha.clone()
		'ZED_GIT_SHA_SHORT': host.display_short(commit_sha)
		'ZED_GIT_REPOSITORY_PATH': repo.work_directory_abs_path.clone()
	}
	if name := repo.file_name_utf8 { variables['ZED_GIT_REPOSITORY_NAME'] = name.clone() }
	if name := ref_name { variables['ZED_GIT_REF'] = name.clone() }
	return TaskContext{cwd: repo.work_directory_abs_path.clone(), task_variables: variables}
}

pub fn git_context_menu_tasks(task_context ?TaskContext, workspace WeakEntity, mut host Host) ![]ResolvedTask {
	context := task_context or { return []ResolvedTask{} }
	if !host.upgrade_workspace(workspace) { return []ResolvedTask{} }
	inventory := host.task_inventory(workspace) or { return []ResolvedTask{} }
	return host.resolve_global_tasks_with_tag(inventory, &git_command_task_tag, &context)!
}
