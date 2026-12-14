// SPDX-License-Identifier: GPL-3.0-or-later
module hostingprovider

import sync.arc
import modules.git.gitstatus

pub struct PullRequest implements IClone {
pub:
 number u32
 url string
}
pub struct ParsedGitRemote {
pub:
 owner arc.Arc[string]
 repo arc.Arc[string]
}
pub struct LineSelection {
pub:
 start u32
 end u32
}
pub struct BuildCommitPermalinkParams['a] {
pub:
 sha &'a string
}
pub struct BuildPermalinkParams['a] {
pub:
 sha &'a string
 // URL-escaped path using unescaped '/' as the directory separator.
 path string
 selection ?LineSelection
}
fn encode_component(value &string) string {
 mut out := ''
 hex := '0123456789ABCDEF'
 for b in value.bytes() {
  if (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || (b >= 48 && b <= 57) || b in [u8(45),46,95,126] {
   out += b.ascii_str()
  } else {
   out += '%' + hex[int(b >> 4)].ascii_str() + hex[int(b & 15)].ascii_str()
  }
 }
 return out
}
pub fn permalink_params['a](sha &'a string,path &gitstatus.RepoPath,selection ?LineSelection) BuildPermalinkParams['a] {
 mut components := []string{}
 for component in path.value.split('/') { components << encode_component(&component) }
 return BuildPermalinkParams['a]{sha:sha,path:components.join('/'),selection:selection}
}
pub struct OptionalUrl {
pub:
 url ?string
}
// HTTP client dependency: provider implementations supply their own
// network operations, with the caller retaining shared client ownership.
pub interface HttpClient {
 get(string) !string
}

// A Git hosting provider.
pub interface GitHostingProvider {
 // Returns the provider name and base URL.
 name() string
 base_url() string
 // Returns a permalink to a Git commit.
 build_commit_permalink(&ParsedGitRemote,&string) string
 // Returns a permalink to a file and/or selection.
 build_permalink(ParsedGitRemote,&string,string,?LineSelection) string
 // Returns a URL to create a pull request.
 build_create_pull_request_url(&ParsedGitRemote,&string) ?string
 // Returns whether this provider supports avatars.
 supports_avatars() bool
 // Formatted single line or range of lines for a permalink.
 format_line_number(u32) string
 format_line_numbers(u32,u32) string
 parse_remote_url(&string) ?ParsedGitRemote
 extract_pull_request(&ParsedGitRemote,&string) ?PullRequest
 commit_author_avatar_url(&string,&string,string,?string,arc.Arc[HttpClient]) !OptionalUrl
}

// Providers without optional capabilities can embed these defaults.
pub struct Defaults {}
pub fn (_ &Defaults) build_create_pull_request_url(_ &ParsedGitRemote,_ &string) ?string { return none }
pub fn (_ &Defaults) extract_pull_request(_ &ParsedGitRemote,_ &string) ?PullRequest { return none }
pub fn (_ &Defaults) commit_author_avatar_url(_ &string,_ &string,commit string,email ?string,client arc.Arc[HttpClient]) !OptionalUrl {
 drop_owned(commit)
 drop_owned(email)
 drop_owned(client)
 return OptionalUrl{}
}

// Returns a URL fragment for the given zero-based line selection.
pub fn line_fragment(provider &GitHostingProvider,selection LineSelection) string {
 if selection.start == selection.end { return provider.format_line_number(selection.start+1) }
 return provider.format_line_numbers(selection.start+1,selection.end+1)
}
pub struct GitRemote {
pub:
 host arc.Arc[GitHostingProvider]
 owner arc.Arc[string]
 repo arc.Arc[string]
}
pub fn (remote &GitRemote) clone() GitRemote {
 return GitRemote{host:remote.host.clone(),owner:remote.owner.clone(),repo:remote.repo.clone()}
}
pub fn (remote &GitRemote) debug() string {
 return 'GitRemote { host: ${remote.host.get().name()}, owner: ${*remote.owner.get()}, repo: ${*remote.repo.get()} }'
}
pub fn (remote &GitRemote) host_supports_avatars() bool { return remote.host.get().supports_avatars() }
pub fn (remote &GitRemote) avatar_url(commit string,email ?string,client arc.Arc[HttpClient]) ?string {
 result := remote.host.get().commit_author_avatar_url(remote.owner.get(),remote.repo.get(),commit,email,client) or { return none }
 return result.url
}

// State owns both provider lists. The shared entry points take V's
// reader/writer locks; no mutable reference escapes the lock scope.
pub struct GitHostingProviderRegistry {
mut:
 default_providers []arc.Arc[GitHostingProvider]
 setting_providers []arc.Arc[GitHostingProvider]
}
// Returns a new Git hosting provider registry.
pub fn new() GitHostingProviderRegistry { return GitHostingProviderRegistry{} }
// Returns all hosting providers: defaults first, then settings.
pub fn (registry &GitHostingProviderRegistry) list_hosting_providers() []arc.Arc[GitHostingProvider] {
 mut providers := []arc.Arc[GitHostingProvider]{}
 for i in 0 .. registry.default_providers.len { providers << registry.default_providers[i].clone() }
 for i in 0 .. registry.setting_providers.len { providers << registry.setting_providers[i].clone() }
 return providers
}
pub fn (mut registry GitHostingProviderRegistry) set_setting_providers(providers []arc.Arc[GitHostingProvider]) {
 registry.setting_providers = providers
}
// Adds the provided GitHostingProvider to the registry.
pub fn (mut registry GitHostingProviderRegistry) register_hosting_provider(provider arc.Arc[GitHostingProvider]) {
 registry.default_providers << provider
}
pub fn shared_list(shared registry GitHostingProviderRegistry) []arc.Arc[GitHostingProvider] {
 rlock registry { return registry.list_hosting_providers() }
}
pub fn shared_replace(shared registry GitHostingProviderRegistry,providers []arc.Arc[GitHostingProvider]) {
 lock registry { registry.set_setting_providers(providers) }
}
pub fn shared_register(shared registry GitHostingProviderRegistry,provider arc.Arc[GitHostingProvider]) {
 lock registry { registry.register_hosting_provider(provider) }
}

pub struct Parsed {
pub:
 provider arc.Arc[GitHostingProvider]
 remote ParsedGitRemote
}
pub fn parse_git_remote_url(registry &GitHostingProviderRegistry,url &string) ?Parsed {
 mut providers := registry.list_hosting_providers()
 providers.reverse_in_place()
 for providers.len > 0 {
  provider := providers.pop()
  if remote := provider.get().parse_remote_url(url) { return Parsed{provider:provider,remote:remote} }
 }
 return none
}

// Global V UI application service boundary: the host retains the shared
// registry and supplies its default initialization and replacement.
pub interface GlobalRegistry {
 try_global() ?arc.Arc[RegistryAccess]
 default_global() arc.Arc[RegistryAccess]
 set_global(arc.Arc[RegistryAccess])
}
pub interface RegistryAccess {
 list_hosting_providers() []arc.Arc[GitHostingProvider]
 set_setting_providers([]arc.Arc[GitHostingProvider])
 register_hosting_provider(arc.Arc[GitHostingProvider])
}
pub fn global(app &GlobalRegistry) arc.Arc[RegistryAccess] {
 return app.try_global() or { panic('global GitHostingProviderRegistry is not installed') }
}
pub fn try_global(app &GlobalRegistry) ?arc.Arc[RegistryAccess] { return app.try_global() }
pub fn default_global(app &GlobalRegistry) arc.Arc[RegistryAccess] { return app.default_global() }
pub fn set_global(app &GlobalRegistry,registry arc.Arc[RegistryAccess]) { app.set_global(registry) }
