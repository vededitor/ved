module collabextensionsquery

// Typed SeaORM/native database boundary. Calls complete in transaction order;
// an asynchronous host adapter awaits its operation before returning a result.
pub interface Backend {
mut:
	begin() !
	commit() !
	rollback()
	find_extension(external_id &string) !ExtensionLookup
	all_extensions() ![]Extension
	versions_for(ids &[]i64) ![]ExtensionVersion
	all_versions() ![]ExtensionVersion
	support_returning() bool
	insert_extension(external_id &string, name &string, latest_version &string, returning bool) !ExtensionLookup
	insert_versions_ignore_conflicts(versions []ExtensionVersion) !
	update_latest(id i64, name &string, version &string) !
	increment_version_downloads(extension_id i64, version &string) !
	increment_total_downloads(extension_id i64) !
	log_error(message &string)
}

pub struct Database implements Owned {
pub mut:
	backend Backend
}

pub fn new_database(backend Backend) Database { return Database{backend: backend} }

pub struct Extension implements IClone {
pub mut:
	id i64
	external_id string
	name string
	latest_version string
	total_download_count i64
}

pub enum ExtensionProvides {
	languages themes icon_themes grammars language_servers debug_adapters context_servers
	agent_servers slash_commands indexed_docs_providers snippets
}

pub struct PrimitiveDateTime {
pub:
	unix_seconds i64
	nanosecond u32
}

pub struct UtcDateTime { pub: unix_seconds i64 nanosecond u32 }

pub struct ExtensionVersion implements IClone {
pub mut:
	extension_id i64
	published_at PrimitiveDateTime
	version string
	authors string
	repository string
	description string
	schema_version i32
	wasm_api_version ?string
	provides []ExtensionProvides
	download_count i64
}

pub struct NewExtensionVersion implements IClone {
pub:
	name string
	version Version
	description string
	authors []string
	repository string
	schema_version i32
	wasm_api_version ?string
	provides []ExtensionProvides
	published_at PrimitiveDateTime
}

pub struct IntRange { pub: first i32 last i32 }
pub struct VersionRange implements IClone { pub: first Version last Version }
pub struct ExtensionVersionConstraints implements IClone { pub: schema_versions IntRange wasm_api_versions VersionRange }
pub struct LatestVersion implements IClone { pub: model ExtensionVersion version Version }
pub struct LatestVersions implements IClone { pub: values map[i64]LatestVersion }
pub struct KnownVersions implements IClone { pub: values map[string][]string }

pub struct ExtensionApiManifest implements IClone {
pub:
	name string
	version string
	authors []string
	description ?string
	repository string
	schema_version ?i32
	wasm_api_version ?string
	provides []ExtensionProvides
}

pub struct ExtensionMetadata implements IClone {
pub:
	id string
	manifest ExtensionApiManifest
	published_at UtcDateTime
	download_count u64
}

// An unwired production backend fails at the first operation. It does not
// fabricate rows or claim that a database transaction was committed.
pub struct MissingBackend {}
pub fn (mut _ MissingBackend) begin() ! { return error('extension database backend is not connected') }
pub fn (mut _ MissingBackend) commit() ! { return error('extension database backend is not connected') }
pub fn (mut _ MissingBackend) rollback() {}
pub fn (mut _ MissingBackend) find_extension(_ &string) !ExtensionLookup { return error('extension database backend is not connected') }
pub fn (mut _ MissingBackend) all_extensions() ![]Extension { return error('extension database backend is not connected') }
pub fn (mut _ MissingBackend) versions_for(_ &[]i64) ![]ExtensionVersion { return error('extension database backend is not connected') }
pub fn (mut _ MissingBackend) all_versions() ![]ExtensionVersion { return error('extension database backend is not connected') }
pub fn (mut _ MissingBackend) support_returning() bool { return false }
pub fn (mut _ MissingBackend) insert_extension(_ &string, _ &string, _ &string, _ bool) !ExtensionLookup { return error('extension database backend is not connected') }
pub fn (mut _ MissingBackend) insert_versions_ignore_conflicts(_ []ExtensionVersion) ! { return error('extension database backend is not connected') }
pub fn (mut _ MissingBackend) update_latest(_ i64, _ &string, _ &string) ! { return error('extension database backend is not connected') }
pub fn (mut _ MissingBackend) increment_version_downloads(_ i64, _ &string) ! { return error('extension database backend is not connected') }
pub fn (mut _ MissingBackend) increment_total_downloads(_ i64) ! { return error('extension database backend is not connected') }
pub fn (mut _ MissingBackend) log_error(_ &string) {}

pub struct ExtensionLookup implements IClone { pub: value ?Extension }
pub struct MetadataLookup implements IClone { pub: value ?ExtensionMetadata }
