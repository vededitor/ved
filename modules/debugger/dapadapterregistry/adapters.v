// SPDX-License-Identifier: GPL-3.0-or-later
module dapadapterregistry

import sync.arc
import json2
import modules.tasks.taskdebugformat

pub struct Service implements Owned, IClone {
pub:
	name string
}

pub struct CommandPath implements Owned {
pub:
	value ?string
}

pub struct HttpResponse implements Owned {
pub:
	status int
	body   []u8
}

pub struct HttpClient {
pub:
	get fn (&string, bool) !HttpResponse = unavailable_http
}

pub struct Fs {
pub:
	adapters_dir     fn () !string           = unavailable_dir
	exists           fn (&string) !bool      = unavailable_exists
	create_dir       fn (&string) !          = unavailable_path
	write_file       fn (&string, &[]u8) !   = unavailable_write
	extract_gzip_tar fn (&string, &[]u8) !   = unavailable_write
	extract_zip      fn (&string, &string) ! = unavailable_zip
	list_entries     fn (&string) ![]string  = unavailable_list
	remove_entry     fn (&string) !          = unavailable_path
}

pub struct DelegateHooks {
pub:
	worktree       u64
	headless       bool
	console        fn (string) !             = unavailable_console
	warn           fn (string)               = discard_log
	which          fn (&string) !CommandPath = unavailable_which
	read_text_file fn (&string) !string      = unavailable_read
	shell_env      fn () !map[string]string  = unavailable_env
}

pub struct DapDelegate implements Owned, Drop {
	root       arc.Arc[string]
	http       arc.Arc[HttpClient]
	filesystem arc.Arc[Fs]
	node       arc.Arc[Service]
	toolchains arc.Arc[Service]
	hooks      DelegateHooks
}

pub fn new_delegate(root string, filesystem Fs, http HttpClient, hooks DelegateHooks) DapDelegate {
	return DapDelegate{ root: arc.new(root), filesystem: arc.new(filesystem), http: arc.new(http), node: arc.new(Service{ name: 'node_runtime' }), toolchains: arc.new(Service{ name: 'language_toolchain_store' }), hooks: hooks }
}

pub fn (mut delegate DapDelegate) drop() {
	delegate.root.drop()
	delegate.http.drop()
	delegate.filesystem.drop()
	delegate.node.drop()
	delegate.toolchains.drop()
}

pub fn (delegate &DapDelegate) worktree_id() u64 { return delegate.hooks.worktree }

pub fn (delegate &'a DapDelegate) worktree_root_path['a]() &'a string { return delegate.root.get() }

pub fn (delegate &DapDelegate) http_client() arc.Arc[HttpClient] { return delegate.http.clone() }

pub fn (delegate &DapDelegate) node_runtime() arc.Arc[Service] { return delegate.node.clone() }

pub fn (delegate &DapDelegate) toolchain_store() arc.Arc[Service] {
	return delegate.toolchains.clone()
}

pub fn (delegate &DapDelegate) fs() arc.Arc[Fs] { return delegate.filesystem.clone() }

pub fn (delegate &DapDelegate) output_to_console(message string) ! {
	delegate.hooks.console(message)!
}

pub fn (delegate &DapDelegate) which(command &string) !CommandPath {
	return delegate.hooks.which(command)!
}

pub fn (delegate &DapDelegate) read_text_file(path &string) !string {
	return delegate.hooks.read_text_file(path)!
}

pub fn (delegate &DapDelegate) shell_env() !map[string]string { return delegate.hooks.shell_env()! }

pub fn (delegate &DapDelegate) is_headless() bool { return delegate.hooks.headless }

pub struct AsyncApp implements Owned {
pub mut:
	notifications int
}

pub struct UserOverrides implements Owned {
pub:
	installed_path ?string
	args           ?[]string
	env            ?map[string]string
}

pub struct AdapterHooks {
pub:
	config_from_zed_format  fn (taskdebugformat.ZedDebugConfig) !taskdebugformat.DebugScenario                       = unavailable_config
	get_binary              fn (&DapDelegate, &DebugTaskDefinition, UserOverrides, mut AsyncApp) !DebugAdapterBinary = unavailable_binary
	dap_schema              fn () !string = unavailable_schema
	request_kind            fn (&string) !StartDebuggingRequestArgumentsRequest = default_request_kind
	language_name           fn () ?string = no_language
	label_for_child_session fn (&StartDebuggingRequestArguments) ?string = no_label
	compact_child_session   bool
	prefer_thread_name      bool
}

pub struct DebugAdapter implements Owned {
	adapter_name DebugAdapterName @[required]
	hooks        AdapterHooks
}

pub fn new_adapter(name DebugAdapterName, hooks AdapterHooks) DebugAdapter {
	return DebugAdapter{ adapter_name: name, hooks: hooks }
}

pub fn (adapter &DebugAdapter) name() DebugAdapterName { return adapter.adapter_name.clone() }

pub fn (adapter &DebugAdapter) config_from_zed_format(config taskdebugformat.ZedDebugConfig) !taskdebugformat.DebugScenario {
	return adapter.hooks.config_from_zed_format(config)!
}

pub fn (adapter &DebugAdapter) get_binary(delegate &DapDelegate, config &DebugTaskDefinition, overrides UserOverrides, mut app AsyncApp) !DebugAdapterBinary {
	return adapter.hooks.get_binary(delegate, config, overrides, mut app)!
}

pub fn (adapter &DebugAdapter) adapter_language_name() ?string {
	return adapter.hooks.language_name()
}

pub fn (adapter &DebugAdapter) dap_schema() !string { return adapter.hooks.dap_schema()! }

pub fn (adapter &DebugAdapter) label_for_child_session(args &StartDebuggingRequestArguments) ?string {
	return adapter.hooks.label_for_child_session(args)
}

pub fn (adapter &DebugAdapter) compact_child_session() bool {
	return adapter.hooks.compact_child_session
}

pub fn (adapter &DebugAdapter) prefer_thread_name() bool { return adapter.hooks.prefer_thread_name }

pub fn (adapter &DebugAdapter) request_kind(config &string) !StartDebuggingRequestArgumentsRequest {
	return adapter.hooks.request_kind(config)!
}

pub fn default_request_kind(config &string) !StartDebuggingRequestArgumentsRequest {
	value := json2.decode[json2.Any](*config)!
	if value is map[string]json2.Any {
		if request := value['request'] {
			if request is string {
				if request == 'launch' {
					return StartDebuggingRequestArgumentsRequest{ kind: .launch }
				}
				if request == 'attach' {
					return StartDebuggingRequestArgumentsRequest{ kind: .attach }
				}
			}
		}
	}
	return error("missing or invalid `request` field in config. Expected 'launch' or 'attach'")
}

fn unavailable_http(_ &string, _ bool) !HttpResponse {
	return error('HTTP client is not connected')
}

fn unavailable_dir() !string { return error('debug adapter directory is not connected') }

fn unavailable_exists(_ &string) !bool {
	return error('filesystem existence service is not connected')
}

fn unavailable_path(_ &string) ! { return error('filesystem service is not connected') }

fn unavailable_write(_ &string, _ &[]u8) ! {
	return error('archive/filesystem service is not connected')
}

fn unavailable_zip(_ &string, _ &string) ! {
	return error('ZIP extraction service is not connected')
}

fn unavailable_list(_ &string) ![]string {
	return error('directory listing service is not connected')
}

fn unavailable_console(_ string) ! { return error('debug console is not connected') }

fn discard_log(_ string) {}

fn unavailable_which(_ &string) !CommandPath {
	return error('command lookup service is not connected')
}

fn unavailable_read(_ &string) !string { return error('text file service is not connected') }

fn unavailable_env() !map[string]string {
	return error('shell environment service is not connected')
}

fn unavailable_config(_ taskdebugformat.ZedDebugConfig) !taskdebugformat.DebugScenario {
	return error('debug adapter configuration service is not connected')
}

fn unavailable_binary(_ &DapDelegate, _ &DebugTaskDefinition, _ UserOverrides, mut _ AsyncApp) !DebugAdapterBinary {
	return error('debug adapter binary service is not connected')
}

fn unavailable_schema() !string { return error('debug adapter schema is not connected') }

fn no_language() ?string { return none }

fn no_label(_ &StartDebuggingRequestArguments) ?string { return none }
