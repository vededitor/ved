// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from Zed go.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module golang

import sync.arc

pub const server_name = 'gopls'

pub enum Operation {
	which
	latest_release
	command
	is_file
	read_dir
	remove
	mkdir
	rename
	notification
	log
	highlight
	semantic_rules
	initialization_settings
	workspace_settings
}

pub struct Range {
pub:
	start int
	end   int
}

pub struct Run implements IClone {
pub:
	range Range
	id    string
}

pub struct Json implements Owned, IClone {
pub:
	raw string = 'null'
}

pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub struct Entry implements IClone {
pub:
	path    string
	is_file bool
}

pub struct Request implements Owned, IClone {
pub:
	op          Operation
	path        string
	destination string
	args        []string
	env         map[string]string
	text        string
	range       Range
}

pub struct Reply implements Owned, IClone {
pub:
	present bool
	success bool
	text    string
	stderr  string
	entries []Entry
	runs    []Run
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
	return error('golang external service is not connected: ${request.op}')
}

fn call(host &Host, request &Request) !Reply {
	native := host.native.get()
	return native.handler(&native.state, request)!
}

pub struct Adapter implements Owned, IClone {
pub:
	host    Host
	windows bool
}

pub fn new_adapter(host Host, windows bool) Adapter {
	return Adapter{ host: host, windows: windows }
}

pub struct NotificationState implements Owned {
pub:
	shown arc.Atomic[bool]
}

pub fn notification_state() NotificationState {
	return NotificationState{ shown: arc.new_atomic(false) }
}

pub struct Binary implements Owned, IClone {
pub:
	path      string
	arguments []string
}

pub struct FetchTask implements Owned {
pub:
	host          Host
	version       Text
	container_dir string
	windows       bool
}

pub struct Completion implements Owned, IClone {
pub:
	label       string
	kind        Kind
	detail      Text
	filter_text Text
}

pub enum Kind {
	unknown
	module_
	constant
	variable
	struct_
	interface_
	field
	function
	method
	class
}

pub struct Symbol implements Owned, IClone {
pub:
	name string
	kind Kind
}

pub struct CodeLabel implements Owned, IClone {
pub:
	text         string
	filter_range Range
	runs         []Run
}

pub struct TaskTemplate implements Owned, IClone {
pub:
	label   string
	command string = 'go'
	args    []string
	cwd     Text
	tags    []string
}

pub enum PathStyle {
	posix
	windows
}

pub struct Capture implements Owned, IClone {
pub:
	name   string
	is_run bool
	range  Range
}

pub struct ResolvedRunnable implements Owned, IClone {
pub:
	run_range      Range
	extra_captures map[string]string
}

pub struct RunnableResolver {}

pub struct ContextProvider implements Owned, IClone {
pub:
	host Host
}
