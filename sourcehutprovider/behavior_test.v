module sourcehutprovider

fn test_remote_schemes_and_distinct_git_suffix() {
	provider := public_instance()
	for text in ['git@git.sr.ht:~zed-industries/zed', 'https://git.sr.ht/~zed-industries/zed', 'ssh://git@git.sr.ht/~zed-industries/zed'] {
		remote := provider.parse_remote_url(&text) or { panic(text) }
		assert remote.owner == 'zed-industries'
		assert remote.repo == 'zed'
	}
	text := 'git@git.sr.ht:~~~username/repo.git'
	remote := provider.parse_remote_url(&text) or { panic('remote') }
	assert remote.owner == 'username' && remote.repo == 'repo.git'
	for invalid in ['https://github.com/~owner/repo', 'git@git.sr.ht:owner', 'local/path'] {
		assert provider.parse_remote_url(&invalid) == none
	}
}

fn test_self_hosted_detection_and_borrowing_accessors() {
	for text in ['git@sourcehut.org:~owner/repo.git', 'https://sourcehut.org/~owner/repo.git'] {
		provider := from_remote_url(&text) or { panic(err) }
		assert provider.name() == 'SourceHut Self-Hosted'
		base := provider.base_url()
		assert base.str() == 'https://sourcehut.org/'
		assert !provider.supports_avatars()
		remote := provider.parse_remote_url(&text) or { panic('remote') }
		assert remote.repo == 'repo.git'
		assert provider.name() == 'SourceHut Self-Hosted'
	}
	public := 'https://git.sr.ht/~owner/repo'
	from_remote_url(&public) or { assert err.msg() == 'the SourceHut instance is not self-hosted' }
	other := 'git@example.com:owner/repo'
	from_remote_url(&other) or { assert err.msg() == 'not a SourceHut URL' }
}

fn test_commit_and_file_permalinks_preserve_paths_and_selection() {
	provider := public_instance()
	remote := ParsedGitRemote{owner: 'zed-industries', repo: 'zed.git'}
	commit := provider.build_commit_permalink(&remote, BuildCommitPermalinkParams{sha: 'abc'})
	assert commit.str() == 'https://git.sr.ht/~zed-industries/zed.git/commit/abc'
	plain := provider.build_permalink(remote.clone(), BuildPermalinkParams{sha: 'abc', path: 'crates/file.rs'})
	assert plain.str() == 'https://git.sr.ht/~zed-industries/zed.git/tree/abc/item/crates/file.rs'
	single := provider.build_permalink(remote.clone(), BuildPermalinkParams{sha: 'abc', path: 'file.rs', selection: LineSelection{6, 6}})
	assert single.str().ends_with('/file.rs#L7')
	multiple := provider.build_permalink(remote, BuildPermalinkParams{sha: 'abc', path: 'file.rs', selection: LineSelection{23, 47}})
	assert multiple.str().ends_with('/file.rs#L24-48')
}

fn test_cloned_provider_and_returned_urls_outlive_original() {
	provider := detached_clone()
	assert provider.name() == 'SourceHut'
	url := detached_url()
	assert url.str() == 'https://git.sr.ht/'
	assert provider.format_line_numbers(2, 4) == 'L2-4'
}

fn detached_clone() SourceHut {
	provider := public_instance()
	return provider.clone()
}

fn detached_url() Url {
	provider := public_instance()
	return provider.base_url()
}
