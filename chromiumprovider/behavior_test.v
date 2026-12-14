// vtest vflags: -ownership
module chromiumprovider

fn test_remote_urls_and_permalinks() {
	provider := Chromium{}
	assert provider.name() == 'Chromium'
	assert provider.supports_avatars()
	assert provider.base_url().text == 'https://chromium.googlesource.com/'
	for url in ['https://chromium.googlesource.com/chromium/src',
		'git@chromium.googlesource.com:chromium/src.git',
		'ssh://git@chromium.googlesource.com:29418/chromium/src.git.git'] {
		remote := provider.parse_remote_url(&url) or { panic('missing remote') }
		assert remote.owner == '' && remote.repo == 'chromium/src'
		assert provider.build_commit_permalink(&remote, BuildCommitPermalinkParams{sha: 'abc'}).text == 'https://chromium.googlesource.com/chromium/src/+/abc'
	}
	for url in ['local/path', 'https://chromium.googlesource.com.example/chromium/src', 'https://chromium-review.googlesource.com/chromium/src'] {
		assert provider.parse_remote_url(&url) == none
	}
	remote := ParsedGitRemote{repo: 'chromium/src'}
	for end in [u32(18), 30] {
		link := provider.build_permalink(remote.clone(), BuildPermalinkParams{
			sha: 'fea5080b182fc92e3be0c01c5dece602fe70b588'
			path: 'ui/base/cursor/cursor.h'
			selection: LineSelection{start: 18, end: end}
		})
		assert link.text == 'https://chromium.googlesource.com/chromium/src/+/fea5080b182fc92e3be0c01c5dece602fe70b588/ui/base/cursor/cursor.h#19'
	}
	link := provider.build_permalink(remote, BuildPermalinkParams{sha: 'abc', path: 'dir/file name.cc'})
	assert link.text == 'https://chromium.googlesource.com/chromium/src/+/abc/dir/file%20name.cc'
}

fn test_review_trailers() {
	provider := Chromium{}
	remote := ParsedGitRemote{repo: 'chromium/src'}
	url := 'https://chromium-review.googlesource.com/c/chromium/src/+/3310961'
	message := 'Title\n\nReviewed-on: ${url}/2\r\nReviewed-by: Someone'
	review := provider.extract_pull_request(&remote, &message) or { panic('missing review') }
	assert review.number == 3310961
	assert review.url.text == url
	for invalid in ['no review', 'Reviewed-on: ${url}0000',
		'Reviewed-on: https://chromium-review.googlesource.com/c/other/+/1\n${message}',
		'Reviewed-on: https://chromium-review.googlesource.com/c/chromium/src/+/4294967296'] {
		assert provider.extract_pull_request(&remote, &invalid) == none
	}
}

fn send(request &HttpRequest) !HttpResponse {
	assert request.method == 'GET'
	assert request.follow_redirects && request.headers['Content-Type'] == 'application/json'
	assert request.url.starts_with('https://chromium-review.googlesource.com/changes/')
	match request.url.all_after_last('/') {
		'abc' {
			text := ")]}')]}'\n" + '{"owner":{"_account_id":42,"name":"Ada"}}'
			return HttpResponse{status: 200, body: text.bytes()}
		}
		'bad' { return HttpResponse{status: 200, body: [u8(0xff)]} }
		'denied' { return HttpResponse{status: 403, body: [u8(0xff), 10]} }
		'missing' { return HttpResponse{status: 500, body: '{}'.bytes()} }
		else { return error('offline') }
	}
}

fn test_avatar_task_consumes_client() ! {
	owner := ''
	repo := 'chromium/src'
	client := new_http_client(send)
	weak := client.downgrade()
	task := Chromium{}.commit_author_avatar_url(&owner, &repo, 'abc', none, client)
	result := task.run()!
	assert (result.url or { panic('avatar') }).text == 'https://chromium-review.googlesource.com/accounts/42/avatar?size=128'
	assert weak.upgrade() == none
}

fn test_failed_avatar_task_releases_client() {
	owner := ''
	repo := 'chromium/src'
	client := new_http_client(send)
	weak := client.downgrade()
	task := Chromium{}.commit_author_avatar_url(&owner, &repo, 'network', none, client)
	task.run() or {
		assert err.msg().contains('offline')
		assert weak.upgrade() == none
		return
	}
	assert false
}

fn test_gerrit_errors() {
	repo := 'chromium/src'
	client := new_http_client(send)
	for commit, expected in {
		'bad': 'invalid UTF-8'
		'denied': r'status error 403, response: "�\n"'
		'missing': 'failed to deserialize Gerrit change info'
		'network': 'error fetching Gerrit commit details at "https://chromium-review.googlesource.com/changes/network": offline'
	} {
		Chromium{}.fetch_chromium_commit_author(&repo, &commit, &client) or {
			assert err.msg().starts_with(expected)
			continue
		}
		assert false
	}
}

fn test_account_id_is_required_and_unsigned() ! {
	valid := '{"owner":{"_account_id":18446744073709551615}}'
	assert account_info(&valid)!.id == max_u64
	for id in ['-1', '1.0', '1e2', '"42"', 'null', '18446744073709551616', '1,"_account_id":2'] {
		body := '{"owner":{"_account_id":${id}}}'
		account_info(&body) or { continue }
		assert false
	}
}
