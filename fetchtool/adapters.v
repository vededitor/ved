// SPDX-License-Identifier: GPL-3.0-or-later
module fetchtool

pub struct HttpClient implements Drop {
pub:
	id u64
	release fn (u64) = release_nothing
}

pub fn (mut client HttpClient) drop() { client.release(client.id) }

fn release_nothing(_ u64) {}

// Native clients may implement a release callback through a custom owned value
// supplied to this Arc. This simple ID is the typed transport routing boundary.

pub struct TaskLease implements Drop {
pub:
	id u64
	cancel fn (u64) @[required]
mut:
	released bool
}

pub fn (mut lease TaskLease) drop() {
	if lease.released { return }
	lease.released = true
	lease.cancel(lease.id)
}

pub struct ToolInput {
pub:
	id u64
	url string
}
pub struct InputPoll { pub: ready bool url string }
pub struct Ready { pub: ready bool }
pub struct FetchPoll { pub: ready bool text string }
pub struct ResponsePoll { pub: ready bool response HttpResponse }

pub struct Header { pub: name string value string }
pub struct HttpResponse {
pub:
	status int
	headers []Header
	body []u8
	read_error string
}

pub fn (response &HttpResponse) header(name &string) ?string {
	for index in 0 .. response.headers.len {
		if response.headers[index].name.to_lower() == name.to_lower() { return response.headers[index].value.clone() }
	}
	return none
}

pub struct ParsedUrl {
pub:
	url string
	scheme string
	host string
	port ?u16
}

pub enum PatternKind { valid ip_literal invalid }
pub struct HostPattern { pub: kind PatternKind pattern string error string }
pub enum HtmlHandler {
	webpage_chrome_remover paragraph heading list table styled_text
	wikipedia_chrome_remover wikipedia_infobox wikipedia_code code
}

// URL parsing/HostPattern/PinnedHost are Rust sibling APIs; their host adapter
// must preserve WHATWG URL joining and forbidden-address policy. None of them
// is silently replaced by a permissive parser. Repeated polls resume one task.
pub interface FetchHost {
mut:
	poll_input(input &ToolInput) !InputPoll
	cancelled(task u64) bool
	authorize_tool(task u64, title &string, url &string) !Ready
	sandboxing_enabled() bool
	unsandboxed_access_granted(task u64) bool
	authorize_host(task u64, pattern &string) !Ready
	verify_host(host &string, port u16) !Ready
	http_get(task u64, client u64, url &string, follow_redirects bool) !ResponsePoll
	parse_url(url &string) !ParsedUrl
	resolve_redirect(base &string, location &string) !ParsedUrl
	parse_host_pattern(host &string) HostPattern
	html_to_markdown(body &[]u8, handlers &[]HtmlHandler) !string
	json_pretty(body &[]u8) !string
	utf8_lossy(body &[]u8) string
	debug_string(text &string) string
}

// A deliberately unavailable transport boundary fails before authorizing or
// touching the network. Applications provide their executor-backed FetchHost.
pub fn missing_host_error() IError { return error('FetchHost HTTP, permission and parser adapters are not connected') }
