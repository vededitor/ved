// vtest vflags: -ownership
module azureprovider

fn test_remote_forms_and_source_permissiveness() {
	provider := Azure{}
	for text in ['https://dev.azure.com/org/project/_git/repo.git', 'https://org@dev.azure.com/org/project/_git/repo',
		'git@ssh.dev.azure.com:v3/org/project/repo.git', 'https://org.visualstudio.com/project/_git/repo',
		'https://org.visualstudio.com/DefaultCollection/project/_git/repo'] {
		remote := provider.parse_remote_url(&text) or { panic(text) }
		assert remote.owner == 'org/project'
		assert remote.repo == 'repo'
	}
	text := 'https://dev.azure.com/org/project/not-git/repo.git.git'
	remote := provider.parse_remote_url(&text) or { panic('source permits arbitrary marker') }
	assert remote.repo == 'repo'
	wrong := 'https://github.com/org/repo'
	assert provider.parse_remote_url(&wrong) == none
}

fn test_permalinks_and_borrowed_remote() {
	provider := Azure{}
	remote := ParsedGitRemote{owner: 'org/project', repo: 'repo'}
	url := provider.build_commit_permalink(&remote, BuildCommitPermalinkParams{sha: 'abc'})
	assert url.str() == 'https://dev.azure.com/org/project/_git/repo/commit/abc'
	assert remote.repo == 'repo'
	permalink := provider.build_permalink(remote, BuildPermalinkParams{sha: 'abc', path: 'src/main.rs', selection: LineSelection{start: 23, end: 47}})
	assert permalink.str() == 'https://dev.azure.com/org/project/_git/repo?path=/src/main.rs&version=GCabc&line=24&lineEnd=48&lineStartColumn=1&lineEndColumn=1'
}

fn test_pull_request_encoding_and_extraction() {
	provider := Azure{}
	remote := ParsedGitRemote{owner: 'org/project', repo: 'repo'}
	branch := 'feature/a b+café'
	created := provider.build_create_pull_request_url(&remote, &branch) or { panic('url') }
	assert created.str().ends_with('sourceRef=feature%2Fa%20b%2Bcaf%C3%A9')
	message := 'Merged PR 123: add feature\n\nbody'
	pr := provider.extract_pull_request(&remote, &message) or { panic('pr') }
	assert pr.number == 123
	assert pr.url.str().ends_with('/pullrequest/123')
	for invalid in ['', ' Merged PR 1: no', 'title\nMerged PR 1: no', 'Merged PR 4294967296: overflow', 'Merged PR : empty', 'Merged PR 1x: nope'] {
		assert provider.extract_pull_request(&remote, &invalid) == none
	}
}
