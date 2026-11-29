// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from git_panel.rs:4982-5526.
module gitpanel

import encoding.utf8

pub fn (mut p GitPanel) get_fetch_options(mut cx PanelContext) ?u64 {
	repo := p.active_repository or { return none }
	return p.queue_operation(OperationContinuation{ kind: 'fetch_options', repo_id: repo.id, remote_kind: .fetch, phase: 'list' }, HostEffect{
		kind:     'repository.get_remotes'
		repo_id:  repo.id
		flag:     false
		metadata: {
			'branch': 'none'
		}
	}, mut cx)
}

pub fn (mut p GitPanel) fetch(is_fetch_all bool, mut cx PanelContext) {
	if !p.can_push_and_pull() { return }
	repo := p.active_repository or { return }
	if !p.start_remote_operation(.fetch, mut cx) { return }
	cx.emit(HostEffect{ kind: 'telemetry', message: 'Git Fetched' })
	if is_fetch_all {
		p.dispatch_remote(OperationContinuation{ kind: 'remote', repo_id: repo.id, remote_kind: .fetch, fetch_option: FetchOptions{ kind: 'all' } }, mut cx)
	} else {
		id := p.get_fetch_options(mut cx) or {
			p.clear_remote_operation(mut cx)
			return
		}
		if original := operation_snapshot(&p, id) {
			mut request := original.clone()
			request.kind = 'remote'
			p.ops.requests[id] = request
		}
	}
}

pub fn (mut p GitPanel) complete_fetch_remotes(request_id u64, remotes []Remote, failure ?string, mut cx PanelContext) {
	original := operation_snapshot(&p, request_id) or { return }
	if original.remote_kind != .fetch || original.phase != 'list' { return }
	p.ops.requests.delete(request_id)
	if message := failure {
		cx.emit(HostEffect{ kind: 'log.error', message: message.clone() })
		if original.kind == 'remote' { p.clear_remote_operation(mut cx) }
		return
	}
	mut request := original.clone()
	request.phase = 'pick'
	mut choices := []string{}
	for remote in remotes {
		request.fetch_options << FetchOptions{ remote: remote.clone() }
		choices << remote.name.clone()
	}
	if remotes.len > 1 {
		request.fetch_options << FetchOptions{ kind: 'all' }
		choices << 'All Remotes'
	}
	p.queue_operation(request, HostEffect{ kind: 'picker.prompt', message: 'Pick which remote to fetch', choices: choices }, mut cx)
}

pub fn (mut p GitPanel) complete_fetch_pick(request_id u64, selection ?int, mut cx PanelContext) ?FetchOptions {
	original := operation_snapshot(&p, request_id) or { return none }
	if original.remote_kind != .fetch || original.phase != 'pick' { return none }
	p.ops.requests.delete(request_id)
	index := selection or {
		if original.kind == 'remote' { p.clear_remote_operation(mut cx) }
		return none
	}
	if index < 0 || index >= original.fetch_options.len {
		if original.kind == 'remote' { p.clear_remote_operation(mut cx) }
		return none
	}
	option := original.fetch_options[index].clone()
	if original.kind == 'remote' {
		mut request := original.clone()
		request.fetch_option = option.clone()
		p.dispatch_remote(request, mut cx)
	}
	return option
}

pub fn (mut p GitPanel) git_clone(repo string, mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'clone.clone_and_open', workspace_id: p.workspace.id, message: repo })
}

pub fn (mut p GitPanel) git_init(mut cx PanelContext) {
	mut paths := []string{}
	for tree in p.project.worktrees {
		if tree.visible && !tree.is_single_file { paths << tree.abs_path.clone() }
	}
	if paths.len == 0 {
		cx.emit(HostEffect{ kind: 'window.prompt', message: 'Unable to initialize a git repository', detail: 'Open a directory first', choices: ['OK'] })
		return
	}
	request := OperationContinuation{ kind: 'git_init', worktree_paths: paths.clone() }
	if paths.len == 1 {
		p.dispatch_git_init(paths[0].clone(), mut cx)
	} else {
		// Strip the home directory by path component, keeping the original
		// absolute paths for the selected worktree's git_init request.
		mut display_paths := []string{}
		home_directory := cx.home_directory.trim_right('/\\')
		for path in paths {
			if home_directory.len > 0 && path == home_directory {
				display_paths << '~'
			} else if home_directory.len > 0 && (path.starts_with(home_directory + '/') || path.starts_with(home_directory + '\\')) {
				display_paths << '~' + path[home_directory.len..]
			} else {
				display_paths << path.clone()
			}
		}
		p.queue_operation(request, HostEffect{ kind: 'picker.prompt', message: 'Where would you like to initialize this git repository?', choices: display_paths }, mut cx)
	}
}

pub fn (mut p GitPanel) complete_git_init_pick(request_id u64, selection ?int, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'git_init' { return }
	p.ops.requests.delete(request_id)
	index := selection or { return }
	if index >= 0 && index < request.worktree_paths.len {
		p.dispatch_git_init(request.worktree_paths[index].clone(), mut cx)
	}
}

fn (mut p GitPanel) dispatch_git_init(path string, mut cx PanelContext) {
	p.queue_operation(OperationContinuation{ kind: 'git_init_result' }, HostEffect{ kind: 'project.git_init', paths: [path], message: cx.settings.fallback_branch_name.clone() }, mut cx)
}

pub fn (mut p GitPanel) complete_git_init(request_id u64, failure ?string, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'git_init_result' { return }
	p.ops.requests.delete(request_id)
	if message := failure { p.show_error_toast('init', message.clone(), mut cx) }
}

pub fn (mut p GitPanel) pull(rebase bool, mut cx PanelContext) {
	if !p.can_push_and_pull() { return }
	repo := p.active_repository or { return }
	branch := repo.branch or { return }
	if !p.start_remote_operation(.pull, mut cx) { return }
	cx.emit(HostEffect{ kind: 'telemetry', message: 'Git Pulled' })
	id := p.get_remote(false, false, mut cx) or {
		p.show_error_toast('pull', err.msg(), mut cx)
		p.clear_remote_operation(mut cx)
		return
	}
	if old := operation_snapshot(&p, id) {
		mut request := old.clone()
		request.kind = 'remote'
		request.remote_kind = .pull
		request.branch = if branch.upstream == none { branch.name.clone() } else { '' }
		request.rebase = rebase
		p.ops.requests[id] = request
	}
}

pub fn (mut p GitPanel) push(force_push bool, select_remote bool, mut cx PanelContext) {
	if !p.can_push_and_pull() { return }
	repo := p.active_repository or { return }
	branch := repo.branch or { return }
	if !p.start_remote_operation(.push, mut cx) { return }
	cx.emit(HostEffect{ kind: 'telemetry', message: 'Git Pushed' })
	mut option := ''
	mut upstream_branch := branch.name.clone()
	if force_push {
		option = 'force'
	} else if upstream := operation_upstream_snapshot(&branch) {
		if upstream.tracking == .gone { option = 'set_upstream' }
	} else {
		option = 'set_upstream'
	}
	if upstream := operation_upstream_snapshot(&branch) {
		if upstream.tracking == .tracked && upstream.branch_name.len > 0 {
			upstream_branch = upstream.branch_name.clone()
		}
	}
	id := p.get_remote(select_remote, true, mut cx) or {
		p.show_error_toast('push', err.msg(), mut cx)
		p.clear_remote_operation(mut cx)
		return
	}
	if old := operation_snapshot(&p, id) {
		mut request := old.clone()
		request.kind = 'remote'
		request.remote_kind = .push
		request.branch = branch.name.clone()
		request.upstream_branch = upstream_branch
		request.push_option = option
		p.ops.requests[id] = request
	}
}

// Only configuration in the owning repository is requested. This is an
// external git_config call; the placeholder never executes Git.
pub fn (mut p GitPanel) add_safe_directory(mut cx PanelContext) {
	repo := p.active_repository or { return }
	// Rust Path::to_str rejects non-UTF-8 worktree paths.
	if !utf8.validate_str(repo.work_directory_abs_path) { return }
	cx.emit(HostEffect{
		kind:    'project.git_config'
		repo_id: repo.id
		paths:   [repo.work_directory_abs_path.clone()]
		choices: [
			'--global',
			'--add',
			'safe.directory',
			repo.work_directory_abs_path.clone(),
		]
	})
}

pub fn (p &GitPanel) create_pull_request(mut cx PanelContext) {
	url := p.create_pull_request_url() or {
		p.show_error_toast('create pull request', err.msg(), mut cx)
		return
	}
	cx.emit(HostEffect{ kind: 'app.open_url', message: url })
}

// Select the source branch and remote before asking the external hosting
// registry. Used by both CreatePullRequest and the post-push toast.
pub fn (p &GitPanel) create_pull_request_url() !string {
	repo := p.active_repository or { return error('No active repository') }
	branch := repo.branch or { return error('No active branch') }
	upstream := branch.upstream or { return error('No remote configured for repository') }
	if upstream.tracking != .tracked || upstream.branch_name.len == 0 {
		return error('No remote configured for repository')
	}
	mut selected := ?string(none)
	if upstream.remote_name == 'upstream' {
		if url := repo.remote_upstream_url { selected = url.clone() }
	} else if upstream.remote_name.len > 0 {
		if url := repo.remote_origin_url { selected = url.clone() }
	}
	if selected == none {
		if url := repo.remote_origin_url { selected = url.clone() }
	}
	if selected == none {
		if url := repo.remote_upstream_url { selected = url.clone() }
	}
	remote_url := selected or { return error('No remote configured for repository') }
	return p.hosting_provider_pull_request_url(remote_url, upstream.branch_name.clone())!
}

// Placeholder for GitHostingProviderRegistry::parse_git_remote_url and
// provider.build_create_pull_request_url. The host supplies the exact result
// keyed by remote URL and source branch. A missing adapter is explicit.
fn (p &GitPanel) hosting_provider_pull_request_url(remote_url string, source_branch string) !string {
	key := '${remote_url}\n${source_branch}'
	if url := p.ops.provider_pull_request_urls[key] {
		if url.len == 0 { return error('Unable to construct pull request URL') }
		return url.clone()
	}
	return error('Unsupported remote URL or missing hosting provider adapter: ${remote_url}')
}

pub fn (p &GitPanel) askpass_delegate(operation string) AskPassDelegate {
	return AskPassDelegate{ operation: operation, workspace_id: p.workspace.id }
}

// The external process invokes this only when it actually needs credentials.
// request_id links the response sender and cancellation token to the modal.
pub fn (delegate &AskPassDelegate) request(prompt string, request_id u64, mut cx PanelContext) {
	if !cx.window_alive || !cx.workspace_alive { return }
	cx.emit(HostEffect{ kind: 'workspace.askpass_modal', workspace_id: delegate.workspace_id, request_id: request_id, message: delegate.operation.clone(), detail: prompt })
}

pub fn (p &GitPanel) can_push_and_pull() bool { return !p.project.is_via_collab }

pub fn (mut p GitPanel) start_remote_operation(kind RemoteOperationKind, mut cx PanelContext) bool {
	if p.pending_remote_operation != none { return false }
	p.pending_remote_operation = kind
	cx.notify()
	return true
}

pub fn (mut p GitPanel) clear_remote_operation(mut cx PanelContext) {
	p.pending_remote_operation = none
	cx.notify()
}

pub fn (mut p GitPanel) get_remote(always_select bool, is_push bool, mut cx PanelContext) !u64 {
	repo := p.active_repository or { return error('No active repository') }
	mut branch_name := ''
	if !always_select {
		branch := repo.branch or { return error('No active branch') }
		branch_name = branch.name.clone()
	}
	return p.queue_operation(OperationContinuation{ kind: 'remote_selection', repo_id: repo.id, phase: 'list' }, HostEffect{
		kind:     'repository.get_remotes'
		repo_id:  repo.id
		flag:     is_push
		message:  branch_name
		metadata: {
			'branch_is_none': always_select.str()
		}
	}, mut cx)
}

pub fn (mut p GitPanel) complete_remote_list(request_id u64, remotes []Remote, failure ?string, mut cx PanelContext) {
	original := operation_snapshot(&p, request_id) or { return }
	if original.kind !in ['remote', 'remote_selection'] || original.phase != 'list' { return }
	p.ops.requests.delete(request_id)
	if message := failure {
		p.show_error_toast(match original.remote_kind {
			.fetch { 'fetch' }
			.pull { 'pull' }
			.push { 'push' }
		}, message.clone(), mut cx)
		if original.kind == 'remote' { p.clear_remote_operation(mut cx) }
		return
	}
	mut request := original.clone()
	request.phase = 'pick'
	request.remotes = remotes.clone()
	mut choices := []string{}
	for remote in remotes { choices << remote.name.clone() }
	// The source uses this wording for both pull and push.
	p.queue_operation(request, HostEffect{ kind: 'picker.prompt', message: 'Pick which remote to push to', choices: choices }, mut cx)
}

pub fn (mut p GitPanel) complete_remote_pick(request_id u64, selection ?int, mut cx PanelContext) ?Remote {
	original := operation_snapshot(&p, request_id) or { return none }
	if original.kind !in ['remote', 'remote_selection'] || original.phase != 'pick' { return none }
	p.ops.requests.delete(request_id)
	index := selection or {
		if original.kind == 'remote' {
			if original.remote_kind == .push {
				p.show_error_toast('push', 'No remote available to push to. Add a remote to be able to publish changes.', mut cx)
			}
			p.clear_remote_operation(mut cx)
		}
		return none
	}
	if index < 0 || index >= original.remotes.len {
		if original.kind == 'remote' { p.clear_remote_operation(mut cx) }
		return none
	}
	remote := original.remotes[index].clone()
	if original.kind == 'remote' {
		mut request := original.clone()
		request.remote = remote.clone()
		p.dispatch_remote(request, mut cx)
	}
	return remote
}

fn (mut p GitPanel) dispatch_remote(original OperationContinuation, mut cx PanelContext) {
	mut request := original.clone()
	request.phase = 'execute'
	mut metadata := map[string]string{}
	mut operation := ''
	match request.remote_kind {
		.fetch {
			operation = 'fetch'
			metadata['fetch_kind'] = request.fetch_option.kind.clone()
			metadata['remote'] = request.fetch_option.remote.name.clone()
			metadata['askpass_operation'] = 'git fetch'
		}
		.pull {
			operation = 'pull'
			metadata['branch'] = request.branch.clone()
			metadata['branch_is_none'] = (request.branch.len == 0).str()
			metadata['remote'] = request.remote.name.clone()
			metadata['rebase'] = request.rebase.str()
			metadata['askpass_operation'] = 'git pull ${request.remote.name}'
		}
		.push {
			operation = 'push'
			metadata['branch'] = request.branch.clone()
			metadata['upstream_branch'] = request.upstream_branch.clone()
			metadata['remote'] = request.remote.name.clone()
			metadata['push_option'] = request.push_option.clone()
			metadata['askpass_operation'] = 'git push ${request.remote.name}'
		}
	}
	p.queue_operation(request.clone(), HostEffect{ kind: 'repository.' + operation, repo_id: request.repo_id, metadata: metadata }, mut cx)
}

pub fn (mut p GitPanel) complete_remote_operation(request_id u64, output RemoteCommandOutput, failure ?string, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'remote' || request.phase != 'execute' { return }
	p.ops.requests.delete(request_id)
	mut remote := ?Remote(none)
	if request.remote_kind == .fetch {
		if request.fetch_option.kind == 'remote' { remote = request.fetch_option.remote.clone() }
	} else {
		remote = request.remote.clone()
	}
	action := RemoteAction{ kind: request.remote_kind, remote: remote, branch: request.branch.clone() }
	if message := failure {
		p.show_error_toast(action.name(), message.clone(), mut cx)
	} else {
		p.show_remote_output(action, output, mut cx)
	}
	// The Rust on_drop guard clears this on success, failure AND cancellation.
	p.clear_remote_operation(mut cx)
}

pub fn (mut p GitPanel) cancel_remote_operation(request_id u64, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'remote' { return }
	p.ops.requests.delete(request_id)
	cx.cancel_task(request_id)
	p.clear_remote_operation(mut cx)
}
