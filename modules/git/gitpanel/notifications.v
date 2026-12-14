// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from git_panel.rs:6613-6805.
module gitpanel

import modules.git.gitnotifications
import json2
import modules.network.protoerror

pub fn (p &GitPanel) show_error_toast(action string, message string, mut cx PanelContext) {
	failure := protoerror.untyped(message, [])
	p.show_git_error(action, &failure, mut cx)
}

pub fn (p &GitPanel) show_git_error(action string, failure &protoerror.AnyError, mut cx PanelContext) {
	if !p.workspace.alive || !cx.workspace_alive { return }
	toast := gitnotifications.show_error_toast(action, failure) or { return }
	cx.emit(HostEffect{
		kind: 'workspace.defer_toast'
		workspace_id: p.workspace.id
		message: toast.title.clone()
		flag: true
		metadata: {
			'icon': 'x_circle'
			'icon_size': 'small'
			'icon_color': 'error'
			'label': 'View Log'
			'action': 'remote_output.open_log'
			'operation': toast.operation.clone()
			'output': toast.message.clone()
		}
	})
}

pub fn (mut p GitPanel) show_git_job_queue(mut cx PanelContext) {
	repo := p.active_repository or {
		if p.workspace.alive {
			cx.emit(HostEffect{ kind: 'workspace.defer_toast', workspace_id: p.workspace.id, message: 'No active repository', flag: true })
		}
		return
	}
	p.queue_operation(OperationContinuation{ kind: 'job_queue', repo_id: repo.id, message: p.ops.queue_json.clone(), detail: 'Git Job Queue: ${repo.work_directory_abs_path}' }, HostEffect{
		kind:     'git_runtime_diagnostics.gather'
		repo_id:  repo.id
		metadata: {
			'language':   'JSON'
			'background': 'true'
		}
	}, mut cx)
}

pub fn (mut p GitPanel) complete_git_job_queue(request_id u64, diagnostics string, failure ?string, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'job_queue' { return }
	p.ops.requests.delete(request_id)
	// Runtime diagnostics are best effort. An error is logged and produces an
	// empty section; it must never prevent showing the queue dump.
	if message := failure { cx.emit(HostEffect{ kind: 'log.error', message: message.clone() }) }
	mut combined := json2.decode[json2.Any](request.message) or { json2.Any(map[string]json2.Any{}) }
	if combined is map[string]json2.Any {
		diag := json2.decode[map[string]json2.Any](diagnostics) or { map[string]json2.Any{} }
		if diag.len > 0 {
			mut object := combined.as_map()
			object['runtime_diagnostics'] = diag
			combined = object.move()
		}
	}
	text := json2.encode(combined, prettify: true)
	cx.emit(HostEffect{
		kind:         'workspace.open_generated_buffer'
		workspace_id: p.workspace.id
		message:      request.detail.clone()
		text:         text
		metadata:     {
			'language':          'JSON'
			'capability':        'read_write'
			'singleton':         'true'
			'breadcrumb_header': request.detail.clone()
			'mouse_wheel_zoom':  'false'
			'active':            'true'
		}
	})
}

pub fn (p &GitPanel) show_commit_message_error(message string, mut cx PanelContext) {
	if p.workspace.alive && cx.workspace_alive {
		cx.emit(HostEffect{ kind: 'workspace.show_error', workspace_id: p.workspace.id, message: 'Failed to generate commit message: ${message}' })
	}
}

pub fn (mut p GitPanel) show_remote_output(action RemoteAction, info RemoteCommandOutput, mut cx PanelContext) {
	if !p.workspace.alive || !cx.workspace_alive { return }
	mut metadata := {
		'icon':           'git_branch'
		'icon_color':     'muted'
		'dismiss_button': 'true'
		'operation':      action.name()
	}
	match info.style {
		'create_pull_request' {
			metadata['label'] = info.label.clone()
			metadata['action'] = 'remote_output.create_pull_request'
			metadata['fallback_url'] = info.url.clone()
			// URL selection happens when the button is pressed, so the latest
			// hosting-provider snapshot and current branch are used then.
		}
		'open_pull_request' {
			metadata['label'] = info.label.clone()
			metadata['action'] = 'app.open_url'
			metadata['url'] = info.url.clone()
		}
		else {
			if action.kind == .push {
				// If remote output contains no parsed URL, dispatch the generic
				// action when clicked rather than constructing a guessed URL.
				metadata['label'] = 'Create Pull Request'
				metadata['action'] = 'create_pull_request'
			} else if info.style == 'toast_with_log' {
				metadata['label'] = 'View Log'
				metadata['action'] = 'remote_output.open_log'
				metadata['output'] = 'stdout:\n${info.stdout}\nstderr:\n${info.stderr}'
			}
		}
	}
	cx.emit(HostEffect{ kind: 'workspace.toggle_status_toast', workspace_id: p.workspace.id, message: info.message.clone(), metadata: metadata })
}

pub fn (p &GitPanel) open_remote_output_pull_request(fallback_url string, mut cx PanelContext) {
	// Prefer the URL from the hosting provider, matching CreatePullRequest;
	// only fall back to the link printed by the remote.
	url := p.create_pull_request_url() or { fallback_url.clone() }
	cx.emit(HostEffect{ kind: 'app.open_url', message: url })
}

pub fn (p &GitPanel) open_remote_output_log(operation string, output string, mut cx PanelContext) {
	if !p.workspace.alive || !cx.workspace_alive { return }
	log := gitnotifications.open_output(&operation, &output)
	cx.emit(HostEffect{
		kind: 'workspace.open_generated_buffer'
		workspace_id: p.workspace.id
		message: log.title.clone()
		text: log.text.clone()
		metadata: {
			'capability': 'read_only'
			'read_only': 'true'
			'pane': 'center'
		}
	})
}

pub fn (p &GitPanel) can_commit() bool {
	return (p.has_staged_changes() || p.has_tracked_changes()) && !p.has_unstaged_conflicts()
}

pub fn (p &GitPanel) can_stage_all() bool { return p.has_unstaged_changes() }

pub fn (p &GitPanel) can_unstage_all() bool { return p.has_staged_changes() }
