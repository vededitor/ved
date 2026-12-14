// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent/src/tools/fetch_tool.rs.
module fetchtool

import encoding.utf8
import sync.arc
import modules.foundation.utilmarkdown

pub const max_redirects = 20
pub const name = 'fetch'

pub enum ContentType { html plaintext json }
pub enum StepKind { redirect complete }

pub struct FetchStep {
pub:
	kind StepKind
	text string
}

pub fn normalize_url(url &string) string {
	if !url.starts_with('https://') && !url.starts_with('http://') { return 'https://${*url}' }
	// Rust Cow::Borrowed becomes an owned task snapshot; no view escapes its URL.
	return url.clone()
}

pub struct FetchToolInput {
pub:
	url string
}

pub struct FetchTool {
	http_client arc.Arc[HttpClient]
}

pub fn new(http_client arc.Arc[HttpClient]) FetchTool { return FetchTool{ http_client: http_client } }

pub fn kind() string { return 'fetch' }
pub fn allow_in_restricted_mode() bool { return false }

pub fn (tool &FetchTool) initial_title(input ?FetchToolInput) string {
	if value := input {
		escaped := utilmarkdown.new_escaped(&value.url)
		return 'Fetch ${escaped}'
	}
	return 'Fetch URL'
}

// The transport callback must never follow redirects. Each response is fed to
// this source-local conversion only after the caller has authorized its host.
pub fn fetch_step(http_client &arc.Arc[HttpClient], url &string, response HttpResponse, mut host FetchHost) !FetchStep {
	_ = http_client.get().id
	normalized := normalize_url(url)
	if response.status >= 300 && response.status < 400 {
		return redirect_step(&response, &normalized, mut host)
	}
	if response.read_error != '' { return error('error reading response body') }
	if response.status >= 400 && response.status < 500 {
		text := host.utf8_lossy(&response.body)
		debug_text := host.debug_string(&text)
		return error('status error ${response.status}, response: ${debug_text}')
	}
	content_type_header := 'content-type'
    content_type := response.header(&content_type_header) or { return error('missing Content-Type header') }
	if !header_valid(&content_type) { return error('invalid Content-Type header') }
	content_kind := if content_type.starts_with('text/plain') { ContentType.plaintext } else if content_type.starts_with('application/json') { ContentType.json } else { ContentType.html }
	mut text := ''
	match content_kind {
		.html {
			mut handlers := [HtmlHandler.webpage_chrome_remover, .paragraph, .heading, .list, .table, .styled_text]
			if normalized.contains('wikipedia.org') {
				handlers << [HtmlHandler.wikipedia_chrome_remover, .wikipedia_infobox, .wikipedia_code]
			} else { handlers << .code }
			text = host.html_to_markdown(&response.body, &handlers)!
		}
		.plaintext {
			if !utf8.validate(response.body.data, response.body.len) { return error('response is not valid UTF-8') }
			text = response.body.bytestr()
		}
		.json {
			pretty := host.json_pretty(&response.body)!
			text = '```json\n${pretty}\n```'
		}
	}
	return FetchStep{ kind: .complete, text: text }
}

// Keep the redirect's temporary header owner in its own call scope. The
// borrowed response and base URL remain owned by fetch_step throughout it.
fn redirect_step(response &HttpResponse, normalized &string, mut host FetchHost) !FetchStep {
	location_header := 'location'
	location := response.header(&location_header) or { return error('redirect response is missing a Location header') }
	if !header_valid(&location) { return error('redirect response has an invalid Location header') }
	base := parse_fetch_url(normalized, normalized, mut host)!
	target := host.resolve_redirect(&base.url, &location) or {
		debug_location := host.debug_string(&location)
		return error('invalid redirect target ${debug_location}')
	}
	if target.scheme != 'http' && target.scheme != 'https' { return error('refusing to follow redirect to non-HTTP(S) URL ${target.url}') }
	return FetchStep{ kind: .redirect, text: target.url }
}

fn header_valid(value &string) bool {
	for byte in value.bytes() {
		if (byte < 0x20 && byte != `\t`) || byte == 0x7f || byte >= 0x80 { return false }
	}
	return true
}

pub fn verify_host_not_forbidden(url &string, mut host FetchHost) !Ready {
	normalized := normalize_url(url)
	parsed := parse_fetch_url(&normalized, url, mut host)!
	if parsed.host == '' {
		debug_url := host.debug_string(url)
		return error('URL ${debug_url} has no host to reach')
	}
	// Default to the scheme's port when the URL omits one; resolution needs a
	// port but the value doesn't affect which IPs a host resolves to.
	port := parsed.port or { if parsed.scheme == 'http' { u16(80) } else { u16(443) } }
	return host.verify_host(&parsed.host, port)
}

pub fn host_pattern_for_url(url &string, mut host FetchHost) !string {
	normalized := normalize_url(url)
	parsed := parse_fetch_url(&normalized, url, mut host)!
	if parsed.host == '' {
		debug_url := host.debug_string(url)
		return error('URL ${debug_url} has no host to authorize network access for')
	}
	pattern := host.parse_host_pattern(&parsed.host)
	match pattern.kind {
		.valid { return pattern.pattern }
		.ip_literal {
			debug_host := host.debug_string(&parsed.host)
			return error("cannot fetch ${debug_host}: loopback and IP-literal hosts can't be granted network access individually. They are only reachable once unsandboxed access has been granted (for example, via a terminal command that requests it).")
		}
		.invalid {
			debug_host := host.debug_string(&parsed.host)
			return error('cannot authorize network access to ${debug_host}: ${pattern.error}')
		}
	}
}

// Preserve the source's anyhow context at each URL parse site. The run task
// returns Display text, so the outer context is the public error string.
fn parse_fetch_url(normalized &string, diagnostic_url &string, mut host FetchHost) !ParsedUrl {
	return host.parse_url(normalized) or {
		debug_url := host.debug_string(diagnostic_url)
		return error('could not parse URL ${debug_url}')
	}
}

enum TaskStage { input authorize grant verify fetch done }

pub struct FetchTask {
	client arc.Arc[HttpClient]
	input ToolInput
	lease TaskLease
mut:
	stage TaskStage
	current_url string
	input_url string
	redirects int
	unsandboxed bool
	host_pattern string
}

// This is an owned future: callers schedule poll and retain it until completion.
// It holds the source Arc for every HTTP poll and drops its cancellation lease
// when it finishes or is abandoned. All await points remain nonblocking.
pub fn (tool &FetchTool) run(input ToolInput, lease TaskLease) FetchTask {
	return FetchTask{ client: tool.http_client.clone(), input: input, lease: lease }
}

pub fn (mut task FetchTask) poll(mut host FetchHost) !FetchPoll {
	if task.stage == .done { return error('fetch task has already completed') }
	if task.stage != .input && host.cancelled(task.lease.id) {
		task.stage = .done
		return error('Fetch cancelled by user')
	}
	match task.stage {
		.input {
			result := host.poll_input(&task.input)!
			if !result.ready { return FetchPoll{} }
			task.input_url = result.url
			task.current_url = task.input_url.clone()
			task.stage = .authorize
		}
		.authorize {
			inline := utilmarkdown.new_inline_code(&task.input_url)
			title := 'Fetch ${inline}'
			ready := host.authorize_tool(task.lease.id, &title, &task.input_url)!
			if !ready.ready { return FetchPoll{} }
			task.unsandboxed = !host.sandboxing_enabled() || host.unsandboxed_access_granted(task.lease.id)
			task.stage = if task.unsandboxed { .fetch } else { .grant }
		}
		.grant {
			if task.host_pattern == '' { task.host_pattern = host_pattern_for_url(&task.current_url, mut host)! }
			ready := host.authorize_host(task.lease.id, &task.host_pattern)!
			if !ready.ready { return FetchPoll{} }
			task.stage = .verify
		}
		.verify {
			ready := verify_host_not_forbidden(&task.current_url, mut host)!
			if !ready.ready { return FetchPoll{} }
			task.stage = .fetch
		}
		.fetch {
			normalized := normalize_url(&task.current_url)
			response := host.http_get(task.lease.id, task.client.get().id, &normalized, false)!
			if !response.ready { return FetchPoll{} }
			step := fetch_step(&task.client, &task.current_url, response.response, mut host)!
			match step.kind {
				.complete {
					task.stage = .done
					if step.text.trim_space().len == 0 { return error('no textual content found') }
					return FetchPoll{ ready: true, text: step.text }
				}
				.redirect {
					task.redirects++
					if task.redirects > max_redirects { task.stage = .done; return error('exceeded the maximum of ${max_redirects} redirects') }
					task.current_url = step.text
					task.host_pattern = ''
					task.stage = if task.unsandboxed { .fetch } else { .grant }
				}
			}
		}
		.done { return error('fetch task has already completed') }
	}
	return FetchPoll{}
}
