// SPDX-License-Identifier: GPL-3.0-or-later
module agentserverstore

// Retain the original native allocation at every resource-copy site. A native
// ID is never sufficient to recreate an owner, and immutable data can be copied.
pub fn clone_native_values(values &[]Native) []Native {
	mut copies := []Native{}
	for value in values { copies << value.clone() }
	return copies
}

pub fn (lease &AgentInstallationLease) clone() AgentInstallationLease {
	return AgentInstallationLease{ path: lease.path.clone(), locks: clone_native_values(&lease.locks) }
}

pub fn (resolved &ResolvedAgentServerCommand) clone() ResolvedAgentServerCommand {
	mut leases := []AgentInstallationLease{}
	borrowed_leases := &resolved.installation_leases
	for lease in borrowed_leases { leases << lease.clone() }
	return ResolvedAgentServerCommand{ command: resolved.command.clone(), installation_leases: leases }
}

pub fn (agent &ExternalAgentServer) clone() ExternalAgentServer {
	return ExternalAgentServer{
		kind:                   agent.kind
		name:                   agent.name.clone()
		custom_command:         agent.custom_command.clone()
		version_value:          agent.version_value.clone()
		installation_dir:       agent.installation_dir.clone()
		targets:                agent.targets.clone()
		settings_env:           agent.settings_env.clone()
		distribution_env:       agent.distribution_env.clone()
		package:                agent.package.clone()
		args:                   agent.args.clone()
		project_id:             agent.project_id
		services:               clone_native_values(&agent.services)
		new_version_senders:    clone_native_values(&agent.new_version_senders)
		loading_status_senders: clone_native_values(&agent.loading_status_senders)
	}
}

pub fn (entry &ExternalAgentEntry) clone() ExternalAgentEntry {
	return ExternalAgentEntry{ server: entry.server.clone(), icon: entry.icon.clone(), display_name: entry.display_name.clone(), source: entry.source }
}
