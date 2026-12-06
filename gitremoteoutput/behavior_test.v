// vtest vflags: -ownership
module gitremoteoutput

fn test_action_names_and_fetch_styles() {
	mut log := MessageLog{}
	fetch := RemoteAction(Fetch{})
	assert fetch.name() == 'fetch'
	current := format_output(&fetch, RemoteCommandOutput{}, mut log)
	assert current.message == 'Fetch: Already up to date'
	assert current.style is Toast
	fetched := format_output(&fetch, RemoteCommandOutput{ stderr: 'updates' }, mut log)
	assert fetched.message == 'Synchronized with remotes'
	assert fetched.style is ToastWithLog
	remote := RemoteAction(Fetch{ remote: Remote{ name: 'origin' } })
	named := format_output(&remote, RemoteCommandOutput{ stderr: 'updates' }, mut log)
	assert named.message == 'Synchronized with origin'
}

fn test_pull_counts_fallbacks_and_other_statuses() {
	mut log := MessageLog{}
	action := RemoteAction(Pull{ remote: Remote{ name: 'origin' } })
	assert action.name() == 'pull'
	for item in [
		['Already up to date.\n', 'Pull: Already up to date'],
		['Updating abc..def\n 1 file changed\n', 'Received 1 file change from origin'],
		['Updating abc..def\n 2 files changed\n', 'Received 2 file changes from origin'],
		['Merge made by ort\n 0 files changed\n', 'Merged 0 file changes from origin'],
		['Merge made by ort\n invalid\n', 'Merged from origin'],
		['Updating abc..def\n', 'Fast forwarded from origin'],
		['Successfully rebased and updated refs\n', 'Successfully rebased from origin'],
		['misc', 'Successfully pulled from origin'],
	] {
		message := format_output(&action, RemoteCommandOutput{ stdout: item[0].clone() }, mut log)
		assert message.message == item[1]
	}
	assert log.errors.len == 2
}

fn test_all_remote_hint_types_and_link_punctuation() {
	for item in [
		['Create a pull request', 'Create Pull Request', 'create'],
		['Create pull request', 'Create Pull Request', 'create'],
		['create a merge request', 'Create Merge Request', 'create'],
		['View merge request', 'View Merge Request', 'view'],
	] {
		output := RemoteCommandOutput{ stderr: 'remote: ${item[0]} for branch\nremote:\nremote: https://example.com/pr/1.,)]>\n' }
		link := extract_pull_request_link(&output) or { panic('missing link') }
		assert link.label == item[1]
		assert link.url == 'https://example.com/pr/1'
		assert link.kind == if item[2] == 'view' {
			PullRequestLinkKind.view
		} else {
			PullRequestLinkKind.create
		}
	}
}

fn test_hint_resets_at_nonremote_line_and_latest_hint_wins() {
	reset := RemoteCommandOutput{ stderr: 'remote: Create a pull request\nnon-remote\nremote: https://example.com/pr/1\n' }
	assert extract_pull_request_link(&reset) == none
	replaced := RemoteCommandOutput{ stderr: 'remote: Create a pull request\nremote: View merge request https://example.com/pr/1' }
	link := extract_pull_request_link(&replaced) or { panic('missing link') }
	assert link.kind == .view
	assert link.label == 'View Merge Request'
}

fn test_push_styles_preserve_output_or_correct_link_action() {
	mut log := MessageLog{}
	action := RemoteAction(Push{ branch_name: 'topic', remote: Remote{ name: 'origin' } })
	assert action.name() == 'push'
	current := format_output(&action, RemoteCommandOutput{ stderr: 'Everything up-to-date\n' }, mut log)
	assert current.style is Toast
	created := format_output(&action, RemoteCommandOutput{ stderr: 'remote: Create a pull request https://example.com/new' }, mut log)
	assert created.message == 'Pushed topic to origin'
	if created.style is CreatePullRequest {
		assert created.style.fallback_url == 'https://example.com/new'
	} else {
		assert false
	}
	viewed := format_output(&action, RemoteCommandOutput{ stderr: 'remote: View merge request https://example.com/7' }, mut log)
	if viewed.style is OpenPullRequest {
		assert viewed.style.url == 'https://example.com/7'
	} else {
		assert false
	}
	logged := format_output(&action, RemoteCommandOutput{ stdout: 'out', stderr: 'err' }, mut log)
	if logged.style is ToastWithLog {
		assert logged.style.output.stdout == 'out'
		assert logged.style.output.stderr == 'err'
	} else {
		assert false
	}
}

fn test_url_https_preference_unicode_whitespace_and_line_semantics() {
	text := 'http://first https://second\u2003remaining'
	assert extract_url(&text) or { panic('missing') } == 'https://second'
	output := RemoteCommandOutput{ stderr: '\u2003remote: Create a pull request\r\n\u00a0remote: http://example.com/a\u2003rest\n' }
	assert (extract_pull_request_link(&output) or { panic('missing') }).url == 'http://example.com/a'
	cr := 'a\rb\r\nc\n'
	assert rust_lines(&cr) == ['a\rb', 'c']
}

fn test_u32_parse_bounds_and_last_empty_line() {
	for text in ['Updating\n-1 files\n', 'Updating\n4294967296 files\n', 'Updating\n1 file\n\n'] {
		get_changes(&RemoteCommandOutput{ stdout: text.clone() }) or { continue }
		assert false
	}
	assert get_changes(&RemoteCommandOutput{ stdout: 'Updating\n+4294967295 files\n' }) or { panic(err) } == u32(0xffffffff)
}
