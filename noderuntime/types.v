module noderuntime

import sync.arc

pub const node_ca_certs_env_var = 'NODE_EXTRA_CA_CERTS'
pub const managed_node_version = 'v24.22.1'

pub struct NodePaths implements IClone { pub: node string npm string }
pub struct NodeBinaryOptions implements IClone { pub: allow_path_lookup bool allow_binary_download bool use_paths ?NodePaths }

pub struct NpmCommand implements IClone {
pub:
	path string
	args []string
	env map[string]string
	current_dir string
	kill_on_drop bool
}
pub struct CommandOutput implements IClone { pub: success bool status string stdout []u8 stderr []u8 }
pub struct OptionalString { pub: value ?string }
pub struct OptionalVersion { pub: value ?Version }
pub struct OptionsValue { pub: value ?NodeBinaryOptions }
pub struct Platform implements IClone { pub: os string arch string }
pub enum ArchiveType { tar_gz zip }
pub enum LogLevel { debug info warn error }
pub struct Timestamp { pub: seconds i64 nanos u32 }
pub fn (a &Timestamp) before_or_equal(b &Timestamp) bool { return a.seconds < b.seconds || (a.seconds == b.seconds && a.nanos <= b.nanos) }

// Native identities have a single owning destructor; shared users own Arcs.
pub struct NativeResource implements Drop {
pub:
	id u64
	release fn (u64) = missing_release
mut:
	released bool
}
fn missing_release(id u64) { if id != 0 { panic('missing noderuntime native resource release') } }
@[markused]
fn (mut resource NativeResource) drop() { if resource.released { return }; resource.released = true; resource.release(resource.id) }
pub struct HttpClient { pub: native NativeResource blocked bool }
pub struct OptionsReceiver { pub: native NativeResource fixed bool initial ?NodeBinaryOptions }
pub struct ShellEnvSignal { pub: native NativeResource canceled bool }
pub struct Download { pub: body arc.Arc[noderuntime.NativeResource] }
pub struct ProxyUrl implements IClone { pub: serialized string host string host_is_domain bool }
pub struct OptionalProxy { pub: value ?ProxyUrl }

pub struct VersionRequirement {
pub:
	native arc.Arc[noderuntime.NativeResource]
	matches fn (&NativeResource, &Version) bool = missing_requirement
}
fn missing_requirement(_ &NativeResource, _ &Version) bool { panic('missing noderuntime semver VersionReq::matches dependency') }
pub fn (requirement &VersionRequirement) accepts(version &Version) bool { return requirement.matches(requirement.native.get(), version) }

pub struct NpmInfo implements IClone {
pub:
	latest ?Version
	versions []Version
	time map[string]string
}

pub enum RuntimeKind { managed system unavailable }
pub struct RuntimeErrorText { pub: text string }
pub struct RuntimeInstance implements IClone {
pub:
	kind RuntimeKind
	installation_path string
	node string
	npm string
	scratch_dir string
	platform Platform
	error_text ?arc.Arc[noderuntime.RuntimeErrorText]
}
pub fn (instance &RuntimeInstance) boxed_clone() RuntimeInstance { return instance.clone() }
pub fn unavailable_instance(message string) RuntimeInstance { return RuntimeInstance{kind: .unavailable, error_text: arc.new(RuntimeErrorText{text: message})} }
fn (instance &RuntimeInstance) unavailable_error() string { if value := instance.error_text { return value.get().text.clone() }; return 'Node runtime unavailable' }
pub fn (instance &RuntimeInstance) binary_path() !string {
	return match instance.kind {
		.managed { part := node_relative_path(&instance.platform); native_join(&instance.installation_path, &part, &instance.platform) }
		.system { instance.node.clone() }
		.unavailable { return error(instance.unavailable_error()) }
	}
}

pub struct SystemNode implements IClone { path_value string version_value Version }
pub fn (node &'a SystemNode) path['a]() &'a string { return &node.path_value }
pub fn (node &'a SystemNode) version['a]() &'a Version { return &node.version_value }

pub enum DiscoveryErrorKind { current_directory not_found probe unsuccessful_exit invalid_version too_old }
pub struct NodeDiscoveryError {
pub:
	kind DiscoveryErrorKind
	path string
	detail string
	output CommandOutput
	version Version
}
pub fn (_ &NodeDiscoveryError) code() int { return 0 }
pub fn (failure &NodeDiscoveryError) msg() string {
	return match failure.kind {
		.current_directory { 'Could not read the current directory while looking for Node.js: ${failure.detail}' }
		.not_found { 'Node.js executable "${failure.path}" was not found. Install Node.js 22.0.0 or newer, or configure its executable path.' }
		.probe { 'Could not run Node.js at "${failure.path}": ${failure.detail}. Check that the configured executable can run.' }
		.unsuccessful_exit { 'Node.js at "${failure.path}" failed its version check (${failure.output.status}). Check the Node.js installation.\nstdout: ${lossy_utf8(&failure.output.stdout)}\nstderr: ${lossy_utf8(&failure.output.stderr)}' }
		.invalid_version { 'Node.js at "${failure.path}" reported an invalid version: "${lossy_utf8(&failure.output.stdout)}". Configure a Node.js 22.0.0 or newer executable.' }
		.too_old { 'Node.js at "${failure.path}" is too old (${failure.version}). Install Node.js 22.0.0 or newer, or configure a newer executable.' }
	}
}
pub enum DetectErrorKind { not_in_path other }
pub struct DetectError { pub: kind DetectErrorKind detail string }
pub fn (_ &DetectError) code() int { return 0 }
pub fn (failure &DetectError) msg() string { return if failure.kind == .not_in_path { "system Node.js wasn't found on PATH: ${failure.detail}" } else { 'checking system Node.js failed with error: ${failure.detail}' } }
pub enum FileErrorKind { not_found other }
pub struct FileError { pub: kind FileErrorKind detail string }
pub fn (_ &FileError) code() int { return 0 }
pub fn (failure &FileError) msg() string { return failure.detail.clone() }

// Each operation is implemented by a native async adapter on a worker/executor.
// Their ordering, retry/cache policy and command construction remain in V.
pub interface Host {
mut:
	log_event(level LogLevel, message string)
	platform() !Platform
	data_directory() !string
	environment(name &string) !OptionalString
	options_current(receiver &OptionsReceiver) !OptionsValue
	options_changed(receiver &OptionsReceiver) !
	wait_shell_environment(signal &ShellEnvSignal) !
	which_in(path &string, search_path ?&string, directory &string) !string
	which(path &string) !string
	absolute(path &string) !string
	metadata(path &string) !
	create_directory(path &string, recursive bool) !
	remove_directory_all(path &string) !
	write_file(path &string, contents []u8) !
	read_file(path &string) !string
	execute(command NpmCommand) !CommandOutput
	proxy(client &HttpClient) !OptionalProxy
	proxy_with_ipv4(proxy &ProxyUrl, address &string) !string
	get_download(client &HttpClient, url &string, follow_redirects bool) !Download
	unpack_archive(download Download, archive ArchiveType, destination &string) !
	parse_rfc3339(text &string) !Timestamp
}
pub struct MissingHost {}

const literal_current_directory = '.'
const literal_path = 'PATH'
const literal_blank_global_npmrc = 'blank_global_npmrc'
const literal_blank_user_npmrc = 'blank_user_npmrc'
const literal_cache = 'cache'
const literal_info = 'info'
const literal_install = 'install'
const literal_node = 'node'
const literal_node_modules = 'node_modules'
const literal_npm = 'npm'
const literal_npm_work = 'npm-work'
const literal_package_json = 'package.json'
