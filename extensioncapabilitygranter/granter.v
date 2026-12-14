// Zed crates/extension_host/src/capability_granter.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module extensioncapabilitygranter

pub enum CapabilityKind { process_exec download_file npm_install_package }
pub struct Capability {
pub:
	kind CapabilityKind
	command string
	args []string
	pattern string
}
// The extension manifest and capability matching logic are sibling services.
// Missing or denied permissions must fail closed, never authorize implicitly.
pub interface CapabilityPolicy {
	allow_exec(manifest_id u64, command &string, args &[]string) !
	allows_exec(capability &Capability, command &string, args &[]string) bool
	allows_download(capability &Capability, url &string) bool
	allows_npm(capability &Capability, package_name &string) bool
}
pub struct CapabilityGranter {
	granted_capabilities []Capability
	// The extension host retains the referenced immutable manifest.
	manifest_id u64
}
pub fn new(granted_capabilities []Capability, manifest_id u64) CapabilityGranter {
	return CapabilityGranter{granted_capabilities: granted_capabilities, manifest_id: manifest_id}
}
pub fn (g &CapabilityGranter) grant_exec(desired_command &string, desired_args &[]string, policy &CapabilityPolicy) ! {
	policy.allow_exec(g.manifest_id, desired_command, desired_args)!
	for i in 0 .. g.granted_capabilities.len {
		capability := &g.granted_capabilities[i]
		if capability.kind == .process_exec && policy.allows_exec(capability, desired_command, desired_args) { return }
	}
	return error('capability for process:exec ${*desired_command} ${*desired_args} is not granted by the extension host')
}
pub fn (g &CapabilityGranter) grant_download_file(desired_url &string, policy &CapabilityPolicy) ! {
	for i in 0 .. g.granted_capabilities.len {
		capability := &g.granted_capabilities[i]
		if capability.kind == .download_file && policy.allows_download(capability, desired_url) { return }
	}
	return error('capability for download_file ${*desired_url} is not granted by the extension host')
}
pub fn (g &CapabilityGranter) grant_npm_install_package(package_name &string, policy &CapabilityPolicy) ! {
	for i in 0 .. g.granted_capabilities.len {
		capability := &g.granted_capabilities[i]
		if capability.kind == .npm_install_package && policy.allows_npm(capability, package_name) { return }
	}
	return error('capability for npm:install ${*package_name} is not granted by the extension host')
}
