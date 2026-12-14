// vtest vflags: -ownership
module collabextensionsapi

import modules.collaboration.collabserver
import sync.arc

fn release(_ u64) {}
fn resource(kind string) arc.Arc[collabserver.Resource] {
	return arc.new(collabserver.Resource{id: 1, kind: kind, release: release})
}
fn app() collabserver.AppState {
	return collabserver.AppState{db: resource('db'), blob_store_client: [resource('blob')],
		executor: resource('executor'), user_service: resource('users'),
		config: collabserver.Config{zed_environment: arc.new('test'.to_owned()), blob_store_bucket: 'bucket'}}
}

struct FakeHost {
mut:
	page int
	inserted int
	manifest_reads int
	errors int
	constraints_seen bool
	last_key string
	version_exists bool = true
}
fn (mut host FakeHost) get_extension(_ &collabserver.Resource, _ &string, constraints ?VersionConstraints) !ExtensionLookup {
	host.constraints_seen = constraints != none
	return ExtensionLookup{found: true, version: '1.0.0'}
}
fn (mut host FakeHost) record_extension_download(_ &collabserver.Resource, _ &string, _ &string) !bool { return host.version_exists }
fn (mut host FakeHost) presign(_ &collabserver.Resource, bucket &string, key &string, expiry int) !string {
	assert *bucket == 'bucket' && expiry == 180
	host.last_key = key.clone()
	return 'https://download.example/archive'
}
fn (mut host FakeHost) list_objects(_ &collabserver.Resource, _ &string, prefix &string, marker ?string) !ObjectPage {
	assert *prefix == 'extensions/'
	host.page++
	if host.page == 1 {
		assert marker == none
		return ObjectPage{contents: [ListedObject{key: 'extensions/x/0.9.0/manifest.json'}, ListedObject{key: 'extensions/x/1.0.0/manifest.json'}], is_truncated: true}
	}
	assert marker or { '' } == 'extensions/x/1.0.0/manifest.json'
	return ObjectPage{contents: [ListedObject{key: 'unrelated/x/manifest.json'}, ListedObject{key: 'extensions/x/bad/manifest.json'}, ListedObject{}]}
}
fn (_ &FakeHost) get_known_extension_versions(_ &collabserver.Resource) !map[string][]string { return {'x': ['0.9.0']} }
fn (mut host FakeHost) get_manifest(_ &collabserver.Resource, _ &string, key &string) !ManifestObject {
	host.manifest_reads++
	return ManifestObject{body: key.bytes(), last_modified: Timestamp{unix_seconds: 3, nanosecond: 123}}
}
fn (_ &FakeHost) collect_body(object &ManifestObject) ![]u8 { return object.body.clone() }
fn (_ &FakeHost) decode_manifest(bytes &[]u8) !Manifest {
	return Manifest{name: 'extension', version: if bytes.bytestr().contains('/bad/') { 'bad' } else { '1.0.0' }, authors: ['author'], repository: 'repo', provides: ['languages']}
}
fn (_ &FakeHost) parse_version(value &string) !SemanticVersion {
	if *value == 'bad' { return error('bad version') }
	return SemanticVersion{value: value.clone()}
}
fn (_ &FakeHost) utc_from_timestamp(timestamp Timestamp) !PrimitiveDateTime { return PrimitiveDateTime{unix_seconds: timestamp.unix_seconds, nanosecond: timestamp.nanosecond} }
fn (mut host FakeHost) insert_extension_versions(_ &collabserver.Resource, versions &map[string][]NewExtensionVersion) ! {
	for _, additions in versions {
		host.inserted += additions.len
		for addition in additions {
			assert addition.schema_version == 0 && addition.description == ''
			assert addition.published_at.nanosecond == 123
		}
	}
}
fn (_ &FakeHost) spawn_detached(_ PeriodicTask) {}
fn (_ &FakeHost) sleep_then_resume(_ int, _ PeriodicTask) {}
fn (_ &FakeHost) log_info(_ &string) {}
fn (mut host FakeHost) log_error(_ &string) { host.errors++ }

fn test_download_constraints_presigning_and_not_found() {
	app := app()
	mut host := Host(FakeHost{})
	redirect := download_latest_extension(&app, &borrowed_test_input_1, &LatestQuery{min_schema_version: 1}, mut host) or { panic(err) }
	assert redirect.status == 307
	if mut host is FakeHost { assert !host.constraints_seen && host.last_key == 'extensions/x/1.0.0/archive.tar.gz' }
	query := LatestQuery{min_schema_version: 1, max_schema_version: 2,
		min_wasm_api_version: SemanticVersion{value: '0.1.0'}, max_wasm_api_version: SemanticVersion{value: '0.2.0'}}
	_ := download_latest_extension(&app, &borrowed_test_input_1, &query, mut host) or { panic(err) }
	if mut host is FakeHost { assert host.constraints_seen; host.version_exists = false }
	if _ := download_extension(&app, &borrowed_test_input_1, &borrowed_test_input_2, mut host) { assert false }
	else { assert err.code() == 404 }
}

fn test_pagination_known_versions_manifest_errors_and_defaults() {
	app := app()
	mut host := Host(FakeHost{})
	blob := cloned_blob(&app)
	fetch_extensions_from_blob_store(blob.get(), &borrowed_test_input_3, &app, mut host) or { panic(err) }
	if mut host is FakeHost {
		assert host.page == 2 && host.manifest_reads == 2
		assert host.inserted == 1 && host.errors == 1
	}
}

fn test_lossy_manifest_diagnostics_preserve_valid_utf8() {
	assert utf8_lossy(&[u8(0x61), 0xe2, 0x82, 0xac]) == 'a€'
	assert utf8_lossy(&[u8(0xe2), 0x82]) == '�'
	assert utf8_lossy(&[u8(0xe0), 0x80, 0x80]) == '���'
	assert utf8_lossy(&[u8(0xff), 0x61]) == '�a'
}

const borrowed_test_input_1 = 'x'
const borrowed_test_input_2 = 'missing'
const borrowed_test_input_3 = 'bucket'

fn cloned_blob(app &collabserver.AppState) arc.Arc[collabserver.Resource] {
 assert app.blob_store_client.len == 1
 return app.blob_store_client[0].clone()
}
