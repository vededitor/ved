// vtest vflags: -ownership
module giteaprovider

import sync.arc

fn test_remote_forms_and_permalinks() {
	provider := public_instance()
	for text in ['git@gitea.com:owner/repo.git', 'https://gitea.com/owner/repo.git.git'] {
		remote := provider.parse_remote_url(&text) or { panic('remote') }
		assert remote.owner == 'owner' && remote.repo == 'repo'
		commit := provider.build_commit_permalink(&remote, BuildCommitPermalinkParams{sha: 'abc'})
		assert commit.str() == 'https://gitea.com/owner/repo/commit/abc'
		url := provider.build_permalink(remote, BuildPermalinkParams{sha: 'abc', path: 'src/main.rs', selection: LineSelection{start: 6, end: 6}})
		assert url.str() == 'https://gitea.com/owner/repo/src/commit/abc/src/main.rs#L7'
	}
}

fn test_self_hosted_detection() {
	text := 'git@gitea.corp.example:owner/repo.git'
	provider := from_remote_url(&text) or { panic(err) }
	assert provider.name() == 'Gitea Self-Hosted'
	assert provider.parse_remote_url(&text) != none
	for bad in ['https://gitea.com/a/b', 'https://github.com/a/b'] {
		if _ := from_remote_url(&bad) { assert false }
	}
}

fn gravatar_response(request HttpRequest) !HttpResponse {
	assert request.url == 'https://gitea.com/api/v1/repos/owner/repo/git/commits/abc?stat=false&verification=false&files=false'
	assert request.follow_all_redirects
	assert request.headers[0].name == 'Content-Type'
	return HttpResponse{status: 200, body: '{"author":{"avatar_url":"https://secure.gravatar.com/a?old=yes"}}'.bytes()}
}

fn test_avatar_request_and_shared_client() {
	provider := public_instance()
	client := arc.new(HttpClient{send: gravatar_response})
	owner := 'owner'; repo := 'repo'
	result := provider.commit_author_avatar_url(&owner, &repo, 'abc', none, client.clone()) or { panic(err) }
	url := result.url or { panic('missing avatar') }
	assert url.str() == 'https://secure.gravatar.com/a?s=128'
	assert client.strong_count() == 1
}

fn test_avatar_variants_and_status_errors() {
	provider := public_instance()
	owner := 'owner'; repo := 'repo'; commit := 'abc'
	for avatar in ['https://gitea.com/avatar?old=1', 'https://other.example/avatar?old=1'] {
		is_gitea := avatar.contains('gitea.com')
		client := arc.new(HttpClient{send: fn [avatar] (_ HttpRequest) !HttpResponse {
			return HttpResponse{status: 200, body: ('{"author":{"avatar_url":"' + avatar + '"}}').bytes()}
		}})
		result := provider.commit_author_avatar_url(&owner, &repo, commit.clone(), none, client) or { panic(err) }
		url := result.url or { panic('none') }
		if is_gitea { assert url.str().ends_with('?size=128') }
		else { assert url.str() == 'https://other.example/avatar' }
	}
	missing := arc.new(HttpClient{send: fn (_ HttpRequest) !HttpResponse { return HttpResponse{status: 200, body: '{"author":null}'.bytes()} }})
	empty := provider.commit_author_avatar_url(&owner, &repo, commit.clone(), none, missing) or { panic(err) }
	assert empty.url == none
	bad := arc.new(HttpClient{send: fn (_ HttpRequest) !HttpResponse { return HttpResponse{status: 404, body: 'missing'.bytes()} }})
	if _ := provider.commit_author_avatar_url(&owner, &repo, commit.clone(), none, bad) { assert false }
	else { assert err.msg().contains('status error 404') }
	invalid := arc.new(HttpClient{send: fn (_ HttpRequest) !HttpResponse { return HttpResponse{status: 200, body: [u8(0xff)]} }})
	if _ := provider.commit_author_avatar_url(&owner, &repo, commit, none, invalid) { assert false }
	else { assert err.msg().contains('UTF-8') }
}
