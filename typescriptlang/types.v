// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from Zed typescript.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module typescriptlang

import sync.arc
import sync

pub const server_name = 'typescript-language-server'
pub const old_server_path = 'node_modules/typescript-language-server/lib/cli.js'
pub const new_server_path = 'node_modules/typescript-language-server/lib/cli.mjs'

pub enum Operation {
	metadata
	load
	is_file
	exists
	read_text
	npm_latest
	should_install
	npm_install
	node_binary
	highlight_id
	workspace_settings
	log
}

pub struct Request implements Owned, IClone {
pub:
	op          Operation
	path        string
	directory   string
	package     string
	version     string
	requirement string
	pin         bool
	packages    map[string]string
}

pub struct Reply implements Owned, IClone {
pub:
	present bool
	text    string
	mtime   i64
}

pub struct Native implements Owned {
pub:
	state   string
	handler fn (&string, &Request) !Reply = missing_native
}

pub struct Host implements Owned, IClone {
pub:
	native arc.Arc[Native]
}

pub fn new_host(state string, handler fn (&string, &Request) !Reply) Host {
	return Host{ native: arc.new(Native{ state: state, handler: handler }) }
}

pub fn placeholder_host() Host { return new_host('', missing_native) }

fn missing_native(_ &string, request &Request) !Reply {
	return error('typescriptlang external service is not connected: ${request.op}')
}

fn call(host &Host, request &Request) !Reply {
	native := host.native.get()
	return native.handler(&native.state, request)!
}

pub struct Text implements Owned, IClone {
pub:
	present bool
	value   string
}

pub struct Json implements Owned, IClone {
pub:
	raw string = 'null'
}

pub struct TaskTemplate implements Owned, IClone {
pub:
	label   string
	command string
	args    []string
	cwd     Text
	tags    []string
}

pub struct Script implements Owned, IClone {
pub:
	path string
	name string
}

pub struct PackageData implements Owned, IClone {
pub mut:
	paths           map[string]string
	scripts         []Script
	package_manager Text
}

pub struct PackageJson implements Owned, IClone {
pub:
	mtime i64
	data  PackageData
}

struct Cache implements Drop {
mut:
	mutex  &sync.Mutex = unsafe { nil }
	values map[string]PackageJson
}

fn (mut cache Cache) drop() {
	unsafe { cache.values.free() }
	cache.mutex.destroy()
	unsafe { free(cache.mutex) }
}

pub struct ContextProvider implements Owned, IClone {
pub:
	host  Host
	cache arc.Arc[Cache]
}

pub fn new_context_provider(host Host) ContextProvider {
	return ContextProvider{ host: host, cache: arc.new(Cache{ mutex: sync.new_mutex() }) }
}

pub struct Adapter implements Owned, IClone {
pub:
	host Host
}

pub fn new_adapter(host Host) Adapter { return Adapter{ host: host } }

pub struct Versions implements Owned, IClone {
pub:
	typescript_version string
	server_version     string
}

pub struct Binary implements Owned, IClone {
pub:
	path      string
	arguments []string
}

pub struct InstallTask implements Owned {
pub:
	host       Host
	versions   Versions
	directory  string
	check_only bool
}

pub enum Kind {
	unknown
	class
	interface_
	enum_
	constructor
	constant
	function
	method
	property
	field
	variable
}

pub struct Completion implements Owned, IClone {
pub:
	label       string
	detail      Text
	description Text
	filter_text Text
	kind        Kind
}

pub struct Range {
pub:
	start int
	end   int
}

pub struct Run implements Owned, IClone {
pub:
	range Range
	id    string
}

pub struct CodeLabel implements Owned, IClone {
pub:
	text         string
	filter_range Range
	runs         []Run
}

pub struct ContextLocation implements Owned, IClone {
pub:
	worktree_root Text
	relative_path Text
}

pub struct BinaryResult implements Owned, IClone {
pub:
	present bool
	binary  Binary
}
