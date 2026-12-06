// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/http_client/src/http_client.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module httpclientcore

import net.urllib
import os
import sync.arc

pub enum RedirectKind { no_follow follow_limit follow_all }
pub struct RedirectPolicy { pub: kind RedirectKind limit u32 }
pub struct RequestTimeout { pub: milliseconds u64 }
pub struct Header implements IClone { pub: name string value string }
pub struct QueryPair { pub: name string value string }
pub struct Url implements IClone { pub: value string }
pub struct AsyncBody implements IClone { pub: bytes []u8 }
pub struct Request {
pub:
	uri string
	method string = 'GET'
	headers []Header
	body AsyncBody
	redirects RedirectPolicy
	timeout ?RequestTimeout
}
pub struct Response { pub: status int body AsyncBody }
pub struct RequestBuilder {
mut:
	uri_value string
	method_value string = 'GET'
	header_values []Header
	redirect_value RedirectPolicy
	timeout_value ?RequestTimeout
}

pub fn new_request() RequestBuilder { return RequestBuilder{} }
pub fn (builder RequestBuilder) uri(value string) RequestBuilder {
	mut result := builder
	result.uri_value = value
	return result
}
pub fn (builder RequestBuilder) method(value string) RequestBuilder {
	mut result := builder
	result.method_value = value
	return result
}
pub fn (builder RequestBuilder) header(name string, value string) RequestBuilder {
	mut result := builder
	result.header_values << Header{name: name, value: value}
	return result
}
pub fn (builder RequestBuilder) when(condition bool, then fn (RequestBuilder) RequestBuilder) RequestBuilder {
	return if condition { then(builder) } else { builder }
}
pub fn (builder RequestBuilder) when_some[T](option ?T, then fn (RequestBuilder, T) RequestBuilder) RequestBuilder {
	if value := option { return then(builder, value) }
	return builder
}
pub fn (builder RequestBuilder) follow_redirects(policy RedirectPolicy) RequestBuilder {
	mut result := builder
	result.redirect_value = policy
	return result
}
pub fn (builder RequestBuilder) timeout(milliseconds u64) RequestBuilder {
	assert milliseconds > 0, 'timeout must be positive'
	mut result := builder
	result.timeout_value = RequestTimeout{milliseconds: milliseconds}
	return result
}
pub fn (builder RequestBuilder) body(body AsyncBody) !Request {
	if builder.uri_value.len == 0 || builder.uri_value.contains_any('\r\n ') { return error('invalid request URI') }
	return Request{uri: builder.uri_value, method: builder.method_value, headers: builder.header_values,
		body: body, redirects: builder.redirect_value, timeout: builder.timeout_value}
}

pub struct HeaderStorage { entries []Header }
pub struct CustomHeaders implements IClone { storage arc.Arc[HeaderStorage] }
pub fn new_custom_headers(headers []Header) CustomHeaders { return CustomHeaders{storage: arc.new(HeaderStorage{entries: headers})} }
pub fn (headers &CustomHeaders) is_empty() bool { return headers.storage.get().entries.len == 0 }
pub struct HeaderView implements IClone { storage arc.Arc[HeaderStorage] pub: len int }
pub fn (view &HeaderView) get(index int) ?Header {
 if index < 0 || index >= view.len { return none }
 return view.storage.get().entries[index].clone()
}
pub fn (headers &CustomHeaders) iter() HeaderView { return HeaderView{storage: headers.storage.clone(), len: headers.storage.get().entries.len} }
pub fn (headers &CustomHeaders) eq(other &CustomHeaders) bool {
	left := headers.iter()
	right := other.iter()
	if left.len != right.len { return false }
	for i in 0 .. left.len {
		a := left.get(i) or { return false }
 b := right.get(i) or { return false }
 if a.name != b.name || a.value != b.value { return false }
	}
	return true
}
pub fn (builder RequestBuilder) extra_headers(headers &CustomHeaders) RequestBuilder {
	mut result := builder
	if !headers.is_empty() {
		view := headers.iter()
 for i in 0 .. view.len { result.header_values << view.get(i) or { continue } }
	}
	return result
}

// HttpClient is the typed transport boundary. Implementations own each request
// and its body until completion; a returned response owns its bytes.
pub interface HttpClient {
	user_agent() ?string
	proxy() ?Url
	send(req Request) !Response
}
pub struct ClientStorage { client HttpClient }
pub struct Client implements IClone { storage arc.Arc[ClientStorage] }
pub fn new_client(client HttpClient) Client { return Client{storage: arc.new(ClientStorage{client: client})} }
pub fn (client &Client) user_agent() ?string { return client.storage.get().client.user_agent() }
pub fn (client &Client) proxy() ?Url { return client.storage.get().client.proxy() }
pub struct ResponseTask {
 client Client
 request ?Request
 failure string
}
pub fn (client &Client) send(req Request) ResponseTask { return ResponseTask{client: client.clone(), request: req} }
pub fn (task ResponseTask) run() !Response {
 if task.failure.len > 0 { return error(task.failure) }
 request := task.request or { return error('missing HTTP request') }
 return task.client.storage.get().client.send(request)
}
pub fn (client &Client) get(uri &string, body AsyncBody, follow_redirects bool) ResponseTask {
	request := new_request().uri(uri.clone()).follow_redirects(RedirectPolicy{kind: if follow_redirects { .follow_all } else { .no_follow }}).body(body) or { return ResponseTask{client: client.clone(), failure: err.msg()} }
	return client.send(request)
}
pub fn (client &Client) post_json(uri &string, body AsyncBody) ResponseTask {
	request := new_request().uri(uri.clone()).method('POST').header('Content-Type', 'application/json').body(body) or { return ResponseTask{client: client.clone(), failure: err.msg()} }
	return client.send(request)
}

pub struct HttpClientWithProxy implements IClone { client Client proxy_url ?Url }
pub fn new_with_proxy(client Client, proxy_url ?string) HttpClientWithProxy {
	mut parsed := ?Url(none)
	if text := proxy_url { if url := parse_url(&text) { parsed = url } }
	if parsed == none { parsed = read_proxy_from_env() }
	return new_with_proxy_url(client, parsed)
}
pub fn new_with_proxy_url(client Client, proxy_url ?Url) HttpClientWithProxy { return HttpClientWithProxy{client: client, proxy_url: proxy_url} }
pub fn (client &HttpClientWithProxy) deref() Client { return client.client.clone() }
pub fn (client &HttpClientWithProxy) send(req Request) ResponseTask { return client.client.send(req) }
pub fn (client &HttpClientWithProxy) user_agent() ?string { return client.client.user_agent() }
pub fn (client &HttpClientWithProxy) proxy() ?Url {
	if url := client.proxy_url { return url.clone() }
	return none
}

struct BaseUrlStorage { mut: value string }
pub struct HttpClientWithUrl {
	client HttpClientWithProxy
mut:
	base shared BaseUrlStorage
}
pub fn new_with_url(client Client, base_url string, proxy_url ?string) HttpClientWithUrl {
	return HttpClientWithUrl{client: new_with_proxy(client, proxy_url), base: BaseUrlStorage{value: base_url}}
}
pub fn new_with_parsed_url(client Client, base_url string, proxy_url ?Url) HttpClientWithUrl {
	return HttpClientWithUrl{client: new_with_proxy_url(client, proxy_url), base: BaseUrlStorage{value: base_url}}
}
pub fn (client &HttpClientWithUrl) base_url() string {
	rlock client.base { return client.base.value.clone() }
}
pub fn (mut client HttpClientWithUrl) set_base_url(base_url string) {
	lock client.base { client.base.value = base_url }
}
pub fn (client &HttpClientWithUrl) build_url(path &string) string { return '${client.base_url()}${*path}' }
pub fn parse_url(text &string) !Url {
	parsed := urllib.parse(*text)!
	if parsed.scheme.len == 0 { return error('relative URL without a base') }
	if parsed.scheme in ['http', 'https', 'socks4', 'socks5', 'socks5h'] && parsed.host.len == 0 { return error('empty URL host') }
	return Url{value: parsed.str()}
}
fn query_string(query &[]QueryPair) string {
	mut parts := []string{}
	for pair in *query { parts << '${urllib.query_escape(pair.name)}=${urllib.query_escape(pair.value)}' }
	return parts.join('&')
}
fn with_params(value string, query &[]QueryPair) !Url {
	mut parsed := urllib.parse(value)!
	if query.len > 0 {
		encoded := query_string(query)
		parsed.raw_query = if parsed.raw_query.len == 0 { encoded.clone() } else { '${parsed.raw_query}&${encoded}' }
	}
	result := parsed.str()
	return parse_url(&result)
}
pub fn (client &HttpClientWithUrl) build_zed_api_url(path &string, query &[]QueryPair) !Url {
	base := client.base_url()
	api := match base {
		'https://zed.dev' { 'https://api.zed.dev' }
		'https://staging.zed.dev' { 'https://api-staging.zed.dev' }
		'http://localhost:3000' { 'http://localhost:8080' }
		else { base.clone() }
	}
	return with_params('${api}${*path}', query)
}
pub fn (client &HttpClientWithUrl) build_zed_cloud_url(path &string) !Url {
	base := client.base_url()
	api := cloud_base(&base)
	text := '${api}${*path}'
	return parse_url(&text)
}
fn cloud_base(base &string) string {
	return match *base {
		'https://zed.dev', 'https://staging.zed.dev' { 'https://cloud.zed.dev' }
		'http://localhost:3000' { 'http://localhost:8787' }
		else { base.clone() }
	}
}
pub fn (client &HttpClientWithUrl) build_zed_cloud_url_with_query(path &string, query &[]QueryPair) !Url {
	base := client.base_url()
	api := cloud_base(&base)
	text := '${api}${*path}?${query_string(query)}'
	return parse_url(&text)
}
pub fn (client &HttpClientWithUrl) build_zed_llm_url(path &string, query &[]QueryPair) !Url {
	base := client.base_url()
	api := match base {
		'https://zed.dev' { 'https://cloud.zed.dev' }
		'https://staging.zed.dev' { 'https://llm-staging.zed.dev' }
		'http://localhost:3000' { 'http://localhost:8787' }
		else { base.clone() }
	}
	return with_params('${api}${*path}', query)
}
pub fn (client &HttpClientWithUrl) deref() HttpClientWithProxy { return client.client.clone() }
pub fn (client &HttpClientWithUrl) send(req Request) ResponseTask { return client.client.send(req) }
pub fn (client &HttpClientWithUrl) user_agent() ?string { return client.client.user_agent() }
pub fn (client &HttpClientWithUrl) proxy() ?Url { return client.client.proxy() }
pub fn read_proxy_from_env() ?Url {
	for name in ['ALL_PROXY', 'all_proxy', 'HTTPS_PROXY', 'https_proxy', 'HTTP_PROXY', 'http_proxy'] {
		if value := os.getenv_opt(name) { return parse_url(&value) or { none } }
	}
	return none
}
pub fn read_no_proxy_from_env() ?string {
	for name in ['NO_PROXY', 'no_proxy'] { if value := os.getenv_opt(name) { return value } }
	return none
}
pub struct BlockedHttpClient {}
pub fn new_blocked() BlockedHttpClient { return BlockedHttpClient{} }
pub fn (client &BlockedHttpClient) send(req Request) !Response { return error_with_code('BlockedHttpClient disallowed request', 13) }
pub fn (client &BlockedHttpClient) user_agent() ?string { return none }
pub fn (client &BlockedHttpClient) proxy() ?Url { return none }
