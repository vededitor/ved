// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of tooling/crates_io_client/src/real_crates_io_client.rs.
module cratesiorealclient

import encoding.utf8
import json2
import net.urllib

pub const base_url = 'https://crates.io/api/v1'
// User agent and request rate requirements: https://crates.io/data-access
pub const user_agent = 'Zed GPUI releases (https://github.com/zed-industries/zed)'
pub const min_request_interval = i64(1000000000)
pub const max_per_page = 100
pub const github_configs_path = '/trusted_publishing/github_configs'

pub fn url(path &string) !Url {
	text := base_url + *path
	return parse_absolute_url(&text) or { return error('Invalid crates.io URL: ${err.msg()}') }
}

pub fn crate_url(name &CrateName, subpath &[]string) !Url {
	mut path := '/crates/' + urllib.path_escape(name.value.clone())
	for segment in *subpath { path += '/' + urllib.path_escape(segment.clone()) }
	return url(&path)
}

pub fn (client &RealCratesIoClient) request_response(method Method, endpoint Url, body ?[]u8) !HttpResponse {
	return request_response_impl(client, method, endpoint, body)
}

fn request_response_impl(client &RealCratesIoClient, method Method, endpoint Url, body ?[]u8) !HttpResponse {
	if client.api_token.value.bytes().any((it < 32 && it != 9) || it == 127) {
		return error('Failed to build crates.io request: invalid authorization header')
	}
	mut headers := {'User-Agent': user_agent, 'Accept': 'application/json', 'Authorization': client.api_token.value.clone()}
	mut bytes := []u8{}
	if content := body { headers['Content-Type'] = 'application/json'; bytes = content.clone() }
	request := HttpRequest{method: method, url: endpoint.clone(), headers: headers, body: bytes}
	send_at := client.throttle.reserve(client.http_client.get().transport.now())
	client.http_client.get().transport.wait_until(send_at)!
	message := 'crates.io request: ${method} ${endpoint.text}'
	client.http_client.get().transport.trace(&message)
	response := client.http_client.get().transport.send(request) or { return error('Failed to send crates.io request to ${endpoint.text}: ${err.msg()}') }
	if response.status < 200 || response.status >= 300 { return failed_status(response, &endpoint) }
	return response
}

fn failed_status(response HttpResponse, endpoint &Url) !HttpResponse {
	status := response.status
	body := read_response_body(response, endpoint)!
	if !utf8.validate(body.data, body.len) { return error('Failed to read crates.io response from ${endpoint.text}: invalid UTF-8') }
	text := body.bytestr()
	return response_error(status, &text)
}

fn read_response_body(response HttpResponse, endpoint &Url) ![]u8 {
	mut failure := ''
	if message := response.read_error { failure = 'Failed to read crates.io response from ${endpoint.text}: ${message}' }
	if failure.len > 0 { return error(failure) }
	return response.body
}

pub fn (client &RealCratesIoClient) request_json[T](method Method, endpoint Url, body ?[]u8) !T {
	return request_json_impl[T](client, method, endpoint, body)
}

fn request_json_impl[T](client &RealCratesIoClient, method Method, endpoint Url, body ?[]u8) !T {
	response := request_response_impl(client, method, endpoint.clone(), body)!
	bytes := read_response_body(response, &endpoint)!
	if !utf8.validate(bytes.data, bytes.len) { return error('Failed to parse crates.io response from ${endpoint.text}: invalid UTF-8') }
	return json2.decode[T](bytes.bytestr(), strict: true) or { return error('Failed to parse crates.io response from ${endpoint.text}: ${err.msg()}') }
}

struct ChangeOwnersRequest { owners []string }
struct ChangeOwnersResponse { msg string @[required] }

/// Adding and removing owners share their request and response bodies.
pub fn (client &RealCratesIoClient) change_owners(method Method, name &CrateName, owners &[]OwnerLogin) !string {
	return change_owners_impl(client, method, name, owners)
}

fn change_owners_impl(client &RealCratesIoClient, method Method, name &CrateName, owners &[]OwnerLogin) !string {
	mut logins := []string{}
	for owner in *owners { logins << owner.str() }
	body := json2.encode(ChangeOwnersRequest{owners: logins}).bytes()
	subpath := ['owners']
	response := request_json_impl[ChangeOwnersResponse](client, method, crate_url(name, &subpath)!, body)!
	return response.msg
}

/// crates.io joins one sentence per added owner with commas, which crate
/// names, usernames, and team logins cannot contain.
pub fn parse_owner_additions(message &string, name &CrateName) []OwnerAddition {
	invited := ' has been invited to be an owner of crate ${name.value}'
	pending := ' already has a pending invitation to be an owner of crate ${name.value}'
	added := ' has been added as an owner of crate ${name.value}'
	mut result := []OwnerAddition{}
	for sentence in message.split(',') {
		if sentence.starts_with('Crates.io user ') && sentence.ends_with(invited) {
			result << OwnerAddition{kind: .user_invited, username: sentence[15..sentence.len - invited.len]}
		} else if sentence.starts_with('Crates.io user ') && sentence.ends_with(pending) {
			result << OwnerAddition{kind: .user_already_invited, username: sentence[15..sentence.len - pending.len]}
		} else if sentence.starts_with('team ') && sentence.ends_with(added) {
			result << OwnerAddition{kind: .team_added, login: sentence[5..sentence.len - added.len]}
		} else { result << OwnerAddition{kind: .other, message: sentence.clone()} }
	}
	return result
}

pub fn (client &RealCratesIoClient) get_site_metadata() !SiteMetadata {
	path := '/site_metadata'
	return request_json_impl[SiteMetadata](client, .get, url(&path)!, none)
}

struct CrateListMeta {
	/// A query string for the next page, which preserves the filters.
	next_page ?string
}
struct CrateListResponse { crates []Crate @[required] meta CrateListMeta @[required] }

pub fn (client &RealCratesIoClient) list_crates(query &CrateListQuery) ![]Crate {
	return list_crates_impl(client, query)
}

fn list_crates_impl(client &RealCratesIoClient, query &CrateListQuery) ![]Crate {
	mut path := '/crates?per_page=${max_per_page}'
	if search := query.search { path += '&q=' + urllib.query_escape(search.clone()) }
	if category := query.category { path += '&category=' + urllib.query_escape(category.clone()) }
	if keyword := query.keyword { path += '&keyword=' + urllib.query_escape(keyword.clone()) }
	if user_id := query.user_id { path += '&user_id=${user_id}' }
	if team_id := query.team_id { path += '&team_id=${team_id}' }
	if query.exclude_yanked { path += '&include_yanked=no' }
	mut endpoint := url(&path)!
	mut crates := []Crate{}
	for {
		page := request_json_impl[CrateListResponse](client, .get, endpoint.clone(), none)!
		full := page.crates.len == max_per_page
		for krate in page.crates { crates << krate.clone() }
		if next := page.meta.next_page {
			if full { next_path := '/crates${next}'; endpoint = url(&next_path)!; continue }
		}
		return crates
	}
	return crates
}

struct CrateResponse { krate Crate @[json: 'crate'; required] versions ?[]Version }
struct UpdateResponse { krate Crate @[json: 'crate'; required] }

pub fn (client &RealCratesIoClient) get_crate(name &CrateName) !CrateDetails {
	return get_crate_impl(client, name)
}

fn get_crate_impl(client &RealCratesIoClient, name &CrateName) !CrateDetails {
	segments := []string{}
	base := crate_url(name, &segments)!
	endpoint := Url{text: base.text + '?include=versions%2Ckeywords%2Ccategories'}
	response := request_json_impl[CrateResponse](client, .get, endpoint, none)!
	versions := if values := response.versions { values.clone() } else { []Version{} }
	return CrateDetails{krate: response.krate, versions: versions}
}

pub fn (client &RealCratesIoClient) update_crate(name &CrateName, update &CrateUpdate) !Crate {
	return update_crate_impl(client, name, update)
}

fn update_crate_impl(client &RealCratesIoClient, name &CrateName, update &CrateUpdate) !Crate {
	body := if value := update.trustpub_only { '{"crate":{"trustpub_only":${value}}}'.bytes() } else { '{"crate":{}}'.bytes() }
	segments := []string{}
	response := request_json_impl[UpdateResponse](client, .patch, crate_url(name, &segments)!, body)!
	return response.krate
}

struct OwnersResponse { users []Owner @[required] }
pub fn (client &RealCratesIoClient) list_owners(name &CrateName) ![]Owner {
	segments := ['owners']
	response := request_json_impl[OwnersResponse](client, .get, crate_url(name, &segments)!, none)!
	return response.users
}

pub fn (client &RealCratesIoClient) add_owners(name &CrateName, owners &[]OwnerLogin) ![]OwnerAddition {
	message := change_owners_impl(client, .put, name, owners)!
	return parse_owner_additions(&message, name)
}

pub fn (client &RealCratesIoClient) remove_owners(name &CrateName, owners &[]OwnerLogin) ! {
	_ = change_owners_impl(client, .delete, name, owners)!
}

struct GitHubConfigListResponse { github_configs []GitHubConfig @[required] }
pub fn (client &RealCratesIoClient) list_github_configs(name &CrateName) ![]GitHubConfig {
	return list_github_configs_impl(client, name)
}

fn list_github_configs_impl(client &RealCratesIoClient, name &CrateName) ![]GitHubConfig {
	path := '${github_configs_path}?per_page=${max_per_page}&crate=${urllib.query_escape(name.value.clone())}'
	response := request_json_impl[GitHubConfigListResponse](client, .get, url(&path)!, none)!
	if response.github_configs.len >= max_per_page {
		return error('crates.io returned more GitHub Trusted Publishing configurations for `${name.value}` than expected')
	}
	return response.github_configs
}

struct CreateRequest { github_config NewGitHubConfig }
struct CreateResponse { github_config GitHubConfig @[required] }
pub fn (client &RealCratesIoClient) create_github_config(config &NewGitHubConfig) !GitHubConfig {
	return create_github_config_impl(client, config)
}

fn create_github_config_impl(client &RealCratesIoClient, config &NewGitHubConfig) !GitHubConfig {
	config_copy := NewGitHubConfig{crate_name: config.crate_name.clone(), repository_owner: config.repository_owner.clone(),
		repository_name: config.repository_name.clone(), workflow_filename: config.workflow_filename.clone(), environment: clone_optional(config.environment)}
	request := CreateRequest{github_config: config_copy}
	encoded := json2.encode(request)
	body := encoded.bytes()
	path := github_configs_path
	response := request_json_impl[CreateResponse](client, .post, url(&path)!, body)!
	return response.github_config
}

pub fn (client &RealCratesIoClient) delete_github_config(id i32) ! {
	path := '${github_configs_path}/${id}'
	_ = request_response_impl(client, .delete, url(&path)!, none)!
}

fn clone_optional(value ?string) ?string { if text := value { return text.clone() }; return none }
