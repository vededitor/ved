module forgejohost

import encoding.utf8
import json2
import net.urllib
import sync.arc

struct CommitDetails {
	commit Commit @[required]
	author ?User
}

struct Commit {
	author Author @[required]
}

struct Author {
	name  string @[required]
	email string @[required]
	date  string @[required]
}

pub struct User {
pub:
	login      string @[required]
	id         u64    @[required]
	avatar_url string @[required]
}

pub struct Forgejo implements IClone {
	name_value string
	base       Url
}

pub fn new(name string, base_url Url) Forgejo {
	return Forgejo{ name_value: name, base: base_url }
}

pub fn public_instance() Forgejo {
	text := 'https://codeberg.org'
	return new('Codeberg', parse_url(&text) or { panic(err) })
}

pub fn from_remote_url(remote_url &string) !Forgejo {
	parsed := parse_remote(remote_url)!
	if parsed.host == 'codeberg.org' {
		return error('the Forgejo instance is not self-hosted')
	}
	// Keep the upstream heuristic, including its documented false-positive risk.
	if !parsed.host.contains('forgejo') {
		return error('not a Forgejo URL')
	}
	base := 'https://${parsed.host}'
	return new('Forgejo Self-Hosted', parse_url(&base)!)
}

pub fn (provider &Forgejo) fetch_forgejo_commit_author(repo_owner &string, repo &string,
	commit &string, client &arc.Arc[HttpClient]) !AuthorResult {
	host := provider.base.host() or { return error('failed to get host from forgejo base url') }
	url := 'https://${host}/api/v1/repos/${*repo_owner}/${*repo}/git/commits/${*commit}?stat=false&verification=false&files=false'
	mut headers := {
		'Content-Type': 'application/json'
	}
	if host == 'codeberg.org' {
		key := 'CODEBERG_TOKEN'
		if token := client.get().environment(&key) {
			headers['Authorization'] = 'Bearer ${token}'
		}
	}
	request := HttpRequest{ url: url.clone(), headers: headers, follow_redirects: true }
	response := client.get().send(&request) or {
		return error('error fetching Forgejo commit details at "${url}": ${err.msg()}')
	}
	if response.status >= 400 && response.status < 500 {
		// Rust uses lossy decoding only for this diagnostic path.
		return error('status error ${response.status}, response: ${lossy_utf8(&response.body)}')
	}
	if !utf8.validate(response.body.data, response.body.len) {
		return error('invalid UTF-8 in Forgejo commit details')
	}
	body := response.body.bytestr()
	details := json2.decode[CommitDetails](body, strict: true) or {
		return error('failed to deserialize Forgejo commit details: ${err.msg()}')
	}
	return AuthorResult{ author: details.author }
}

pub fn (provider &Forgejo) name() string { return provider.name_value.clone() }

pub fn (provider &Forgejo) base_url() Url { return provider.base.clone() }

pub fn (provider &Forgejo) supports_avatars() bool { return true }

pub fn (provider &Forgejo) format_line_number(line u32) string { return 'L${line}' }

pub fn (provider &Forgejo) format_line_numbers(start_line u32, end_line u32) string {
	return 'L${start_line}-L${end_line}'
}

pub fn (provider &Forgejo) parse_remote_url(url &string) ?ParsedGitRemote {
	remote := parse_remote(url) or { return none }
	host := provider.base.host() or { return none }
	if remote.host != host { return none }
	segments := remote.path.split('/')
	if segments.len < 2 { return none }
	mut repo := segments[1].clone()
	for repo.ends_with('.git') { repo = repo[..repo.len - 4].clone() }
	return ParsedGitRemote{ owner: segments[0].clone(), repo: repo }
}

pub fn (provider &Forgejo) build_commit_permalink(remote &ParsedGitRemote,
	params BuildCommitPermalinkParams) Url {
	path := '${remote.owner}/${remote.repo}/commit/${params.sha}'
	return provider.base.join(&path)
}

pub fn (provider &Forgejo) build_permalink(remote ParsedGitRemote, params BuildPermalinkParams) Url {
	path := '${remote.owner}/${remote.repo}/src/commit/${params.sha}/${params.path}'
	url := provider.base.join(&path)
	mut parsed := urllib.parse(url.text.clone()) or { panic(err) }
	if selection := params.selection {
		parsed.fragment = if selection.start == selection.end {
			provider.format_line_number(selection.start + 1)
		} else {
			provider.format_line_numbers(selection.start + 1, selection.end + 1)
		}
	} else {
		parsed.fragment = ''
	}
	return Url{ text: parsed.str() }
}

pub fn (provider &Forgejo) build_create_pull_request_url(remote &ParsedGitRemote,
	source_branch &string) ?Url {
	mut parsed := urllib.parse(provider.base.text.clone()) or { return none }
	if parsed.opaque.len > 0 { return none }
	mut path := parsed.escaped_path().trim_string_right('/')
	for segment in [remote.owner, remote.repo, 'compare'] {
		path += '/' + urllib.path_escape(segment)
	}
	for segment in source_branch.split('/') {
		// URL path-segment mutation skips dot segments, matching url::Url.
		if segment in ['.', '..'] { continue }
		path += '/' + urllib.path_escape(segment)
	}
	parsed.raw_path = path.clone()
	parsed.path = urllib.path_unescape(path) or { return none }
	return Url{ text: parsed.str() }
}

// A pending future owns its captured request strings and shared HTTP owner.
// Snapshotting provider/borrowed input avoids unchecked reference-field escapes
// in the current compiler while retaining the source's immutable request data.
pub struct AvatarTask implements Owned {
	provider   Forgejo
	repo_owner string
	repo       string
	commit     string
	client     arc.Arc[HttpClient]
}

pub fn (provider &Forgejo) commit_author_avatar_url(repo_owner &string, repo &string,
	commit string, _author_email ?string, http_client arc.Arc[HttpClient]) AvatarTask {
	return AvatarTask{
		provider:   provider.clone()
		repo_owner: repo_owner.clone()
		repo:       repo.clone()
		commit:     commit
		client:     http_client
	}
}

pub fn (task AvatarTask) run() !AvatarResult {
	return run_task(task)
}

fn run_task(task AvatarTask) !AvatarResult {
	details := task.provider.fetch_forgejo_commit_author(&task.repo_owner, &task.repo,
		&task.commit, &task.client)!
	author := details.author or { return AvatarResult{} }
	url := parse_url(&author.avatar_url)!
	mut parsed := urllib.parse(url.text.clone())!
	if host := url.host() {
		mut query := ''
		if host.contains('gravatar') || host.contains('libravatar') {
			query = 's=128'
		} else if base_host := task.provider.base.host() {
			if host.contains(base_host) { query = 'size=128' }
		}
		// set_query replaces an existing query, including removing it for other hosts.
		parsed.raw_query = query
		parsed.force_query = false
	}
	return AvatarResult{ url: Url{ text: parsed.str() } }
}

// V represents Result<Option<T>> with an owning result payload.
pub struct AuthorResult {
pub:
	author ?User
}

pub struct AvatarResult {
pub:
	url ?Url
}
