// Port of tooling/crates_io_client/src/crates_io_client.rs (rank 1352).
module cratesioclient

import json2

// Sibling types/real and simulated clients are separate translation units.
// Preserve their API boundary with owned DTOs pending the types port.
pub struct SiteMetadata { pub: raw_json string }
pub struct CrateListQuery { pub: raw_json string }
pub struct Crate { pub: raw_json string }
pub struct CrateDetails { pub: raw_json string }
pub struct CrateName { pub: value string }
pub struct CrateUpdate { pub: raw_json string }
pub struct Owner { pub: raw_json string }
pub struct OwnerLogin { pub: value string }
pub struct OwnerAddition { pub: raw_json string }
pub struct GitHubConfig { pub: raw_json string }
pub struct NewGitHubConfig { pub: raw_json string }
pub type GitHubConfigId = u64

pub interface CratesIoClient {
	get_site_metadata() !SiteMetadata

	// Lists every crate matching the query, requesting one page of 100 crates
	// per second.
	list_crates(query &CrateListQuery) ![]Crate
	get_crate(name &CrateName) !CrateDetails

	// Requires a token with the trusted-publishing endpoint scope that
	// belongs to an owner of the crate.
	update_crate(name &CrateName, update &CrateUpdate) !Crate

	// Lists both user and team owners.
	list_owners(name &CrateName) ![]Owner

	// Returns one outcome per requested owner.
	//
	// Requires a token with the change-owners endpoint scope that belongs
	// to a user owner of the crate. crates.io accepts at most ten owners per
	// request.
	add_owners(name &CrateName, owners &[]OwnerLogin) ![]OwnerAddition

	// Requires a token with the change-owners endpoint scope that belongs
	// to a user owner of the crate. crates.io rejects removing the last user
	// owner.
	remove_owners(name &CrateName, owners &[]OwnerLogin) !

	// Requires a token with the trusted-publishing endpoint scope that
	// belongs to an owner of the crate.
	list_github_configs(crate_name &CrateName) ![]GitHubConfig

	// Requires a token with the trusted-publishing endpoint scope that
	// belongs to an owner of the crate with a verified email address.
	// crates.io allows at most five configurations per crate.
	create_github_config(config &NewGitHubConfig) !GitHubConfig

	// Requires a token with the trusted-publishing endpoint scope that
	// belongs to an owner of the configuration's crate.
	delete_github_config(id GitHubConfigId) !
}

pub enum ErrorKind {
	// The token is invalid, or lacks the scope or crate ownership the
	// request requires.
	permission_denied
	not_found
	upstream
	// The request could not be sent or its response could not be read.
	request
}

pub struct CratesIoError {
pub:
	kind ErrorKind
	status int
	message string
}

pub fn (e &CratesIoError) msg() string {
	return match e.kind {
		.permission_denied { 'crates.io denied permission (${e.status}): ${e.message}' }
		.not_found { 'crates.io could not find the requested resource: ${e.message}' }
		.upstream { 'crates.io request failed with ${e.status}: ${e.message}' }
		.request { e.message.clone() }
	}
}

pub fn (e &CratesIoError) code() int { return e.status }

struct ErrorResponse {
	errors []ErrorDetail
}

struct ErrorDetail {
	detail string
}

pub fn from_response(status int, body &string) CratesIoError {
	mut message := body.clone()
	if response := json2.decode[ErrorResponse](body.clone()) {
		mut details := []string{cap: response.errors.len}
		for item in response.errors { details << item.detail.clone() }
		message = details.join('; ')
	}
	kind := match status {
		401, 403 { ErrorKind.permission_denied }
		404 { ErrorKind.not_found }
		else { ErrorKind.upstream }
	}
	return CratesIoError{kind: kind, status: status, message: message}
}

pub fn request_error(message string) CratesIoError {
	return CratesIoError{kind: .request, message: message}
}

pub struct ApiToken {
	value_string string
}

pub fn new_token(value string) ApiToken {
	return ApiToken{value_string: value}
}

pub fn (token &ApiToken) clone() ApiToken {
	return ApiToken{value_string: token.value_string.clone()}
}

pub fn (token &ApiToken) value() string {
	// Return an explicit independent copy rather than an escaping borrow.
	return token.value_string.clone()
}
