// Zed crates/agent_servers/src/agent_servers.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module agentserversapi

import net.urllib

// The application retains the shared store and watch senders, and transfers
// the delegate to the connection task. The IDs below are host handles.
pub struct AgentServerDelegate {
pub:
	store u64
	new_version_available ?u64
	loading_status ?u64
}
pub fn new_delegate(store u64, new_version_tx ?u64, loading_status_tx ?u64) AgentServerDelegate {
	return AgentServerDelegate{store: store, new_version_available: new_version_tx, loading_status: loading_status_tx}
}
pub struct AgentConnection {
pub:
	handle u64
}
// Missing ACP, settings and V UI application services. Config values use
// owned JSON until the sibling ACP model is attached.
pub interface AgentServer {
	logo() string
	agent_id() string
	connect(delegate AgentServerDelegate, project u64) !AgentConnection
	type_id() u64
	default_mode() ?string
	set_default_mode(mode_id ?string, fs u64)
	default_config_option(config_id &string) ?string
	set_default_config_option(config_id &string, value ?string, fs u64)
	favorite_config_option_value_ids(config_id &string) map[string]bool
	toggle_favorite_config_option_value(config_id string, value_id string, should_be_favorite bool, fs u64)
}
// Default methods are standalone helpers; concrete servers may override.
pub fn default_mode() ?string { return none }
pub fn set_default_mode(_ ?string, _ u64) {}
pub fn default_config_option(_ &string) ?string { return none }
pub fn set_default_config_option(_ &string, _ ?string, _ u64) {}
pub fn favorite_config_option_value_ids(_ &string) map[string]bool { return map[string]bool{} }
pub fn toggle_favorite_config_option_value(_ string, _ string, _ bool, _ u64) {}
// Rust Rc downcasting maps to a checked host type ID, retaining the owner.
// The actual cast to a concrete ACP server remains the host's responsibility.
pub fn downcast(server AgentServer, expected_type u64) ?AgentServer {
	if server.type_id() != expected_type { return none }
	return server
}
pub interface ProxyHost {
	proxy_url() ?string
	read_no_proxy_from_env() ?string
}
// Load the default proxy environment variables to pass through to the agent
pub fn load_proxy_env(host &ProxyHost) map[string]string {
	mut env := map[string]string{}
	mut has_proxy := false
	if proxy := host.proxy_url() {
		if parsed := urllib.parse(proxy.clone()) {
			key := if parsed.scheme == 'https' { 'HTTPS_PROXY' } else { 'HTTP_PROXY' }
			env[key] = proxy
			has_proxy = true
		}
	}
	if no_proxy := host.read_no_proxy_from_env() {
		env['NO_PROXY'] = no_proxy
	} else if has_proxy {
		// We sometimes need local MCP servers that we don't want to proxy
		env['NO_PROXY'] = 'localhost,127.0.0.1'
	}
	return env
}
