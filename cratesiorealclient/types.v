module cratesiorealclient

import json2
import net.urllib
import strconv
import time

// Typed adapters for sibling crate model newtypes. Their JSON representations
// match the serde wire contracts, including required fields and integer tokens.
pub type SerdeU64 = u64
pub type SerdeU32 = u32
pub type SerdeI32 = i32

pub fn (mut value SerdeU64) from_json_number(raw string) ! {
	if raw.len == 0 || !raw.bytes().all(it >= `0` && it <= `9`) { return error('expected unsigned integer') }
	value = SerdeU64(strconv.parse_uint(raw, 10, 64)!)
}
pub fn (mut value SerdeU32) from_json_number(raw string) ! {
	if raw.len == 0 || !raw.bytes().all(it >= `0` && it <= `9`) { return error('expected unsigned integer') }
	value = SerdeU32(strconv.parse_uint(raw, 10, 32)!)
}
pub fn (mut value SerdeI32) from_json_number(raw string) ! {
	if raw.len == 0 || raw.contains_any('.eE+') { return error('expected signed integer') }
	value = SerdeI32(strconv.parse_int(raw, 10, 32)!)
}
pub fn (value SerdeU64) to_json() string { return u64(value).str() }
pub fn (value SerdeU32) to_json() string { return u32(value).str() }
pub fn (value SerdeI32) to_json() string { return i32(value).str() }

pub struct Timestamp implements IClone {
pub mut:
	text string
	unix_seconds i64
	nanosecond int
}
pub fn (mut stamp Timestamp) from_json_string(raw string) ! {
	text := decoded_hook_string(&raw)!
	parsed := time.parse_rfc3339(text.clone())!
	stamp.text = text
	stamp.unix_seconds = parsed.unix()
	stamp.nanosecond = parsed.nanosecond
}
pub fn (stamp &Timestamp) to_json() string { return json2.encode(stamp.text) }

pub struct SemVer implements IClone { pub mut: text string }
pub fn (mut version SemVer) from_json_string(raw string) ! {
	text := decoded_hook_string(&raw)!
	validate_semver(&text)!
	version.text = text
}
pub fn (version &SemVer) to_json() string { return json2.encode(version.text) }

pub struct Url implements IClone { pub mut: text string }
pub fn (url &Url) str() string { return url.text.clone() }
pub fn (mut url Url) from_json_string(raw string) ! {
	text := decoded_hook_string(&raw)!
	parsed := parse_absolute_url(&text)!
	url.text = parsed.text
}
pub fn (url &Url) to_json() string { return json2.encode(url.text) }

fn decoded_hook_string(raw &string) !string { return json2.decode[string]('"${*raw}"', strict: true) }

fn validate_semver(text &string) ! {
	mut core := text.clone()
	if index := core.index('+') {
		build := core[index + 1..]
		valid_identifiers(&build, false)!
		core = core[..index]
	}
	if index := core.index('-') {
		pre := core[index + 1..]
		valid_identifiers(&pre, true)!
		core = core[..index]
	}
	parts := core.split('.')
	if parts.len != 3 { return error('invalid semantic version') }
	for part in parts {
		if part.len == 0 || !part.bytes().all(it >= `0` && it <= `9`) || (part.len > 1 && part[0] == `0`) { return error('invalid semantic version') }
		_ = strconv.parse_uint(part, 10, 64)!
	}
}

fn valid_identifiers(text &string, pre bool) ! {
	for part in text.split('.') {
		if part.len == 0 || !part.bytes().all((it.is_alnum() && it < 128) || it == `-`) { return error('invalid semantic version identifier') }
		if pre && part.len > 1 && part[0] == `0` && part.bytes().all(it >= `0` && it <= `9`) { return error('numeric prerelease has leading zero') }
	}
}

pub struct ApiToken implements IClone { value string }
pub fn api_token(value string) ApiToken { return ApiToken{value} }
pub struct CrateName implements IClone { pub: value string }
pub fn crate_name(value string) CrateName { return CrateName{value} }

pub struct SiteMetadata implements IClone {
pub:
	deployed_sha string @[required]
	commit string @[required]
	cdn_base Url @[required]
	read_only bool @[required]
	banner_message ?string
}

pub struct Crate implements IClone {
pub:
	name string @[required]
	description ?string
	homepage ?string
	documentation ?string
	repository ?string
	created_at Timestamp @[required]
	updated_at Timestamp @[required]
	downloads SerdeU64 @[required]
	recent_downloads ?SerdeU64
	default_version ?SemVer
	num_versions SerdeU32 @[required]
	yanked bool @[required]
	trustpub_only bool @[required]
	keywords ?[]string
	categories ?[]string
}

pub struct User implements IClone { pub: id SerdeI32 @[required] login string @[required] name ?string }
pub struct Version implements IClone {
pub:
	id SerdeI32 @[required]
	crate_name string @[json: 'crate'; required]
	num SemVer @[required]
	created_at Timestamp @[required]
	updated_at Timestamp @[required]
	downloads SerdeU64 @[required]
	yanked bool @[required]
	yank_message ?string
	license ?string
	rust_version ?string
	edition ?string
	crate_size SerdeU64 @[required]
	checksum string @[required]
	published_by ?User
}

pub enum OwnerKind { user team }
pub struct Owner implements IClone { pub: kind OwnerKind @[required] id SerdeI32 @[required] login string @[required] name ?string }
pub enum LoginKind { username crates_io_user github_user github_team }
pub struct OwnerLogin implements IClone { pub: kind LoginKind username string organization string team string }
pub fn (login &OwnerLogin) str() string {
	return match login.kind {
		.username { login.username.clone() } .crates_io_user { 'crates.io:${login.username}' }
		.github_user { 'github:${login.username}' } .github_team { 'github:${login.organization}:${login.team}' }
	}
}
pub enum AdditionKind { user_invited user_already_invited team_added other }
pub struct OwnerAddition implements IClone { pub: kind AdditionKind username string login string message string }
pub struct CrateDetails implements IClone { pub: krate Crate versions []Version }
pub struct CrateUpdate { pub: trustpub_only ?bool }
pub struct CrateListQuery {
pub:
	search ?string
	category ?string
	keyword ?string
	user_id ?i32
	team_id ?i32
	exclude_yanked bool
}
pub struct NewGitHubConfig {
pub:
	crate_name string @[json: 'crate']
	repository_owner string
	repository_name string
	workflow_filename string
	environment ?string @[json_null]
}
pub struct GitHubConfig implements IClone {
pub:
	id SerdeI32 @[required]
	crate_name string @[json: 'crate'; required]
	repository_owner string @[required]
	repository_owner_id SerdeI32 @[required]
	repository_name string @[required]
	workflow_filename string @[required]
	environment ?string
	created_at Timestamp @[required]
}

pub enum ErrorKind { permission_denied not_found upstream request }
pub struct CratesIoError implements IError {
pub:
	kind ErrorKind
	status int
	message string
}
pub fn (err &CratesIoError) code() int { return err.status }
pub fn (err &CratesIoError) msg() string {
	return match err.kind {
		.permission_denied { 'crates.io denied permission (${err.status}): ${err.message}' }
		.not_found { 'crates.io could not find the requested resource: ${err.message}' }
		.upstream { 'crates.io request failed with ${err.status}: ${err.message}' }
		.request { err.message.clone() }
	}
}

struct ErrorDetail { detail string @[required] }
struct ErrorResponse { errors []ErrorDetail @[required] }
fn response_error(status int, body &string) CratesIoError {
	mut message := body.clone()
	if response := json2.decode[ErrorResponse](body.clone(), strict: true) {
		mut messages := []string{}
		for detail in response.errors { messages << detail.detail.clone() }
		message = messages.join('; ')
	}
	return CratesIoError{status: status, message: message,
		kind: if status in [401, 403] { .permission_denied } else if status == 404 { .not_found } else { .upstream }}
}

fn parse_absolute_url(text &string) !Url {
	parsed := urllib.parse(text.clone())!
	if parsed.scheme.len == 0 || (parsed.scheme in ['http', 'https'] && parsed.host.len == 0) { return error('absolute URL required') }
	return Url{text: parsed.str()}
}
