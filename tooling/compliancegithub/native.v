module compliancegithub

import sync.arc

pub enum NativeAssociation { owner member collaborator contributor first_time_contributor first_timer mannequin none unknown }
pub enum NativeReviewState { approved changes_requested commented dismissed pending unknown }
pub struct NativeLabel implements IClone { pub: name string }
pub struct NativePullRequest implements IClone { pub: number u64 user Maybe[GithubUser] merged_by Maybe[GithubUser] labels Maybe[[]NativeLabel] }
pub struct NativeReview implements IClone { pub: user Maybe[GithubUser] state ?NativeReviewState body Maybe[string] association ?NativeAssociation }
pub struct NativeComment implements IClone { pub: user GithubUser body Maybe[string] association ?NativeAssociation }
pub struct Installation implements IClone { pub: id u64 account GithubUser }
pub enum PageKind { reviews comments members }
pub type PageItem = NativeReview | NativeComment | GithubUser
pub struct Page { pub: id u64 }
// The host awaits each HTTP or stream operation before returning its owned
// result. Request strings are borrowed synchronously and cannot be retained.
pub interface NativeApi {
	install_tls_provider()
	build_application(app_id u64, rsa_pem &string, in_memory_cache bool) !u64
	installations_await(application u64) ![]Installation
	installation(application u64, id u64) !u64
	release_client(id u64)
	pull_request_await(client u64, owner &string, repo &string, number u64) !NativePullRequest
	page_await(client u64, kind PageKind, owner &string, repo &string, number u64, page_size u8) !Page
	stream_next_await(client u64, page u64) !Maybe[PageItem]
	release_stream(page u64)
	graphql_await(client u64, query &QueryBody) !string
	decode_metadata(json &string) !GraphQLResponse[CommitMetadataResponse]
	commit_files_await(client u64, owner &string, repo &string, sha &string) !Maybe[[]CommitFileChange]
	permission_await(client u64, path &string) !string
	add_labels_await(client u64, owner &string, repo &string, number u64, labels &[]string) !
}
pub struct Runtime implements Owned, Drop { mut: inner arc.Arc[NativeApi] @[required] }
// Retained erased implementations must own all their captures.
@[unsafe]
pub fn runtime(api NativeApi) Runtime { return Runtime{inner: arc.new(api)} }
pub fn (runtime &Runtime) clone() Runtime { return Runtime{inner: runtime.inner.clone()} }
pub fn (mut runtime Runtime) drop() { runtime.inner.drop() }
struct ClientCore implements Owned, Drop {
	id u64
mut:
	runtime Runtime @[required]
	released bool
}
fn (mut client ClientCore) drop() {
	if client.released { return }
	client.released = true
	client.runtime.inner.get().release_client(client.id)
	client.runtime.drop()
}
pub struct Client implements Owned, Drop { mut: core arc.Arc[ClientCore] @[required] }
pub fn (client &Client) clone() Client { return Client{core: client.core.clone()} }
pub fn (mut client Client) drop() { client.core.drop() }
fn (client &Client) handle() u64 { return client.core.get().id }
fn (client &'a Client) native['a]() &'a NativeApi { return client.core.get().runtime.inner.get() }
pub fn new_client(runtime &Runtime, app_id u64, key &string, org &string) !Client {
	api := runtime.inner.get()
	api.install_tls_provider()
	application := api.build_application(app_id, key, true)!
	defer { api.release_client(application) }
	installations := api.installations_await(application) or { return error('Failed to fetch installations: ${err.msg()}') }
	for installation in installations {
		if installation.account.login == *org {
			id := api.installation(application, installation.id)!
			return Client{core: arc.new(ClientCore{id: id, runtime: runtime.clone()})}
		}
	}
	return error('Could not find Zed repository in installations')
}

pub interface ItemPredicate { accepts(item &PageItem) bool }
struct EveryItem {}
fn (_ EveryItem) accepts(_ &PageItem) bool { return true }
pub fn (client &Client) get_all(page Page) ![]PageItem { return client.get_filtered(page, EveryItem{}) }
pub fn (client &Client) get_filtered(page Page, predicate ItemPredicate) ![]PageItem {
	defer { client.native().release_stream(page.id) }
	mut results := []PageItem{}
	results.flags.set(.noslices)
	for {
		mut candidate := client.native().stream_next_await(client.handle(), page.id)!
		if item := candidate.take() {
			if !predicate.accepts(&item) { break }
			results << item
		} else { break }
	}
	return results
}

pub fn convert_author_association(value NativeAssociation) AuthorAssociation {
	return match value { .owner { .owner } .member { .member } .collaborator { .collaborator } .contributor { .contributor } .first_time_contributor { .first_time_contributor } .first_timer { .first_timer } .mannequin { .mannequin } .none, .unknown { .none } }
}
pub const page_size = u8(100)
