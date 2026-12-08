// SPDX-License-Identifier: GPL-3.0-or-later
module autoupdateui

import json2
import encoding.utf8

struct ReleaseNotesBody { title string @[required] release_notes string @[required] }

pub struct ReleaseNotesError implements IClone { pub: url ?string }
pub fn (_ &ReleaseNotesError) primary_message() string { return "Couldn't load release notes" }
pub fn (_ &ReleaseNotesError) severity() ErrorSeverity { return .error }
pub fn (failure &ReleaseNotesError) primary_action() ErrorAction {
	mut action := ErrorAction{kind: .dismiss}
	if url := failure.url { action = ErrorAction{kind: .link, label: 'View in Browser', url: url.clone()} }
	return action
}

pub fn notify_release_notes_failed_to_show(workspace &Handle, mut host Host) {
	host.show_error(workspace, ReleaseNotesError{url: host.release_notes_url()})
}

pub struct ReleaseNotesTask implements Owned {
	lease NativeLease @[required]
	workspace WeakHandle @[required]
	client Handle @[required]
	markdown_request Handle @[required]
	url string
}

pub fn view_release_notes_locally(mut app Application, workspace &Handle, mut host Host) {
	channel := host.channel()
	if channel in [.nightly, .dev] {
		if url := host.release_notes_url() { host.open_url(&url) }
		return
	}
	version := host.app_version()
	client := host.client()
	path := '/api/release_notes/v2/${channel.dev_name()}/${version.str()}'
	url := host.build_url(&client, &path)
	markdown := host.request_markdown_language(workspace)
	app.release_notes_tasks << ReleaseNotesTask{lease: host.spawn_task(.release_notes), workspace: workspace.downgrade(),
		client: client, markdown_request: markdown, url: url}
}

fn run_release_notes(task ReleaseNotesTask, mut host Host) {
	markdown := resolve_markdown(&task.markdown_request, mut host)
	run_release_notes_with_language(task, markdown, mut host)
}

fn resolve_markdown(request &Handle, mut host Host) ?Handle {
	mut result := ?Handle(none)
	if resolved := host.await_markdown_language(request) {
		result = resolved
	} else {
		message := err.msg()
		host.log_error(&message)
	}
	return result
}

fn run_release_notes_with_language(task ReleaseNotesTask, markdown ?Handle, mut host Host) {
	response := host.get_release_notes(&task.client, &task.url, true) or {
		message := err.msg()
		host.log_error(&message)
		notify_weak_failure(&task.workspace, mut host)
		return
	}
	// Rust intentionally ignores a read_to_end error and tries the partial body.
	body := host.read_response_body(response)
	if !utf8.validate(body.bytes.data, body.bytes.len) {
		notify_weak_failure(&task.workspace, mut host)
		return
	}
	parsed := json2.decode[ReleaseNotesBody](body.bytes.bytestr(), strict: true) or {
		notify_weak_failure(&task.workspace, mut host)
		return
	}
	build_release_notes(&task.workspace, markdown, parsed, mut host) or { notify_weak_failure(&task.workspace, mut host) }
}

fn workspace_project(workspace &WeakHandle, mut host Host) !Handle {
	strong := workspace.upgrade() or { return error('workspace no longer exists') }
	return host.project_for_workspace(&strong)
}

fn build_release_notes(workspace &WeakHandle, markdown ?Handle, body ReleaseNotesBody, mut host Host) ! {
	project := workspace_project(workspace, mut host)!
	registry := host.project_languages(&project)
	request := host.request_buffer(&project, markdown, false)
	buffer := host.await_buffer(&request)!
	host.edit_buffer(&buffer, body.release_notes)
	multibuffer := host.singleton_buffer(buffer, body.title)
	strong := workspace.upgrade() or { return error('workspace no longer exists') }
	host.begin_workspace_update(&strong)!
	editor := host.create_editor(multibuffer, project)
	preview := host.create_preview(.default_mode, editor, workspace.clone(), registry)
	host.add_item_to_active_pane(&strong, preview, none, true)
	host.notify(&strong)
}

fn notify_weak_failure(workspace &WeakHandle, mut host Host) {
	strong := workspace.upgrade() or {
		message := 'workspace no longer exists while showing release-notes error'
		host.log_error(&message)
		return
	}
	host.begin_workspace_update(&strong) or { message := err.msg(); host.log_error(&message); return }
	notify_release_notes_failed_to_show(&strong, mut host)
}
