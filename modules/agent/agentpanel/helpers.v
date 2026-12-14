// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.acp.acpthread
import modules.agent.conversation
import json2
import net.urllib
import time

pub struct AccountLabelSnapshot implements IClone {
pub mut:
	label        string
	active       ?bool
	organization ?string
	name         ?string
	email        ?string
	description  ?string
}

pub struct AccountStatusSnapshot implements IClone {
pub mut:
	accounts []AccountLabelSnapshot
}

pub struct AgentAccountLabels {
pub mut:
	status    ?AccountStatusSnapshot
	watch_id  u64
	watching  bool = true
	available bool = true
}

// Rust AgentAccountLabels::new, agent_panel.rs:114.
pub fn new_agent_account_labels(status ?AccountStatusSnapshot, mut cx PanelContext) AgentAccountLabels {
	id := cx.allocate_task_id()
	cx.effect(conversation.HostEffect{ kind: 'watch_agent_account_status', task_id: id })
	return AgentAccountLabels{ status: status, watch_id: id }
}

// Body of the watch receiver's loop; a closed receiver or released entity stops it.
pub fn (mut labels AgentAccountLabels) account_status_changed(status ?AccountStatusSnapshot, receiver_closed bool, mut cx PanelContext) {
	if !labels.watching { return }
	if receiver_closed || !labels.available {
		labels.watching = false
		return
	}
	labels.status = status
	cx.notify()
}

// Rust Render for AgentAccountLabels, agent_panel.rs:133.
pub fn (labels &AgentAccountLabels) render() conversation.UiElement {
	mut rows := conversation.UiElement{ kind: 'v_flex', style: {
		'px': '2'
	} }
	if status := labels.status {
		mut has_active := false
		for account in status.accounts {
			if active := account.active {
				if active { has_active = true }
			}
		}
		for account in status.accounts {
			if has_active && !(account.active or { false }) { continue }
			mut detail := ''
			for field in [account.organization, account.name, account.email, account.description] {
				if value := field {
					if value != '' {
						detail = value.clone()
						break
					}
				}
			}
			label := if detail != '' {
				'${account.label} · ${detail}'
			} else {
				account.label.clone()
			}
			rows.children << conversation.UiElement{ kind: 'label', text: label, style: {
				'size':     'small'
				'color':    'muted'
				'truncate': 'true'
			} }
		}
	}
	return rows
}

// Rust project_agents_md_path, agent_panel.rs:295. Only the first visible root
// participates; missing AGENTS.md there does not fall through to another root.
pub fn project_agents_md_path(project &PanelProject, require_existing_file bool, _ &PanelContext) ?string {
	for worktree in project.visible_worktrees {
		if !worktree.visible { continue }
		if require_existing_file && !(worktree.entries['AGENTS.md'] or { false }) { return none }
		separator := if project.path_style == 'windows' { '\\' } else { '/' }
		return worktree.abs_path.trim_right('/\\') + separator + 'AGENTS.md'
	}
	return none
}

// Rust open_global_rules, agent_panel.rs:319.
pub fn open_global_rules(workspace &PanelWorkspace, mut window conversation.Window, mut cx PanelContext) {
	path := cx.root.global_rules_path.clone()
	if workspace.project.is_local() {
		cx.effect(conversation.HostEffect{ kind: 'workspace.open_abs_path', paths: [path], payload: {
			'workspace': workspace.id.clone()
			'window':    window.id.clone()
			'focus':     'true'
		} })
		return
	}
	id := cx.allocate_task_id()
	cx.root.file_read_requests[id] = PanelFileReadRequest{ workspace: workspace.id.clone(), path: path.clone(), window: window.id.clone() }
	cx.effect(conversation.HostEffect{ kind: 'fs.is_file_then_load', task_id: id, paths: [path] })
}

pub fn (mut cx PanelContext) complete_global_rules_read(task_id u64, is_file bool, content string, failure ?string) ! {
	request := cx.root.file_read_requests[task_id] or { return error('unknown global rules read') }
	cx.root.file_read_requests.delete(task_id)
	workspace := cx.workspaces[request.workspace] or { return }
	if !workspace.available { return }
	if !is_file {
		cx.ui.toasts << UiToast{ workspace: request.workspace.clone(), message: 'No global rules yet. Create ${request.path} on this machine to add them.', id: 'no_global_rules' }
		return
	}
	if message := failure {
		cx.effect(conversation.HostEffect{ kind: 'workspace.notify_error', payload: {
			'workspace': request.workspace.clone()
			'message':   message
		} })
		return
	}
	title := request.path.replace('\\', '/').all_after_last('/')
	cx.effect(conversation.HostEffect{ kind: 'workspace.open_read_only_markdown_buffer', payload: {
		'workspace': request.workspace.clone()
		'window':    request.window.clone()
		'title':     title
		'content':   content
	} })
}

// Rust open_project_rules, agent_panel.rs:374.
pub fn open_project_rules(workspace &PanelWorkspace, mut window conversation.Window, mut cx PanelContext) {
	if path := project_agents_md_path(workspace.project, false, &cx) {
		cx.effect(conversation.HostEffect{ kind: 'workspace.open_abs_path', paths: [path], payload: {
			'workspace': workspace.id.clone()
			'window':    window.id.clone()
			'focus':     'true'
		} })
	}
}

// Rust format_selection_for_terminal, agent_panel.rs:834.
pub fn format_selection_for_terminal(selection &PanelSelection, project &PanelProject, working_directory ?string, cx &PanelContext) string {
	if selection.kind == 'terminal' { return selection.terminal_texts.join('\n') }
	mut parts := []string{}
	for entry in selection.editor_ranges {
		project_path := entry.project_path or { continue }
		path := mention_path_for_terminal(project, project_path, working_directory, project.path_style, cx)
		start := entry.start_row + 1
		end := entry.end_row + 1
		suffix := if start == end { ':${start}' } else { ':${start}-${end}' }
		parts << path + suffix
	}
	if parts.len == 0 { return '' }
	return parts.join(' ') + ' '
}

// Rust mention_path_for_terminal, agent_panel.rs:872.
pub fn mention_path_for_terminal(project &PanelProject, project_path string, working_directory ?string, path_style string, _ &PanelContext) string {
	if absolute := project.absolute_paths[project_path] {
		if directory := working_directory {
			if relative := path_strip_prefix(absolute, directory, path_style) { return relative }
		}
		return absolute.clone()
	}
	return if path_style == 'windows' {
		project_path.replace('/', '\\')
	} else {
		project_path.clone()
	}
}

fn file_mention_uri(path string) string {
	// URL::set_path retains path separators and percent-encodes each component.
	mut components := []string{}
	for component in path.replace('\\', '/').split('/') {
		components << urllib.path_escape(component)
	}
	encoded := components.join('/')
	return if encoded.starts_with('/') { 'file://' + encoded } else { 'file:///' + encoded }
}

fn file_mention(path string) acpthread.AcpContentBlock {
	return acpthread.AcpContentBlock{ kind: .resource_link, resource_link: acpthread.AcpResourceLink{ uri: file_mention_uri(path.clone()), name: path.replace('\\', '/').all_after_last('/') } }
}

fn text_resource(uri string, text string) acpthread.AcpContentBlock {
	return acpthread.AcpContentBlock{ kind: .resource, resource: acpthread.AcpEmbeddedResource{ kind: .text, text: acpthread.AcpTextResourceContents{ uri: uri, text: text } } }
}

// Rust conflict_resource_block, agent_panel.rs:892.
pub fn conflict_resource_block(conflict &ConflictContent) acpthread.AcpContentBlock {
	return text_resource('zed:///agent/merge-conflict?path=' + urllib.query_escape(conflict.file_path), conflict.conflict_text.clone())
}

// Rust build_conflict_resolution_prompt, agent_panel.rs:904.
pub fn build_conflict_resolution_prompt(conflicts []ConflictContent) []acpthread.AcpContentBlock {
	if conflicts.len == 0 { return []acpthread.AcpContentBlock{} }
	mut blocks := []acpthread.AcpContentBlock{}
	first := conflicts[0].clone()
	if conflicts.len == 1 {
		blocks << acpthread.acp_text('Please resolve the following merge conflict in ')
		blocks << file_mention(first.file_path.clone())
		blocks << acpthread.acp_text('\nThe conflict is between branch `${first.ours_branch_name}` (ours) and `${first.theirs_branch_name}` (theirs).\n\nAnalyze both versions carefully and resolve the conflict by editing the file directly. Choose the resolution that best preserves the intent of both changes, or combine them if appropriate.\n\n')
	} else {
		mut unique_files := map[string]bool{}
		for conflict in conflicts { unique_files[conflict.file_path] = true }
		suffix := if unique_files.len > 1 { 's' } else { '' }
		blocks << acpthread.acp_text('Please resolve all ${conflicts.len} merge conflicts below.\n\nThe conflicts are between branch `${first.ours_branch_name}` (ours) and `${first.theirs_branch_name}` (theirs).\n\nFor each conflict, analyze both versions carefully and resolve them by editing the file${suffix} directly. Choose resolutions that best preserve the intent of both changes, or combine them if appropriate.\n\n')
	}
	for conflict in conflicts { blocks << conflict_resource_block(&conflict) }
	return blocks
}

// Rust build_conflicted_files_resolution_prompt, agent_panel.rs:965.
pub fn build_conflicted_files_resolution_prompt(paths []string) []acpthread.AcpContentBlock {
	if paths.len == 0 { return []acpthread.AcpContentBlock{} }
	mut content := [acpthread.acp_text('The following files have unresolved merge conflicts. Please open each file, find the conflict markers (`<<<<<<<` / `=======` / `>>>>>>>`), and resolve every conflict by editing the files directly.\n\nChoose resolutions that best preserve the intent of both changes, or combine them if appropriate.\n\nFiles with conflicts:\n')]
	for path in paths {
		content << file_mention(path.clone())
		content << acpthread.acp_text('\n')
	}
	return content
}

// Rust format_timestamp_human, agent_panel.rs:999. Time snapshots are Unix
// seconds; the caller supplies now so UI rendering observes one coherent clock.
pub fn format_timestamp_human(timestamp i64, now i64) string {
	duration := now - timestamp
	mut relative := ''
	if duration < 0 {
		relative = 'in the future'
	} else if duration < 60 {
		relative = '${duration} seconds ago'
	} else if duration < 3600 {
		relative = '${duration / 60} minutes ago'
	} else if duration < 86400 {
		relative = '${duration / 3600} hours ago'
	} else {
		relative = '${duration / 86400} days ago'
	}
	return '${time.unix(timestamp).format_rfc3339().replace('Z', '+00:00')} (${relative})'
}

fn optional_json_string(value ?string) json2.Any {
	if text := value { return json2.Any(text.clone()) }
	return json2.Null{}
}

fn optional_timestamp(value ?i64, now i64) json2.Any {
	if timestamp := value { return json2.Any(format_timestamp_human(timestamp, now)) }
	return json2.Null{}
}

// Rust thread_metadata_to_debug_json, agent_panel.rs:1022.
pub fn thread_metadata_to_debug_json(metadata &ThreadMetadata, now i64) json2.Any {
	return json2.Any({
		'thread_id':      json2.Any(metadata.thread_id.clone())
		'session_id':     optional_json_string(metadata.session_id)
		'agent_id':       json2.Any(metadata.agent_id.clone())
		'title':          optional_json_string(metadata.title)
		'title_override': optional_json_string(metadata.title_override)
		'updated_at':     json2.Any(format_timestamp_human(metadata.updated_at, now))
		'created_at':     optional_timestamp(metadata.created_at, now)
		'interacted_at':  optional_timestamp(metadata.interacted_at, now)
		'worktree_paths': json2.Any(panel_metadata_paths_debug(metadata))
		'archived':       json2.Any(metadata.archived)
	})
}

fn rust_debug_strings(values []string) string {
	mut encoded := []string{}
	for value in values { encoded << json2.Any(value.clone()).json_str() }
	return '[' + encoded.join(', ') + ']'
}

fn panel_path_list_debug(paths []string) string {
	serialized := serialize_panel_paths(paths)
	values := if serialized.paths == '' { []string{} } else { serialized.paths.split('\n') }
	return 'PathList { paths: ' + rust_debug_strings(values) + ', order: [' + serialized.order.replace(',', ', ') + '] }'
}

fn panel_metadata_paths_debug(metadata &ThreadMetadata) string {
	if original := metadata.worktree_paths_debug { return original.clone() }
	mut clones := []string{}
	mut paths := metadata.delta_clones.keys()
	paths.sort()
	for path in paths {
		entry := metadata.delta_clones[path] or { continue }
		mut checkout := 'None'
		if directory := entry.checkout_path {
			checkout = 'Some(' + json2.Any(directory.clone()).json_str() + ')'
		}
		clones << json2.Any(path.clone()).json_str() + ': DeltaClone { path: ' + json2.Any(entry.path.clone()).json_str() + ', is_linked_worktree: ' + entry.is_linked_worktree.str() + ', checkout_path: ' + checkout + ' }'
	}
	return 'WorktreePaths { paths: ' + panel_path_list_debug(metadata.folder_paths.clone()) + ', main_paths: ' + panel_path_list_debug(metadata.main_worktree_paths.clone()) + ', delta_clones: {' + clones.join(', ') + '} }'
}
