// vtest vflags: -ownership
module forgejohost

import sync.arc

fn test_public_instance_and_remote_schemes() {
	provider := public_instance()
	assert provider.name() == 'Codeberg'
	assert provider.base_url().str() == 'https://codeberg.org/'
	assert provider.supports_avatars()
	for input in ['git@codeberg.org:zed-industries/zed.git',
		'https://codeberg.org/zed-industries/zed.git', 'ssh://git@codeberg.org/zed-industries/zed.git',
		'git://codeberg.org/zed-industries/zed.git.git'] {
		remote := provider.parse_remote_url(&input) or { panic(input) }
		assert remote.owner == 'zed-industries' && remote.repo == 'zed'
	}
	double_slash := 'https://codeberg.org//repo.git'
	parsed_empty_owner := provider.parse_remote_url(&double_slash) or { panic('empty owner') }
	assert parsed_empty_owner.owner == '' && parsed_empty_owner.repo == 'repo'
	for invalid in ['https://example.com/a/b', 'https://codeberg.org/one', 'bad'] {
		assert provider.parse_remote_url(&invalid) == none
	}
}

fn test_self_hosted_heuristic_and_clone_ownership() {
	input := 'git@forgejo.example.com:owner/repo.git'
	provider := from_remote_url(&input) or { panic(err) }
	copy := provider.clone()
	assert copy.name() == 'Forgejo Self-Hosted'
	assert provider.base_url().str() == 'https://forgejo.example.com/'
	assert provider.parse_remote_url(&input) or { panic('remote') }.repo == 'repo'
	for invalid in ['git@codeberg.org:a/b', 'https://example.com/a/b', 'no-host'] {
		if _ := from_remote_url(&invalid) {
			assert false
		}
	}
}

fn test_permalinks_line_fragments_and_branch_segments() {
	provider := public_instance()
	remote := ParsedGitRemote{ owner: 'zed-industries', repo: 'zed' }
	commit := provider.build_commit_permalink(&remote, BuildCommitPermalinkParams{ sha: 'abcdef' })
	assert commit.str() == 'https://codeberg.org/zed-industries/zed/commit/abcdef'
	plain := provider.build_permalink(remote.clone(), BuildPermalinkParams{ sha: 'abc', path: 'src/file.rs' })
	assert plain.str() == 'https://codeberg.org/zed-industries/zed/src/commit/abc/src/file.rs'
	single := provider.build_permalink(remote.clone(), BuildPermalinkParams{ sha: 'abc', path: 'file', selection: LineSelection{6, 6} })
	assert single.str().ends_with('#L7')
	multi := provider.build_permalink(remote.clone(), BuildPermalinkParams{ sha: 'abc', path: 'file', selection: LineSelection{23, 47} })
	assert multi.str().ends_with('#L24-L48')
	branch := 'feature/new feature'
	pr := provider.build_create_pull_request_url(&remote, &branch) or { panic('URL') }
	assert pr.str() == 'https://codeberg.org/zed-industries/zed/compare/feature/new%20feature'
}

fn response_body(avatar &string) []u8 {
	return ('{"commit":{"author":{"name":"A","email":"a@b","date":"2026"}},"author":{"login":"a","id":1,"avatar_url":"' + *avatar + '"}}').bytes()
}

fn fixture_environment(name &string) ?string {
	assert *name == 'CODEBERG_TOKEN'
	return 'fixture-token'
}

fn no_environment(_ &string) ?string { return none }

fn codeberg_send(request &HttpRequest) !HttpResponse {
	assert request.url == 'https://codeberg.org/api/v1/repos/owner/repo/git/commits/abc?stat=false&verification=false&files=false'
	assert request.follow_redirects
	assert request.headers['Content-Type'] == 'application/json'
	assert request.headers['Authorization'] == 'Bearer fixture-token'
	avatar := 'https://codeberg.org/avatar/a?old=1'
	return HttpResponse{ status: 200, body: response_body(&avatar) }
}

fn test_request_headers_and_owned_task_completion() {
	provider := public_instance()
	owner := 'owner'
	repo := 'repo'
	client := arc.new(HttpClient{ send: codeberg_send, environment: fixture_environment })
	task := provider.commit_author_avatar_url(&owner, &repo, 'abc'.to_owned(), none, client.clone())
	assert client.strong_count() == 2
	result := task.run() or { panic(err) }
	url := result.url or { panic('avatar') }
	assert url.str() == 'https://codeberg.org/avatar/a?size=128'
	assert client.strong_count() == 1
	assert provider.name() == 'Codeberg'
}

fn gravatar_send(request &HttpRequest) !HttpResponse {
	assert 'Authorization' !in request.headers
	avatar := 'https://www.gravatar.com/avatar/a?old=1'
	return HttpResponse{ status: 200, body: response_body(&avatar) }
}

fn other_send(_ &HttpRequest) !HttpResponse {
	avatar := 'https://images.example.com/avatar/a?old=1'
	return HttpResponse{ status: 200, body: response_body(&avatar) }
}

fn no_author_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 200, body: '{"commit":{"author":{"name":"A","email":"a@b","date":"d"}}}'.bytes() }
}

fn test_avatar_query_replacement_and_absent_author() {
	provider := public_instance()
	owner := 'owner'
	repo := 'repo'
	client := arc.new(HttpClient{ send: gravatar_send, environment: no_environment })
	gravatar := provider.commit_author_avatar_url(&owner, &repo, 'abc', none, client).run() or { panic(err) }
	assert (gravatar.url or { panic('avatar') }).str() == 'https://www.gravatar.com/avatar/a?s=128'
	other := provider.commit_author_avatar_url(&owner, &repo, 'abc', none, new_http_client(other_send)).run() or { panic(err) }
	assert (other.url or { panic('avatar') }).str() == 'https://images.example.com/avatar/a'
	absent := provider.commit_author_avatar_url(&owner, &repo, 'abc', none, new_http_client(no_author_send)).run() or { panic(err) }
	assert absent.url == none
}

fn client_error_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 404, body: 'not found'.bytes() }
}

fn invalid_utf8_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 200, body: [u8(0xff)] }
}

fn invalid_json_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 200, body: '{'.bytes() }
}

fn missing_fields_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 200, body: '{"author":null}'.bytes() }
}

fn server_error_send(_ &HttpRequest) !HttpResponse {
	avatar := 'https://example.com/a'
	return HttpResponse{ status: 500, body: response_body(&avatar) }
}

fn test_transport_status_utf8_and_json_errors() {
	malformed := [u8(0xe2), 0x82, `x`, 0xff]
	assert lossy_utf8(&malformed) == '\ufffdx\ufffd'
	provider := public_instance()
	owner := 'owner'
	repo := 'repo'
	for send in [client_error_send, invalid_utf8_send, invalid_json_send, missing_fields_send] {
		if _ := provider.commit_author_avatar_url(&owner, &repo, 'abc', none, new_http_client(send)).run() {
			assert false
		}
	}
	// Upstream special-cases 4xx only; a parseable 500 response is retained.
	result := provider.commit_author_avatar_url(&owner, &repo, 'abc', none, new_http_client(server_error_send)).run() or { panic(err) }
	assert result.url != none
	if _ := provider.commit_author_avatar_url(&owner, &repo, 'abc', none, arc.new(HttpClient{})).run() {
		assert false
	}
}

fn abandoned_task() arc.Weak[HttpClient] {
	provider := public_instance()
	owner := 'owner'.to_owned()
	repo := 'repo'.to_owned()
	client := arc.new(HttpClient{})
	weak := client.downgrade()
	task := provider.commit_author_avatar_url(&owner, &repo, 'abc', none, client)
	assert task.commit == 'abc'
	return weak
}

fn retained_task() AvatarTask {
	provider := public_instance()
	owner := 'owner'.to_owned()
	repo := 'repo'.to_owned()
	return provider.commit_author_avatar_url(&owner, &repo, 'abc', none, new_http_client(no_author_send))
}

fn test_pending_task_cancellation_and_retained_inputs() {
	weak := abandoned_task()
	assert weak.upgrade() == none
	result := retained_task().run() or { panic(err) }
	assert result.url == none
}
