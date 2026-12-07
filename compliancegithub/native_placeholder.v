module compliancegithub
// Compilable explicit boundary for an unconnected Octocrab/serde/HTTP host.
pub struct UnavailableNative {}
pub fn (_ UnavailableNative) install_tls_provider() { panic('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) build_application(app_id u64, rsa_pem &string, in_memory_cache bool) !u64 { _ = app_id; _ = rsa_pem; _ = in_memory_cache; return error('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) installations_await(application u64) ![]Installation { _ = application; return error('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) installation(application u64, id u64) !u64 { _ = application; _ = id; return error('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) release_client(id u64) { _ = id; panic('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) pull_request_await(client u64, owner &string, repo &string, number u64) !NativePullRequest { _ = client; _ = owner; _ = repo; _ = number; return error('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) page_await(client u64, kind PageKind, owner &string, repo &string, number u64, page_size u8) !Page { _ = client; _ = kind; _ = owner; _ = repo; _ = number; _ = page_size; return error('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) stream_next_await(client u64, page u64) !Maybe[PageItem] { _ = client; _ = page; return error('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) release_stream(page u64) { _ = page; panic('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) graphql_await(client u64, query &QueryBody) !string { _ = client; _ = query; return error('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) decode_metadata(json &string) !GraphQLResponse[CommitMetadataResponse] { _ = json; return error('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) commit_files_await(client u64, owner &string, repo &string, sha &string) !Maybe[[]CommitFileChange] { _ = client; _ = owner; _ = repo; _ = sha; return error('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) permission_await(client u64, path &string) !string { _ = client; _ = path; return error('compliance GitHub native service is not connected') }
pub fn (_ UnavailableNative) add_labels_await(client u64, owner &string, repo &string, number u64, labels &[]string) ! { _ = client; _ = owner; _ = repo; _ = number; _ = labels; return error('compliance GitHub native service is not connected') }
