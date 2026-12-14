// Zed crates/git_hosting_providers/src/providers/gerrit.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module gerritprovider

pub struct Gerrit {
	name string
	base_url string
}
pub fn new(name string, base_url string) Gerrit {
	return Gerrit{name:name,base_url:base_url}
}
pub fn (g &Gerrit) name() string { return g.name.clone() }
pub fn (g &Gerrit) base_url() string { return g.base_url.clone() }
pub fn (g &Gerrit) supports_avatars() bool { return false }
pub fn (g &Gerrit) format_line_number(line u32) string { return line.str() }
pub fn (g &Gerrit) format_line_numbers(start_line u32, _ u32) string { return start_line.str() }
pub struct RemoteUrl {
pub:
	host string
	path_segments []string
}
pub struct ParsedGitRemote {
pub:
	owner string
	repo string
}
pub struct Selection {
pub:
	start_line u32
	end_line u32
}
// Git's remote parser and URL joiner supply SCP-style and URL semantics.
pub interface UrlHost {
	parse_remote(url &string) ?RemoteUrl
	host(url &string) ?string
	join(base &string, path &string) !string
	set_fragment(url string, fragment ?string) string
	line_fragment(selection Selection) string
}
pub fn (g &Gerrit) parse_remote_url(url &string, host &UrlHost) ?ParsedGitRemote {
	remote := host.parse_remote(url) or { return none }
	base_host := host.host(&g.base_url) or { return none }
	if remote.host != base_host { return none }
	mut repo := remote.path_segments.join('/')
	for repo.starts_with('a/') { repo = repo[2..] }
	for repo.ends_with('.git') { repo = repo[..repo.len-4] }
	return ParsedGitRemote{owner:'',repo:repo}
}
pub fn (g &Gerrit) build_commit_permalink(remote &ParsedGitRemote, sha &string, host &UrlHost) !string {
	path := '${remote.repo}/+/${*sha}'
	return host.join(&g.base_url,&path)
}
pub fn (g &Gerrit) build_permalink(remote ParsedGitRemote, sha string, path string, selection ?Selection, host &UrlHost) !string {
	relative := '${remote.repo}/+/${sha}/${path}'
	url := host.join(&g.base_url,&relative)!
	mut fragment := ?string(none)
	if range := selection { fragment = host.line_fragment(range) }
	return host.set_fragment(url,fragment)
}
