// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module tangledprovider

const sha = 'faa6f979be417239b2e070dbbf6392b909224e0b'
const did = 'did:plc:j5hmlfdrwkvtxm7cjmu7j2is'
const file_path = 'crates/editor/src/git/permalink.rs'

fn test_public_instance_and_handle_remotes() {
	provider := public_instance()
	assert provider.name() == 'Tangled'
	assert provider.base_url().str() == 'https://tangled.org/'
	assert !provider.supports_avatars()
	for url in ['git@tangled.org:user.tngl.sh/zed', 'https://tangled.org/user.tngl.sh/zed',
		'https://tangled.org/@user.tngl.sh/zed', 'first.last@tangled.org:user.tngl.sh/zed.git',
		'ssh://git@tangled.org:2222/user.tngl.sh/zed.git',
		'https://TANGLED.ORG/@@user.tngl.sh/zed.git.git/extra?key=value#fragment'] {
		remote := provider.parse_remote_url(&url) or { panic(url) }
		assert remote.owner == 'user.tngl.sh' && remote.repo == 'zed'
	}
}

fn test_did_owner_stays_on_tangled() {
	provider := public_instance()
	for url in ['git@tangled.org:${did}/core', 'https://tangled.org/${did}/core',
		'ssh://git@tangled.org/${did}/core.git'] {
		remote := provider.parse_remote_url(&url) or { panic(url) }
		assert remote.owner == did && remote.repo == 'core'
		commit := provider.build_commit_permalink(&remote, BuildCommitPermalinkParams{sha: sha})
		assert commit.text == 'https://tangled.org/${did}/core/commit/${sha}'
		link := provider.build_permalink(remote, BuildPermalinkParams{sha: sha, path: file_path})
		assert link.text == 'https://tangled.org/${did}/core/blob/${sha}/${file_path}'
	}
}

fn test_wrong_host_or_incomplete_remote() {
	provider := public_instance()
	for url in ['git@github.com:owner/repo', 'https://tangled.org.example.com/owner/repo',
		'https://tangled.org/owner', 'git@tangled.org:owner', 'file:///owner/repo',
		'/owner/repo', 'tangled.org:owner/repo', 'https://tangled.org@elsewhere.example/owner/repo'] {
		assert provider.parse_remote_url(&url) == none
	}
}

fn test_commit_file_and_selection_links() {
	provider := public_instance()
	remote := ParsedGitRemote{owner: 'user.tngl.sh', repo: 'zed'}
	commit := provider.build_commit_permalink(&remote, BuildCommitPermalinkParams{sha: sha})
	assert commit.text == 'https://tangled.org/user.tngl.sh/zed/commit/${sha}'
	expected := 'https://tangled.org/user.tngl.sh/zed/blob/${sha}/${file_path}'
	plain := provider.build_permalink(remote.clone(), BuildPermalinkParams{sha: sha, path: file_path})
	assert plain.text == expected
	single := provider.build_permalink(remote.clone(), BuildPermalinkParams{
		sha: sha, path: file_path, selection: LineSelection{start: 6, end: 6}
	})
	assert single.text == expected + '#L7'
	multi := provider.build_permalink(remote, BuildPermalinkParams{
		sha: sha, path: file_path, selection: LineSelection{start: 23, end: 47}
	})
	assert multi.text == expected + '#L24-48'
}

fn test_configured_host_root_and_escaped_file_path() {
	label := 'Team Tangled'
	base := 'https://code.example:8443/old/prefix?view=1#old'
	provider := new(&label, parse_url(&base)!)
	assert provider.name() == label
	foreign := 'https://tangled.org/user/repo'
	assert provider.parse_remote_url(&foreign) == none
	url := 'git@code.example:did:plc:abc123/demo.git'
	remote := provider.parse_remote_url(&url) or { panic(url) }
	path := 'src/café 100%/issue#1?.v'
	params := new_permalink_params('abc', &path, LineSelection{})
	link := provider.build_permalink(remote, params)
	assert link.text == 'https://code.example:8443/did:plc:abc123/demo/blob/abc/src/caf%C3%A9%20100%25/issue%231%3F.v#L1'
}
