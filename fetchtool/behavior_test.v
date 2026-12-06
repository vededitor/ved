// vtest vflags: -ownership
module fetchtool

import sync.arc
import net.urllib

struct Host {
mut:
	responses []HttpResponse
	requests []string
	grants []string
	verifications []string
	handlers []HtmlHandler
	tool_authorizations int
	cancel bool
	sandbox_enabled bool = true
	unsandboxed bool
	verification_error string
	input_pending bool
	parse_error string
	redirect_error string
}

fn (mut h Host) poll_input(input &ToolInput) !InputPoll { return InputPoll{ ready: !h.input_pending, url: input.url.clone() } }
fn (mut h Host) cancelled(task u64) bool { return h.cancel }
fn (mut h Host) authorize_tool(task u64, title &string, url &string) !Ready { h.tool_authorizations++; assert title.starts_with('Fetch '); return Ready{ ready: true } }
fn (mut h Host) sandboxing_enabled() bool { return h.sandbox_enabled }
fn (mut h Host) unsandboxed_access_granted(task u64) bool { return h.unsandboxed }
fn (mut h Host) authorize_host(task u64, pattern &string) !Ready { h.grants << pattern.clone(); return Ready{ ready: true } }
fn (mut h Host) verify_host(host &string, port u16) !Ready {
	h.verifications << '${*host}:${port}'
	if h.verification_error != '' { return error(h.verification_error) }
	return Ready{ ready: true }
}
fn (mut h Host) http_get(task u64, client u64, url &string, follow_redirects bool) !ResponsePoll {
	assert !follow_redirects
	h.requests << url.clone()
	if h.responses.len == 0 { return error('test transport exhausted') }
	return ResponsePoll{ ready: true, response: h.responses.pop_left() }
}
fn (mut h Host) parse_url(url &string) !ParsedUrl {
	if h.parse_error != '' { return error(h.parse_error.clone()) }
	u := urllib.parse(*url)!
	port := u.port()
	return ParsedUrl{ url: url.clone(), scheme: u.scheme.clone(), host: u.hostname(), port: if port == '' { none } else { ?u16(port.u16()) } }
}
fn (mut h Host) resolve_redirect(base &string, location &string) !ParsedUrl {
	if h.redirect_error != '' { return error(h.redirect_error.clone()) }
	u := urllib.parse(*base)!
	next := u.parse(*location)!
	text := next.str()
	return h.parse_url(&text)
}
fn (mut h Host) parse_host_pattern(host &string) HostPattern {
	if *host == 'ip.example.invalid' { return HostPattern{ kind: .ip_literal } }
	return HostPattern{ pattern: host.clone() }
}
fn (mut h Host) html_to_markdown(body &[]u8, handlers &[]HtmlHandler) !string { h.handlers = handlers.clone(); return 'converted html' }
fn (mut h Host) json_pretty(body &[]u8) !string { return '{\n  "answer": 42\n}' }
fn (mut h Host) utf8_lossy(body &[]u8) string { return body.bytestr() }
fn (mut h Host) debug_string(text &string) string { return '"${*text}"' }

fn no_cancel(_ u64) {}
fn make_tool() FetchTool { return new(arc.new(HttpClient{ id: 1 })) }
fn plain(status int, text string) HttpResponse { return HttpResponse{ status: status, headers: [Header{ name: 'content-type', value: 'text/plain' }], body: text.bytes() } }
fn drain(mut task FetchTask, mut host Host) !string {
	for _ in 0 .. 200 {
		result := task.poll(mut host)!
		if result.ready { return result.text }
	}
	return error('future did not complete')
}

fn test_url_normalization_titles_and_tool_policy() {
	without_scheme := 'example.invalid/path'
	explicit := 'http://example.invalid/path'
	uppercase := 'HTTPS://example.invalid'
	assert normalize_url(&without_scheme) == 'https://example.invalid/path'
	assert normalize_url(&explicit) == explicit
	assert normalize_url(&uppercase) == 'https://HTTPS://example.invalid'
	tool := make_tool()
	assert tool.initial_title(none) == 'Fetch URL'
	assert tool.initial_title(FetchToolInput{ url: '*example*' }).contains('\\*example\\*')
	assert kind() == 'fetch' && !allow_in_restricted_mode()
}

fn test_redirect_hops_each_require_grant_and_dns_check() {
	tool := make_tool()
	mut task := tool.run(ToolInput{ url: 'a.example.invalid/start' }, TaskLease{ id: 1, cancel: no_cancel })
	mut host := Host{ responses: [HttpResponse{ status: 302, headers: [Header{ name: 'Location', value: 'https://b.example.invalid/end' }] }, plain(200, 'done')] }
	assert drain(mut task, mut host) or { panic(err) } == 'done'
	assert host.tool_authorizations == 1
	assert host.grants == ['a.example.invalid', 'b.example.invalid']
	assert host.verifications == ['a.example.invalid:443', 'b.example.invalid:443']
	assert host.requests == ['https://a.example.invalid/start', 'https://b.example.invalid/end']
}

fn test_dns_failure_and_cancellation_prevent_request() {
	tool := make_tool()
	mut task := tool.run(ToolInput{ url: 'a.example.invalid' }, TaskLease{ id: 1, cancel: no_cancel })
	mut host := Host{ verification_error: 'resolves only to forbidden addresses' }
	if _ := drain(mut task, mut host) { assert false } else { assert err.msg().contains('forbidden addresses') }
	assert host.requests.len == 0
	mut cancelled := tool.run(ToolInput{ url: 'a.example.invalid' }, TaskLease{ id: 2, cancel: no_cancel })
	mut cancel_host := Host{}
	_ = cancelled.poll(mut cancel_host) or { panic(err) }
	cancel_host.cancel = true
	if _ := cancelled.poll(mut cancel_host) { assert false } else { assert err.msg() == 'Fetch cancelled by user' }
	assert cancel_host.tool_authorizations == 0 && cancel_host.requests.len == 0
}

fn test_unsandboxed_mode_and_redirect_limit() {
	tool := make_tool()
	mut task := tool.run(ToolInput{ url: 'a.example.invalid' }, TaskLease{ id: 1, cancel: no_cancel })
	mut host := Host{ unsandboxed: true, responses: [plain(200, 'ok')] }
	assert drain(mut task, mut host) or { panic(err) } == 'ok'
	assert host.grants.len == 0 && host.verifications.len == 0
	mut excessive := tool.run(ToolInput{ url: 'a.example.invalid' }, TaskLease{ id: 2, cancel: no_cancel })
	mut looping := Host{ sandbox_enabled: false }
	for _ in 0 .. 21 { looping.responses << HttpResponse{ status: 301, headers: [Header{ name: 'location', value: '/again' }] } }
	if _ := drain(mut excessive, mut looping) { assert false } else { assert err.msg() == 'exceeded the maximum of 20 redirects' }
	assert looping.requests.len == 21
}

fn test_content_classification_utf8_and_server_error_policy() {
	client := arc.new(HttpClient{ id: 1 })
	url := 'https://example.invalid'
	mut host := Host{}
	server_error := fetch_step(&client, &url, plain(500, 'server text'), mut host) or { panic(err) }
	assert server_error.text == 'server text'
	if _ := fetch_step(&client, &url, plain(404, 'missing'), mut host) { assert false } else { assert err.msg() == 'status error 404, response: "missing"' }
	json_result := fetch_step(&client, &url, HttpResponse{ status: 200, headers: [Header{ name: 'content-type', value: 'application/json; charset=utf-8' }], body: '{}'.bytes() }, mut host) or { panic(err) }
	assert json_result.text == '```json\n{\n  "answer": 42\n}\n```'
	if _ := fetch_step(&client, &url, HttpResponse{ status: 200, headers: [Header{ name: 'content-type', value: 'text/plain' }], body: [u8(0xff)] }, mut host) { assert false } else { assert err.msg().contains('UTF-8') }
}

fn test_html_handler_order_and_redirect_validation() {
	client := arc.new(HttpClient{ id: 1 })
	url := 'https://en.wikipedia.org/wiki/V'
	mut host := Host{}
	result := fetch_step(&client, &url, HttpResponse{ status: 200, headers: [Header{ name: 'content-type', value: 'text/html' }], body: '<p>text</p>'.bytes() }, mut host) or { panic(err) }
	assert result.text == 'converted html'
	assert host.handlers == [HtmlHandler.webpage_chrome_remover, .paragraph, .heading, .list, .table, .styled_text, .wikipedia_chrome_remover, .wikipedia_infobox, .wikipedia_code]
	if _ := fetch_step(&client, &url, HttpResponse{ status: 302 }, mut host) { assert false } else { assert err.msg().contains('Location') }
	if _ := fetch_step(&client, &url, HttpResponse{ status: 302, headers: [Header{ name: 'location', value: 'mailto:someone@example.invalid' }] }, mut host) { assert false } else { assert err.msg().contains('non-HTTP(S)') }
}

fn test_url_contexts_and_header_decoding_match_source() {
	client := arc.new(HttpClient{ id: 1 })
	url := 'example.invalid'
	mut parse_host := Host{ parse_error: 'parser details' }
	if _ := verify_host_not_forbidden(&url, mut parse_host) { assert false } else { assert err.msg() == 'could not parse URL "example.invalid"' }
	if _ := host_pattern_for_url(&url, mut parse_host) { assert false } else { assert err.msg() == 'could not parse URL "example.invalid"' }
	if _ := fetch_step(&client, &url, HttpResponse{ status: 302, headers: [Header{ name: 'location', value: '/next' }] }, mut parse_host) { assert false } else { assert err.msg() == 'could not parse URL "https://example.invalid"' }
	mut join_host := Host{ redirect_error: 'join details' }
	if _ := fetch_step(&client, &url, HttpResponse{ status: 302, headers: [Header{ name: 'location', value: '/next' }] }, mut join_host) { assert false } else { assert err.msg() == 'invalid redirect target "/next"' }
	mut host := Host{}
	tab_header := fetch_step(&client, &url, HttpResponse{ status: 200, headers: [Header{ name: 'content-type', value: 'text/plain\t' }], body: 'ok'.bytes() }, mut host) or { panic(err) }
	assert tab_header.text == 'ok'
	if _ := fetch_step(&client, &url, HttpResponse{ status: 200, headers: [Header{ name: 'content-type', value: 'text/\nplain' }] }, mut host) { assert false } else { assert err.msg() == 'invalid Content-Type header' }
	if _ := fetch_step(&client, &url, HttpResponse{ status: 200, read_error: 'transport details' }, mut host) { assert false } else { assert err.msg() == 'error reading response body' }
}

fn scoped_future(counter &arc.Atomic[int], cancelled &arc.Atomic[int]) {
	client_counter := counter.clone()
	tool := new(arc.new(HttpClient{ id: 3, release: fn [client_counter] (id u64) { _ = id; client_counter.add(1) } }))
	cancel_counter := cancelled.clone()
	task := tool.run(ToolInput{ url: 'example.invalid' }, TaskLease{ id: 4, cancel: fn [cancel_counter] (id u64) { _ = id; cancel_counter.add(1) } })
    _ = task.stage
}

fn test_owned_future_releases_transport_and_cancellation_lease() {
	counter := arc.new_atomic(0)
	cancelled := arc.new_atomic(0)
	scoped_future(&counter, &cancelled)
	assert counter.load() == 1 && cancelled.load() == 1
}
