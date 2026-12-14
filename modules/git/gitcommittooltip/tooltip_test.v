module gitcommittooltip

import sync.arc

fn fake_format(timestamp i64, style &string) string { return *style + ':' + timestamp.str() }

fn fake_path(path &string) !string {
	if path.starts_with('/') || path.len == 0 { return error('not a repository-relative path') }
	return path.clone()
}

fn fake_author(blame &BlameEntry) !i64 {
	return blame.author_time or { return error('missing time') }
}

fn fake_avatar(_ u64, remote &GitRemote, sha &string, email ?string) ?string {
	if email == none { return none }
	return remote.repository_url + '/avatar/' + *sha
}

fn test_tag_chips_preserve_overflow_and_empty_state() {
	empty := []string{}
	assert commit_tag_chips(&empty) == none
	tags := ['v1', 'v2', 'v3', 'v4']
	chips := commit_tag_chips(&tags) or { panic('missing chips') }
	assert chips.visible == ['v1', 'v2'] && chips.hidden == ['v3', 'v4']
	assert chips.overflow_label == '+2' && chips.max_width_fraction == 0.6
	pair := ['one', 'two']
	two := commit_tag_chips(&pair) or { panic('missing chips') }
	assert two.overflow_label == '' && two.hidden.len == 0
}

fn test_avatar_guard_cache_key_sizes_and_async_asset_lifetime() {
	sha := 'abcdef012345'
	remote := GitRemote{ host_name: 'github.com', repository_url: 'https://example.com', supports_avatars: true }
	mut runtime := Runtime{}
	missing := new_avatar(&sha, none, &remote).size(AbsoluteLength{ value: 1, unit: .rems })
	missing_view := missing.render(mut runtime)
	assert missing_view.fallback && missing_view.fallback_size_pixels or { f32(0) } == 18
	assert runtime.asset_requests.len == 0
	avatar := new_avatar(&sha, 'mail@example.com', &remote)
	assert avatar.avatar(mut runtime) == none
	assert runtime.asset_requests.len == 1
	client := arc.new(HttpClient{ avatar_url: fake_avatar })
	asset := new_avatar_asset(remote.clone(), sha.clone(), 'mail@example.com')
	same_key := new_avatar_asset(remote.clone(), sha.clone(), 'different@example.com')
	assert asset.hash() == same_key.hash()
	task := load(asset.clone(), client.clone())
	assert client.strong_count() == 2
	url := task.run() or { panic('no avatar') }
	assert client.strong_count() == 1
	runtime.complete_asset(&asset, url.clone())
	assert avatar.avatar(mut runtime) or { '' } == url
	assert runtime.asset_requests.len == 1
	details := CommitDetails{ sha: sha.clone(), author_email: 'mail@example.com', message: ParsedCommitMessage{ remote: remote.clone() } }
	borrowed := avatar_from_details(&details)
	assert (borrowed.avatar(mut runtime) or { '' }) == url
	loaded_view := borrowed.render(mut runtime)
	assert !loaded_view.fallback && (loaded_view.url or { '' }) == url
	assert retains_remote_url(&details)

	unsupported := GitRemote{ host_name: 'unsupported' }
	other := new_avatar(&sha, 'mail', &unsupported)
	assert other.avatar(mut runtime) == none && runtime.asset_requests.len == 1
	missing_client := arc.new(HttpClient{})
	missing_task := load(asset.clone(), missing_client.clone())
	assert missing_task.run() == none && missing_client.strong_count() == 1
}

fn test_tooltip_render_message_summary_and_actions() {
	repo := arc.new(Repository{ id: 1 })
	workspace := arc.new(Workspace{ id: 2 })
	mut runtime := Runtime{ format_timestamp: fake_format }
	tooltip := new_tooltip(CommitDetails{
		sha:          '1234567abcdef'
		author_name:  'Ada'
		author_email: 'a@b'
		commit_time:  42
		message:      ParsedCommitMessage{ message: 'Subject　 \nbody', pull_request: PullRequest{ number: 9, url: 'https://pr/9' } }
		tag_names:    ['v1']
	},
		repo.clone(), workspace.downgrade())
	view := tooltip.render(mut runtime)
	assert view.author == 'Ada' && view.author_email == 'a@b' && view.short_sha == '1234567'
	assert view.message_max_height == 275 && view.message_fallback == ''
	assert view.absolute_timestamp == 'MediumAbsolute:42'
	assert view.commit_summary.subject == 'Subject' && !view.commit_summary.has_parent
	view.dispatch(.pull_request, mut runtime)
	view.dispatch(.commit_sha, mut runtime)
	view.dispatch(.copy_sha, mut runtime)
	view.dispatch(.mouse_move, mut runtime)
	view.dispatch(.left_mouse_down, mut runtime)
	assert runtime.open_urls == ['https://pr/9']
	assert runtime.open_commits[0].sha == '1234567abcdef'
	assert runtime.clipboard == ['1234567abcdef']
	assert runtime.propagation_stops == 4
	assert repo.strong_count() == 3
	assert workspace.strong_count() == 1
	assert tooltip.markdown.strong_count() == 2
	assert tooltip.scroll_handle.strong_count() == 2 && arc.ptr_eq(&tooltip.scroll_handle, &view.scroll_handle)
}

fn test_blame_defaults_timestamp_errors_and_utf8_sha_boundary() {
	repo := arc.new(Repository{ id: 1 })
	workspace := arc.new(Workspace{ id: 2 })
	mut runtime := Runtime{ now_utc: 123, format_timestamp: fake_format, parse_author_time: fake_author, parse_repo_path: fake_path }
	blame := BlameEntry{ sha: '1234567', committer_time: i64(9223372036854775807), filename: 'src/file.v' }
	tooltip := blame_entry(&blame, none, [], repo.clone(), workspace.downgrade(), &runtime)
	assert tooltip.commit.author_name == '<no name>' && tooltip.commit.author_email == ''
	assert tooltip.commit.commit_time == 123 && tooltip.reveal_file or { '' } == 'src/file.v'
	view := tooltip.render(mut runtime)
	assert view.short_sha == '1234567' && view.message_fallback == '<no commit message>'
	style := 'Relative'
	assert blame_entry_timestamp(&blame, &style, &runtime) == 'Error parsing date'
	dated := BlameEntry{ author_time: i64(9) }
	assert blame_entry_timestamp(&dated, &style, &runtime) == 'Relative:9'
	unicode_tooltip := new_tooltip(CommitDetails{ sha: '123456éz' }, repo.clone(), workspace.downgrade())
	unicode_view := unicode_tooltip.render(mut runtime)
	assert unicode_view.short_sha == '123456éz'
}

fn test_boundary_notice_state_and_workspace_access() {
	repo := arc.new(Repository{ id: 1 })
	workspace := arc.new(Workspace{ id: 2 })
	mut runtime := Runtime{}
	idle := shallow_boundary_notice(repo.clone(), workspace.downgrade(), &runtime) or { panic('missing notice') }
	assert idle.can_fetch && !idle.button_disabled && idle.avatar_width == 18
	assert idle.button_label == 'Fetch Missing History'
	assert workspace.strong_count() == 1
	runtime.repository_states[1] = .in_progress
	busy := shallow_boundary_notice(repo.clone(), workspace.downgrade(), &runtime) or { panic('missing notice') }
	assert busy.button_label == 'Fetching…' && busy.button_disabled
	collab := arc.new(Workspace{ id: 3, is_via_collab: true })
	before_collab := repo.strong_count()
	remote := shallow_boundary_notice(repo.clone(), collab.downgrade(), &runtime) or { panic('missing notice') }
	assert !remote.can_fetch && repo.strong_count() == before_collab
	runtime.repository_states[1] = .unshallowed
	assert shallow_boundary_notice(repo.clone(), workspace.downgrade(), &runtime) == none
}

fn dead_workspace() arc.Weak[Workspace] {
	workspace := arc.new(Workspace{ id: 99 })
	return workspace.downgrade()
}

fn test_fetch_askpass_success_errors_cancellation_and_expiry() {
	repo := arc.new(Repository{ id: 1 })
	workspace := arc.new(Workspace{ id: 2 })
	mut runtime := Runtime{}
	task := fetch_unshallow(repo.clone(), workspace.downgrade(), mut runtime)
	assert runtime.fetch_started == [u64(1)] && runtime.window_refreshes == 1
	reply := arc.new(PromptReply{ id: 4 })
	cancel := arc.new(Cancellation{ id: 5 })
	assert task.askpass('Password:', reply.clone(), cancel.clone(), mut runtime)
	assert runtime.askpass_requests[0].title == 'git fetch --unshallow'
	assert reply.strong_count() == 2 && cancel.strong_count() == 2
	task.complete(FetchResult{}, mut runtime) or { panic(err) }
	assert runtime.window_refreshes == 2 && runtime.toasts[0].message == 'Fetched the missing commit history'
	assert repo.strong_count() == 1 && workspace.strong_count() == 1
	ready := fetch_unshallow(repo.clone(), workspace.downgrade(), mut runtime)
	ready.complete(FetchResult{ canceled: true }, mut runtime) or { panic(err) }
	assert runtime.fetch_started.len == 1 && runtime.window_refreshes == 2
	runtime.repository_states[1] = .idle
	failing := fetch_unshallow(repo.clone(), workspace.downgrade(), mut runtime)
	failing.complete(FetchResult{ error_message: 'remote failed'.clone() }, mut runtime) or { assert err.msg() == 'git fetch --unshallow failed' }
	assert runtime.toasts.last().error && runtime.toasts.last().operation == 'fetch --unshallow' && runtime.toasts.last().message == 'remote failed'
	runtime.repository_states[1] = .idle
	cancelled := fetch_unshallow(repo.clone(), workspace.downgrade(), mut runtime)
	cancelled.complete(FetchResult{ canceled: true }, mut runtime) or { assert err.msg() == 'git fetch --unshallow failed' }
	runtime.repository_states[1] = .idle
	before := runtime.toasts.len
	expired := fetch_unshallow(repo.clone(), dead_workspace(), mut runtime)
	expired.complete(FetchResult{ error_message: 'ignored after workspace drop' }, mut runtime) or { panic(err) }
	assert runtime.toasts.len == before && repo.strong_count() == 1 && workspace.strong_count() == 1
}

fn retains_remote_url(details &CommitDetails) bool {
	if details.message != none {
		if details.message.remote != none {
			return details.message.remote.repository_url == 'https://example.com'
		}
	}
	return false
}
