// vtest vflags: -ownership
module gitilesprovider

const sha = 'a9409d9529e6f2da746e126dba7a8f4126f01d3e'

fn provider_at(base string) Gitiles {
	return new('Gitiles'.to_owned(), parse_url(&base) or { panic(err) })
}

fn test_identity_and_host_matching() {
	provider := provider_at('https://android.googlesource.com')
	assert provider.name() == 'Gitiles'
	assert provider.base_url().str() == 'https://android.googlesource.com/'
	assert !provider.supports_avatars()
	for remote in ['https://gerrit.googlesource.com/gitiles', 'ssh://android.googlesource.com.example.org/project',
		'git@github.com:android/platform', '/local/repo.git', 'file:///local/path'] {
		assert provider.parse_remote_url(&remote) == none
	}
}

fn test_nested_android_remotes() {
	provider := provider_at('https://android.googlesource.com')
	for remote in ['https://android.googlesource.com/platform/build/soong',
		'ssh://user@android.googlesource.com/platform/build/soong',
		'https://android.googlesource.com/platform/build/soong.git',
		'git@android.googlesource.com:platform/build/soong.git.git'] {
		result := provider.parse_remote_url(&remote) or { panic(remote) }
		assert result.owner == ''
		assert result.repo == 'platform/build/soong'
	}
	deep := 'https://android.googlesource.com/platform/frameworks/opt/telephony'
	result := provider.parse_remote_url(&deep) or { panic(deep) }
	assert result.repo == 'platform/frameworks/opt/telephony'
}

fn test_gerrit_ssh_and_scp() {
	provider := provider_at('https://gerrit.googlesource.com')
	for remote in ['ssh://user@gerrit.googlesource.com:29418/gitiles',
		'git@gerrit.googlesource.com:gitiles.git'] {
		result := provider.parse_remote_url(&remote) or { panic(remote) }
		assert result.repo == 'gitiles' && result.owner == ''
		link := provider.build_commit_permalink(&result, BuildCommitPermalinkParams{sha: sha})
		assert link.text == 'https://gerrit.googlesource.com/gitiles/+/${sha}'
	}
}

fn test_file_and_selection_links() {
	provider := provider_at('https://gerrit.googlesource.com')
	remote := ParsedGitRemote{repo: 'gitiles'.to_owned()}
	path := 'java/com/google/gitiles/CommitData.java'
	base := 'https://gerrit.googlesource.com/gitiles/+/${sha}/${path}'
	plain := provider.build_permalink(remote.clone(), BuildPermalinkParams{sha: sha, path: path})
	assert plain.text == base
	single := provider.build_permalink(remote.clone(), BuildPermalinkParams{
		sha: sha, path: path, selection: LineSelection{16, 16}
	})
	assert single.text == '${base}#17'
	multi := provider.build_permalink(remote, BuildPermalinkParams{
		sha: sha, path: 'java/com/google/gitiles/GitilesUrls.java', selection: LineSelection{14, 30}
	})
	assert multi.text == 'https://gerrit.googlesource.com/gitiles/+/${sha}/java/com/google/gitiles/GitilesUrls.java#15'
}

fn test_prefix_on_commit_and_file_links() {
	for suffix in ['', '/', '///'] {
		provider := provider_at('https://git.example.com/plugins/gitiles${suffix}')
		remote := ParsedGitRemote{owner: 'ignored', repo: 'project/my-repo'.to_owned()}
		commit := provider.build_commit_permalink(&remote, BuildCommitPermalinkParams{sha: sha})
		assert commit.text == 'https://git.example.com/plugins/gitiles/project/my-repo/+/${sha}'
		file := provider.build_permalink(remote, BuildPermalinkParams{
			sha: sha, path: 'src/main.rs', selection: LineSelection{9, 9}
		})
		assert file.text == '${commit.text}/src/main.rs#10'
	}
}

fn test_url_path_data_and_base_query() {
	provider := provider_at('https://git.example.com:8443/g%20it/?view=1#old')
	text := 'ssh://git@git.example.com:29418/team/repo.git'
	remote := provider.parse_remote_url(&text) or { panic(text) }
	commit := provider.build_commit_permalink(&remote, BuildCommitPermalinkParams{sha: 'abc'})
	assert commit.text == 'https://git.example.com:8443/g%20it/team/repo/+/abc?view=1#old'
	file := provider.build_permalink(remote, BuildPermalinkParams{sha: 'abc', path: 'dir/a #?é.txt'})
	assert file.text == 'https://git.example.com:8443/g%20it/team/repo/+/abc/dir/a%20%23%3F%C3%A9.txt?view=1'
}
