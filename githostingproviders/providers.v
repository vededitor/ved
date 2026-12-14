// Zed crates/git_hosting_providers/src/git_hosting_providers.rs
// @ 1ee5d079e0c70319134f3579db345be210b808bb.
module githostingproviders

import sync.arc
import net.urllib

pub enum ProviderKind {
	azure
	bitbucket
	chromium
	forgejo
	gitea
	gitee
	github
	gitlab
	source_hut
	tangled
}

// Typed registry/provider boundary for the existing sibling hosting providers.
// Concrete provider implementations remain in their respective modules.
pub struct Provider {
pub:
	kind ProviderKind
	host string
}

pub interface ProviderRegistry {
	register_hosting_provider(provider arc.Arc[Provider])
}

pub interface GitRepository {
	remote_url(name string) ?string
}

pub interface ProviderFactory {
	init_settings()
	public_instance(kind ProviderKind) Provider
	from_remote_url(kind ProviderKind, remote_url &string) !Provider
}

// Initializes the Git hosting providers.
pub fn init(factory &ProviderFactory, registry &arc.Arc[ProviderRegistry]) {
	factory.init_settings()
	for kind in [ProviderKind.azure, .bitbucket, .chromium, .forgejo, .gitea, .gitee, .github, .gitlab, .source_hut, .tangled] {
		registry.get().register_hosting_provider(arc.new(factory.public_instance(kind)))
	}
}

// Registers additional Git hosting providers.
//
// These require information from the Git repository to construct, so their
// registration is deferred until we have a Git repository initialized.
// The task owns its Arc handles; the caller may move clones to its executor.
pub fn register_additional_providers(registry arc.Arc[ProviderRegistry], repository arc.Arc[GitRepository], factory &ProviderFactory) {
	origin_url := repository.get().remote_url('origin') or { return }
	for kind in [ProviderKind.gitlab, .github, .forgejo, .gitea, .bitbucket, .source_hut] {
		if provider := factory.from_remote_url(kind, &origin_url) {
			registry.get().register_hosting_provider(arc.new(provider))
			return
		}
	}
}

pub fn get_host_from_git_remote_url(remote_url &string) !string {
	if remote_url.starts_with('git@') {
		mut rest := (*remote_url)[4..].clone()
		for rest.starts_with('git@') { rest = rest[4..].clone() }
		if colon := rest.index(':') { return rest[..colon].clone() }
	}
	url := urllib.parse(*remote_url) or { return error('URL has no host') }
	host := url.hostname()
	if host.len == 0 { return error('URL has no host') }
	return host
}
