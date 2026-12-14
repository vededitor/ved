// vtest vflags: -ownership
module gitlabhost

fn test_remote_groups_and_permalink() {
	provider := public_instance()
	remote_text := 'git@gitlab.com:group/subgroup/project.git'
	remote := provider.parse_remote_url(&remote_text) or { panic('remote') }
	assert remote.owner == 'group/subgroup' && remote.repo == 'project'
	assert provider.format_line_numbers(2, 5) == 'L2-5'
	link := provider.build_permalink(remote.clone(), BuildPermalinkParams{ sha: 'abc', path: 'README.md', selection: LineSelection{ start: 1, end: 4 } })
	assert link.text == 'https://gitlab.com/group/subgroup/project/-/blob/abc/README.md?plain=1#L2-5'
	branch := 'feature/a b'
	create := provider.build_create_pull_request_url(&remote, &branch) or { panic('url') }
	assert create.text.ends_with('merge_request%5Bsource_branch%5D=feature%2Fa%20b')
}

fn test_merge_request_patterns_and_overflow() {
	provider := public_instance()
	remote := ParsedGitRemote{ owner: 'group', repo: 'project' }
	for message in ['fix (!123)', 'Merge\nSee merge request group/project!123'] {
		pr := provider.extract_pull_request(&remote, &message) or { panic('pr') }
		assert pr.number == 123
	}
	for message in ['fix (!123) trailing', 'fix (!4294967296)', 'See merge request !123',
		'See merge request p!٣ See merge request p!123', 'See merge request p!123٣',
		'See merge request p!123!٣', 'fix (!123٣)', 'See merge request p!𑯰 See merge request p!123'] {
		assert provider.extract_pull_request(&remote, &message) == none
	}
	message := 'See merge request p!123²'
	assert (provider.extract_pull_request(&remote, &message) or { panic('Nd boundary') }).number == 123
}

fn fixture_send(request &HttpRequest) !HttpResponse {
	assert request.follow_redirects && request.headers['Content-Type'] == 'application/json'
	if request.url.contains('/repository/commits/') {
		assert request.url.contains('group%2Fsub%2Fproject')
		return HttpResponse{ status: 200, body: '{"author_email":"author@example.com"}'.bytes() }
	}
	assert request.url.ends_with('/avatar?email=author@example.com')
	return HttpResponse{ status: 200, body: '{"avatar_url":"https://secure.gravatar.com/a?old=1"}'.bytes() }
}

fn test_two_requests_and_retained_async_inputs() {
	provider := public_instance()
	owner := 'group/sub'
	repo := 'project'
	client := new_http_client(fixture_send)
	task := provider.commit_author_avatar_url(&owner, &repo, 'sha', none, client.clone())
	assert client.strong_count() == 2
	result := task.run() or { panic(err) }
	assert (result.url or { panic('avatar') }).text == 'https://secure.gravatar.com/a?s=128'
}

fn bad_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 404, body: 'missing'.bytes() }
}

fn test_errors_and_self_hosted_detection() {
	remote := 'git@my-gitlab.example:group/project.git'
	provider := from_remote_url(&remote) or { panic(err) }
	assert provider.name() == 'GitLab Self-Hosted'
	owner := 'group'
	repo := 'project'
	client := new_http_client(bad_send)
	task := provider.commit_author_avatar_url(&owner, &repo, 'sha', none, client)
	if _ := task.run() {
		assert false
	} else {
		assert err.msg().contains('status error 404')
	}
}
