module javascriptdap

import sync.arc
import json2

pub const adapter_name = 'JavaScript'
pub const adapter_npm_name = 'vscode-js-debug'
pub const adapter_path = 'js-debug/src/dapDebugServer.js'
pub const dwarf_package_name = '@vscode/dwarf-debugging'
pub const dwarf_package_version = '0.0.2'

pub struct JsDebugAdapter implements Owned {
	checked arc.Atomic[bool]
}

pub fn new_adapter() JsDebugAdapter {
	return JsDebugAdapter{ checked: arc.new_atomic(false) }
}

pub struct JsonValue implements Owned, IClone {
pub:
	encoded string = 'null'
}

pub fn json_value(encoded string) !JsonValue {
	_ := json2.decode[json2.Any](encoded.clone())!
	return JsonValue{ encoded: encoded }
}

pub struct ReleaseAsset implements Owned, IClone {
pub:
	name string
	browser_download_url string
}

pub struct Release implements Owned, IClone {
pub:
	tag_name string
	assets []ReleaseAsset
}

pub struct AdapterVersion implements Owned, IClone {
pub:
	tag_name string
	url string
}

pub struct InstalledVersion implements Owned, IClone {
pub:
	version ?string
}

pub struct Package implements Owned, IClone {
pub:
	name string
	version string
}

pub struct TcpConnection implements Owned, IClone {
pub:
	host string = '127.0.0.1'
	port u16
	timeout u64
}

pub struct DebugTaskDefinition implements Owned, IClone {
pub:
	config JsonValue
	tcp_connection ?TcpConnection
}

pub struct Overrides implements Owned, IClone {
pub:
	path ?string
	args ?[]string
	env ?map[string]string
}

pub enum RequestKind {
	launch
	attach
}

pub struct StartDebuggingRequestArguments implements Owned, IClone {
pub:
	configuration JsonValue
	request RequestKind
}

pub struct DebugAdapterBinary implements Owned, IClone {
pub:
	command ?string
	arguments []string
	cwd ?string
	envs map[string]string
	connection ?TcpConnection
	request_args StartDebuggingRequestArguments
}

pub struct Launch implements Owned, IClone {
pub:
	program string
	args []string
	env map[string]string
	cwd ?string
}

pub struct Attach implements Copy {
pub:
	process_id ?u64
}

pub type DebugRequest = Attach | Launch

pub struct ZedDebugConfig implements Owned, IClone {
pub:
	adapter string
	label string
	request DebugRequest
	stop_on_entry ?bool
}

pub struct DebugScenario implements Owned, IClone {
pub:
	adapter string
	label string
	config JsonValue
	build ?string
	tcp_connection ?TcpConnection
}

// Typed host boundaries for unavailable sibling services. Arc preserves the
// shared DapDelegate ownership; every service call borrows the same allocation.
pub struct Delegate implements Owned {
pub:
	worktree_root string
	headless bool
	latest_release fn (&string, bool, bool) !Release = missing_release
	debug_adapters_dir fn () !string = missing_directory
	read_dir fn (&string) ![]string = missing_read_dir
	npm_installed_version fn (&string, &string) !InstalledVersion = missing_npm_version
	npm_install_packages fn (&string, &[]Package) ! = missing_npm_install
	node_binary fn () !string = missing_node
	configure_tcp fn (&TcpConnection) !TcpConnection = missing_tcp
	download_adapter fn (&string, &AdapterVersion) ! = missing_download
	output_to_console fn (&string) = discard_output
	log_error fn (&string) = discard_output
}

pub fn shared_delegate(delegate Delegate) arc.Arc[Delegate] { return arc.new(delegate) }
fn missing_release(_ &string, _ bool, _ bool) !Release { return error('latest_github_release host is unavailable') }
fn missing_directory() !string { return error('debug_adapters_dir host is unavailable') }
fn missing_read_dir(_ &string) ![]string { return error('filesystem read_dir host is unavailable') }
fn missing_npm_version(_ &string, _ &string) !InstalledVersion { return error('npm_package_installed_version host is unavailable') }
fn missing_npm_install(_ &string, _ &[]Package) ! { return error('npm_install_packages host is unavailable') }
fn missing_node() !string { return error('node runtime binary_path host is unavailable') }
fn missing_tcp(_ &TcpConnection) !TcpConnection { return error('configure_tcp_connection host is unavailable') }
fn missing_download(_ &string, _ &AdapterVersion) ! { return error('download_adapter_from_github GzipTar host is unavailable') }
fn discard_output(_ &string) {}
