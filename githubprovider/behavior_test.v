// vtest vflags: -ownership
module githubprovider

import sync.arc
import json2

fn test_remote_urls_and_owned_accessors() {
	provider := public_instance()
	for source in ['git@github.com:owner/repo.git', 'https://github.com/owner/repo.git',
		'ssh://git@github.com/owner/repo.git.git'] {
		remote := provider.parse_remote_url(&source) or { panic('remote') }
		assert remote.owner == 'owner' && remote.repo == 'repo'
	}
	bad := 'https://elsewhere.test/owner/repo'
	assert provider.parse_remote_url(&bad) == none
	assert provider.name() == 'GitHub' && provider.supports_avatars()
	text := 'git@github.example.com:owner/repo.git'
	enterprise := from_remote_url(&text) or { panic(err) }
	assert enterprise.name() == 'GitHub Self-Hosted' && !enterprise.supports_avatars()
	public_text := 'git@github.com:owner/repo.git'
	if _ := from_remote_url(&public_text) {
		assert false
	}
}

fn test_permalink_line_selection_and_branch_encoding() {
	provider := public_instance()
	remote := ParsedGitRemote{ owner: 'zed', repo: 'editor' }
	assert provider.build_commit_permalink(&remote, BuildCommitPermalinkParams{ sha: 'abc' }).text == 'https://github.com/zed/editor/commit/abc'
	link := provider.build_permalink(remote.clone(), BuildPermalinkParams{ sha: 'abc', path: 'a b/readme.md', selection: LineSelection{ start: 2, end: 5 } })
	assert link.text == 'https://github.com/zed/editor/blob/abc/a%20b/readme.md?plain=1#L3-L6'
	one := provider.build_permalink(remote.clone(), BuildPermalinkParams{ sha: 'abc', path: 'file.rs', selection: LineSelection{ start: 0, end: 0 } })
	assert one.text.ends_with('file.rs#L1')
	branch := 'topic/a b&é'
	assert (provider.build_create_pull_request_url(&remote, &branch) or { panic('branch') }).text.ends_with('/pull/new/topic%2Fa%20b%26%C3%A9')
}

fn test_first_line_suffix_pattern_and_u32_boundaries() {
	provider := public_instance()
	remote := ParsedGitRemote{ owner: 'o', repo: 'r' }
	for message in ['Fix (#123)', 'Fix (#123)\nbody', 'Fix (#123)\r\nbody'] {
		pr := provider.extract_pull_request(&remote, &message) or { panic('pr') }
		assert pr.number == 123 && pr.url.text == 'https://github.com/o/r/pull/123'
	}
	for message in ['', 'Fix\n(#1)', '(#12) tail', '(#4294967296)', '(#١)', '(#1١)', '(#)', '(#+1)'] {
		assert provider.extract_pull_request(&remote, &message) == none
	}
	maximum := '(#4294967295)'
	assert (provider.extract_pull_request(&remote, &maximum) or { panic('max') }).number == u32(4294967295)
	bare_cr := '(#1)\rtrailing'
	assert provider.extract_pull_request(&remote, &bare_cr) == none
	leading_cr := '\r(#1)'
	assert (provider.extract_pull_request(&remote, &leading_cr) or { panic('leading CR') }).number == 1
}

fn test_serde_unsigned_id_number_kind_and_range() {
	for raw in ['1.0', '1e0', '-1', '-0', '18446744073709551616', '"1"', 'null'] {
		body := '{"commit":{"author":{"email":"x"}},"author":{"id":${raw},"avatar_url":"https://a.test"}}'
		if _ := json2.decode[CommitDetails](body, strict: true) {
			assert false, raw
		}
	}
	body := '{"commit":{"author":{"email":"x"}},"author":{"id":18446744073709551615,"avatar_url":"https://a.test"}}'
	details := json2.decode[CommitDetails](body, strict: true) or { panic(err) }
	assert (details.author or { panic('author') }).id.value == u64(18446744073709551615)
}

fn test_cdn_normalization_and_bot_fallback() {
	email := '<<<alice+tag@example.com>>>'
	assert normalize_author_email(&email) == 'alice+tag@example.com'
	assert (build_cdn_avatar_url(&email) or { panic(err) }).text == 'https://avatars.githubusercontent.com/u/e?email=alice%2Btag%40example.com&s=128'
	bot := '<dependabot[bot]@users.noreply.github.com>'
	assert (build_cdn_avatar_url_for_author_email(&bot) or { panic(err) }).url == none
}

fn token_environment(name &string) ?string {
	assert *name == 'GITHUB_TOKEN'
	return 'test-token'
}

fn fixture_send(request &HttpRequest) !HttpResponse {
	assert request.url == 'https://api.github.com/repos/owner/repo/commits/abc'
	assert request.follow_redirects
	assert request.headers['Content-Type'] == 'application/json'
	assert request.headers['Authorization'] == 'Bearer test-token'
	return HttpResponse{ status: 200, body: '{"commit":{"author":{"email":"a@b"}},"author":{"id":4,"avatar_url":"https://avatars.example/u/4?old=1"}}'.bytes() }
}

fn completed_task_weak() arc.Weak[HttpClient] {
	provider := public_instance()
	owner := 'owner'
	repo := 'repo'
	client := arc.new(HttpClient{ send: fixture_send, environment: token_environment })
	weak := client.downgrade()
	task := provider.commit_author_avatar_url(&owner, &repo, 'abc', none, client)
	result := task.run() or { panic(err) }
	assert (result.url or { panic('avatar') }).text == 'https://avatars.example/u/4?size=128'
	return weak
}

fn test_http_request_response_and_consumed_task_release() {
	weak := completed_task_weak()
	assert weak.upgrade() == none
}

fn never_send(_ &HttpRequest) !HttpResponse { return error('must not send') }

fn test_email_fast_path_retains_owned_inputs_and_skips_http() {
	provider := public_instance()
	owner := 'owner'.to_owned()
	repo := 'repo'.to_owned()
	client := new_http_client(never_send)
	retained := client.clone()
	task := provider.commit_author_avatar_url(&owner, &repo, 'abc'.to_owned(), 'alice@example.com'.to_owned(), retained)
	assert client.strong_count() == 2
	assert owner == 'owner' && repo == 'repo'
	result := task.run() or { panic(err) }
	assert (result.url or { panic('url') }).text.contains('alice%40example.com')
}

fn error_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 404, body: [u8(0xff), `x`] }
}

fn malformed_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 200, body: '{"author":null}'.bytes() }
}

fn null_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 500, body: '{"commit":{"author":{"email":"x"}},"author":null}'.bytes() }
}

fn invalid_utf8_send(_ &HttpRequest) !HttpResponse {
	return HttpResponse{ status: 200, body: [u8(0xff)] }
}

fn test_response_status_utf8_schema_and_null_author() {
	provider := public_instance()
	owner := 'o'
	repo := 'r'
	commit := 'c'
	for send in [error_send, malformed_send, invalid_utf8_send] {
		client := new_http_client(send)
		if _ := provider.fetch_github_commit_author(&owner, &repo, &commit, &client) {
			assert false
		}
	}
	client := new_http_client(null_send)
	result := provider.fetch_github_commit_author(&owner, &repo, &commit, &client) or { panic(err) }
	assert result.author == none
}
