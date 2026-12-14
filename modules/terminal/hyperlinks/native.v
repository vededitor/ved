// SPDX-License-Identifier: GPL-3.0-or-later
module hyperlinks

import sync.arc
import time

pub fn new_host(id u64, callbacks HostCallbacks) Host {
	$if !ownership ? { $compile_error('hyperlinks requires V -ownership') }
	return Host{ core: arc.new(HostCore{ id: id, callbacks: callbacks }) }
}

pub fn new_missing_host() Host {
	return new_host(0, HostCallbacks{ request: missing_request,
		release_resource: no_release_resource, release_host: no_release_host })
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() { core.callbacks.release_host(core.id) }

@[markused]
fn (mut handle Handle) drop() {
	release_handle(&handle)
	handle.host.drop()
}

fn release_handle(handle &Handle) {
	core := handle.host.core.get()
	core.callbacks.release_resource(core.id, handle.kind, handle.id)
}

// Transfers the native Term ownership to V. Host callbacks must accept its ID.
pub fn new_term(host &Host, native_id u64) Term {
	return Term{ resource: Handle{ id: native_id, kind: .terminal, host: host.clone() } }
}

fn call(host &Host, request Request) !Reply {
	core := host.core.get()
	return core.callbacks.request(core.id, &request)
}

fn emit_log(host &Host, level LogLevel, message string) {
	core := host.core.get()
	core.callbacks.log(core.id, level, &message)
}

fn clock_now(host &Host) u64 {
	core := host.core.get()
	return core.callbacks.now_ns(core.id)
}

fn compile_regex(host &Host, pattern &string, kind ResourceKind) !Handle {
	reply := call(host, Request{ op: .compile, kind: kind, text: pattern.clone() })!
	return Handle{ id: reply.resource, kind: kind, host: host.clone() }
}

fn cell_at(term &Term, point Point) !Cell {
	reply := call(&term.resource.host, Request{ op: .cell, resource: term.resource.id, point: point })!
	return reply.cell.clone()
}

fn move_point(term &Term, point Point, boundary Boundary, direction Direction, count int) !Point {
	reply := call(&term.resource.host, Request{ op: .move_point, resource: term.resource.id, point: point,
		boundary: boundary, direction: direction, count: count })!
	return reply.point
}

fn line_bounds(term &Term, point Point) !Range {
	reply := call(&term.resource.host, Request{ op: .line_bounds, resource: term.resource.id, point: point })!
	return reply.range
}

fn iterate_after(term &Term, point Point, end Point) !Handle {
	reply := call(&term.resource.host, Request{ op: .iterate_after, resource: term.resource.id,
		point: point, other_point: end })!
	return Handle{ id: reply.resource, kind: .grid_iterator, host: term.resource.host.clone() }
}

fn next_cell(cursor &Handle) !Reply {
	return call(&cursor.host, Request{ op: .next_cell, kind: .grid_iterator, resource: cursor.id })
}

fn expand_wide(term &Term, point Point, direction Direction) !Point {
	reply := call(&term.resource.host, Request{ op: .expand_wide, resource: term.resource.id,
		point: point, direction: direction })!
	return reply.point
}

fn bounds_to_string(term &Term, range Range) !string {
	reply := call(&term.resource.host, Request{ op: .bounds_to_string, resource: term.resource.id,
		point: range.start, other_point: range.end })!
	return reply.text.clone()
}

fn url_matches(term &Term, regex &Handle, range Range) !Handle {
	reply := call(&regex.host, Request{ op: .url_matches, kind: .url_regex, resource: regex.id,
		other_resource: term.resource.id, point: range.start, other_point: range.end, direction: .right })!
	return Handle{ id: reply.resource, kind: .url_iterator, host: regex.host.clone() }
}

fn next_match(cursor &Handle) !Reply {
	return call(&cursor.host, Request{ op: .next_match, kind: .url_iterator, resource: cursor.id })
}

fn regex_captures(regex &Handle, line &string) !Handle {
	reply := call(&regex.host, Request{ op: .captures, kind: .path_regex, resource: regex.id, text: line.clone() })!
	return Handle{ id: reply.resource, kind: .path_iterator, host: regex.host.clone() }
}

fn next_capture(cursor &Handle) !Reply {
	return call(&cursor.host, Request{ op: .next_capture, kind: .path_iterator, resource: cursor.id })
}

fn parse_url(host &Host, text &string) !ParsedUrl {
	reply := call(host, Request{ op: .parse_url, text: text.clone() })!
	return reply.url.clone()
}

fn url_to_file_path(host &Host, url &ParsedUrl, style PathStyle) !string {
	reply := call(host, Request{ op: .url_to_file_path, url: url.clone(), path_style: style })!
	return reply.text.clone()
}

fn missing_request(_ u64, request &Request) !Reply {
	return error('missing hyperlinks native adapter: ${request.op}')
}

fn no_release_resource(_ u64, _ ResourceKind, _ u64) {}
fn no_release_host(_ u64) {}
fn monotonic_now(_ u64) u64 { return time.sys_mono_now() }
fn default_log(_ u64, _ LogLevel, message &string) { eprintln(*message) }

