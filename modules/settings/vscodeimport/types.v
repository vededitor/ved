// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from Zed vscode_import.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module vscodeimport

import sync.arc

pub enum Source {
	vscode
	cursor
}

pub fn (source Source) str() string { return if source == .vscode { 'VS Code' } else { 'Cursor' } }

pub enum Platform {
	windows
	linux
	macos
	freebsd
}

pub enum Operation {
	candidate_paths
	is_file
	load
}

pub struct Request implements Owned, IClone {
pub:
	op     Operation
	source Source
	path   string
}

pub struct Reply implements Owned, IClone {
pub:
	present bool
	text    string
	paths   []string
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
	return error('vscodeimport external service is not connected: ${request.op}')
}

fn call(host &Host, request &Request) !Reply {
	native := host.native.get()
	return native.handler(&native.state, request)!
}

// Typed stand-ins for settings crate schema types. Values are serialized JSON;
// absent keys mean Rust None and present false/zero values remain present.
pub struct Section implements Owned, IClone {
pub mut:
	fields map[string]string
}

pub struct SettingsContent implements Owned, IClone {
pub:
	sections map[string]Section
	values   Section
}

pub struct VsCodeSettings implements Owned, IClone {
pub:
	source   Source
	path     arc.Arc[string]
	platform Platform
	content  map[string]string
}

pub struct Fonts implements Owned, IClone {
pub:
	primary   ?string
	fallbacks []string
}
