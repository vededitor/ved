// vtest vflags: -ownership
module bitbucketprovider

import sync.arc

fn hosted() Bitbucket {
	remote := 'git@bitbucket.example.com:scm/team/repo.git'
	return from_remote_url(&remote) or { panic(err) }
}

fn test_remote_paths_and_scm_prefix() {
	provider := hosted()
	assert provider.is_self_hosted() && provider.supports_avatars()
	for source in ['git@bitbucket.example.com:scm/team/repo.git',
		'https://bitbucket.example.com/scm/team/repo.git.git'] {
		remote := provider.parse_remote_url(&source) or { panic('remote') }
		assert remote.owner == 'team' && remote.repo == 'repo'
	}
	just_scm := 'git@bitbucket.example.com:scm/repo.git'
	assert (provider.parse_remote_url(&just_scm) or { panic('scm') }).owner == 'scm'
	nested := 'git@bitbucket.example.com:scm/team/nested/repo.git'
	assert (provider.parse_remote_url(&nested) or { panic('nested') }).owner == 'team/nested'
	wrong := 'git@other.test:team/repo'
	assert provider.parse_remote_url(&wrong) == none
	public_remote := 'git@bitbucket.org:team/repo'
	if _ := from_remote_url(&public_remote) {
		assert false
	}
}

fn test_public_and_self_hosted_permalink_rules() {
	public := public_instance()
	private := hosted()
	remote := ParsedGitRemote{ owner: 'team', repo: 'repo' }
	assert public.name() == 'Bitbucket' && !public.is_self_hosted()
	assert public.build_commit_permalink(&remote, BuildCommitPermalinkParams{ sha: 'abc' }).text == 'https://bitbucket.org/team/repo/commits/abc'
	assert private.build_commit_permalink(&remote, BuildCommitPermalinkParams{ sha: 'abc' }).text == 'https://bitbucket.example.com/projects/team/repos/repo/commits/abc'
	params := BuildPermalinkParams{ sha: 'abc', path: 'dir/a b.rs', selection: LineSelection{ start: 1, end: 3 } }
	public_link := public.build_permalink(remote.clone(), params)
	assert public_link.text == 'https://bitbucket.org/team/repo/src/abc/dir/a%20b.rs#lines-2:4'
	private_link := private.build_permalink(remote.clone(), BuildPermalinkParams{ sha: 'abc', path: 'file.rs', selection: LineSelection{ start: 2, end: 2 } })
	assert private_link.text == 'https://bitbucket.example.com/projects/team/repos/repo/browse/file.rs?at=abc#3'
	assert private.format_line_numbers(2, 4) == '2-4'
}

fn test_branch_query_percent_encoding() {
	public := public_instance()
	private := hosted()
	remote := ParsedGitRemote{ owner: 'team', repo: 'repo' }
	branch := 'feature/a b&c'
	assert (public.build_create_pull_request_url(&remote, &branch) or { panic('public') }).text == 'https://bitbucket.org/team/repo/pull-requests/new?source=feature%2Fa%20b%26c'
	assert (private.build_create_pull_request_url(&remote, &branch) or { panic('private') }).text == 'https://bitbucket.example.com/projects/team/repos/repo/compare/commits?sourceBranch=refs%2Fheads%2Ffeature%2Fa%20b%26c'
}

fn test_first_match_and_first_line_pull_requests() {
	provider := public_instance()
	private := hosted()
	remote := ParsedGitRemote{ owner: 'team', repo: 'repo' }
	message := 'merge (pull request #123) trailing (pull request #456)\nsecond'
	pr := provider.extract_pull_request(&remote, &message) or { panic('pr') }
	assert pr.number == 123 && pr.url.text == 'https://bitbucket.org/team/repo/pull-requests/123'
	assert (private.extract_pull_request(&remote, &message) or { panic('private') }).url.text == 'https://bitbucket.example.com/projects/team/repos/repo/pull-requests/123'
	for bad in ['subject\n(pull request #1)', '(pull request #4294967296) (pull request #1)',
		'(pull request #١) (pull request #1)', '(pull request #12١)', '(pull request #)'] {
		assert provider.extract_pull_request(&remote, &bad) == none
	}
	invalid_then_valid := '(pull request #x) (pull request #7)'
	assert (provider.extract_pull_request(&remote, &invalid_then_valid) or { panic('valid') }).number == 7
	bare_cr := 'subject\r(pull request #9)'
	assert (provider.extract_pull_request(&remote, &bare_cr) or { panic('bare CR') }).number == 9
}

fn public_send(request &HttpRequest) !HttpResponse {
	assert request.url == 'https://api.bitbucket.org/2.0/repositories/team/repo/commit/abc'
	assert request.follow_redirects && request.headers['Content-Type'] == 'application/json'
	return HttpResponse{ status: 200, body: '{"author":{"user":{"links":{"avatar":{"href":"https://avatar.example/u?s=64"}}}}}'.bytes() }
}

fn private_send(request &HttpRequest) !HttpResponse {
	assert request.url == 'https://bitbucket.example.com/rest/api/latest/projects/team/repos/repo/commits/abc?avatarSize=128'
	return HttpResponse{ status: 200, body: '{"author":{"avatarUrl":"https://avatar.example/u?s=128"}}'.bytes() }
}

fn consume_public_task() arc.Weak[HttpClient] {
	provider := public_instance()
	owner := 'team'
	repo := 'repo'
	client := new_http_client(public_send)
	weak := client.downgrade()
	task := provider.commit_author_avatar_url(&owner, &repo, 'abc', none, client)
	result := task.run() or { panic(err) }
	assert (result.url or { panic('avatar') }).text == 'https://avatar.example/u?s=64'
	return weak
}

fn test_http_payload_shapes_and_consumed_arc() {
	weak := consume_public_task()
	assert weak.upgrade() == none
	provider := hosted()
	owner := 'team'
	repo := 'repo'
	client := new_http_client(private_send)
	task := provider.commit_author_avatar_url(&owner, &repo, 'abc', 'ignored', client)
	result := task.run() or { panic(err) }
	assert (result.url or { panic('avatar') }).text == 'https://avatar.example/u?s=128'
}

fn null_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 500, body: '{"author":{"user":{"links":{"avatar":null}}}}'.bytes() }
}

fn missing_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 200, body: '{"author":{"user":{}}}'.bytes() }
}

fn invalid_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 200, body: [u8(0xff)] }
}

fn client_error_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 403, body: 'denied'.bytes() }
}

fn test_http_errors_and_absent_avatar() {
	provider := public_instance()
	owner := 'o'
	repo := 'r'
	commit := 'c'
	for send in [missing_send, invalid_send, client_error_send] {
		client := new_http_client(send)
		if _ := provider.fetch_bitbucket_commit_author(&owner, &repo, &commit, &client) {
			assert false
		}
	}
	client := new_http_client(null_send)
	assert (provider.fetch_bitbucket_commit_author(&owner, &repo, &commit, &client) or { panic(err) }).avatar_url == none
}
