// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/collab/src/api/extensions.rs at 1ee5d079.
module collabextensionsapi

import modules.collaboration.collabserver
import sync.arc

pub const extension_fetch_interval_seconds = 300
pub const extension_download_url_lifetime_seconds = 180
pub enum Handler { download_latest download_version }
pub struct Route { pub: path string method string handler Handler }
pub fn router() []Route {
	return [Route{path: '/extensions/:extension_id/download', method: 'GET', handler: .download_latest},
		Route{path: '/extensions/:extension_id/:version/download', method: 'GET', handler: .download_version}]
}

pub struct SemanticVersion implements IClone { pub: value string }
pub struct VersionConstraints implements IClone {
pub:
	min_schema_version i32
	max_schema_version i32
	min_wasm_api_version SemanticVersion
	max_wasm_api_version SemanticVersion
}
pub struct LatestQuery {
pub:
	min_schema_version ?i32
	max_schema_version ?i32
	min_wasm_api_version ?SemanticVersion
	max_wasm_api_version ?SemanticVersion
}
pub struct ExtensionLookup { pub: found bool version string }
pub struct Redirect { pub: status int = 307 url string }
pub struct ListedObject { pub: key ?string }
pub struct ObjectPage { pub: contents []ListedObject is_truncated ?bool }
pub struct Timestamp { pub: unix_seconds i64 nanosecond u32 }
pub struct PrimitiveDateTime { pub: unix_seconds i64 nanosecond u32 }
pub struct ManifestObject { pub: body []u8 last_modified ?Timestamp }
pub struct Manifest implements IClone {
pub:
	name string
	version string
	description ?string
	authors []string
	repository string
	schema_version ?i32
	wasm_api_version ?string
	provides []string
}
pub struct NewExtensionVersion implements IClone {
pub:
	name string
	version SemanticVersion
	description string
	authors []string
	repository string
	schema_version i32
	wasm_api_version ?string
	provides []string
	published_at PrimitiveDateTime
}

pub interface Host {
mut:
	get_extension(db &collabserver.Resource, id &string, constraints ?VersionConstraints) !ExtensionLookup
	record_extension_download(db &collabserver.Resource, id &string, version &string) !bool
	presign(blob &collabserver.Resource, bucket &string, key &string, expires_seconds int) !string
	list_objects(blob &collabserver.Resource, bucket &string, prefix &string, marker ?string) !ObjectPage
	get_known_extension_versions(db &collabserver.Resource) !map[string][]string
	get_manifest(blob &collabserver.Resource, bucket &string, key &string) !ManifestObject
	collect_body(object &ManifestObject) ![]u8
	decode_manifest(bytes &[]u8) !Manifest
	parse_version(value &string) !SemanticVersion
	utc_from_timestamp(timestamp Timestamp) !PrimitiveDateTime
	insert_extension_versions(db &collabserver.Resource, versions &map[string][]NewExtensionVersion) !
	spawn_detached(task PeriodicTask)
	sleep_then_resume(seconds int, task PeriodicTask)
	log_info(message &string)
	log_error(message &string)
}

pub fn download_latest_extension(app &collabserver.AppState, extension_id &string, query &LatestQuery, mut host Host) !Redirect {
	mut constraints := ?VersionConstraints(none)
	if min_schema := query.min_schema_version {
		if max_schema := query.max_schema_version {
			if min_wasm := query.min_wasm_api_version {
				if max_wasm := query.max_wasm_api_version {
					constraints = VersionConstraints{min_schema_version: min_schema,
						max_schema_version: max_schema, min_wasm_api_version: min_wasm.clone(),
						max_wasm_api_version: max_wasm.clone()}
				}
			}
		}
	}
	extension := host.get_extension(app.db.get(), extension_id, constraints)!
	if !extension.found { return error('unknown extension') }
	return download_extension(app, extension_id, &extension.version, mut host)
}

pub fn download_extension(app &collabserver.AppState, extension_id &string, version &string, mut host Host) !Redirect {
	if app.blob_store_client.len == 0 { return collabserver.http(501, 'not supported') }
	blob := &app.blob_store_client[0]
	bucket := app.config.blob_store_bucket or { return collabserver.http(501, 'not supported') }
	exists := host.record_extension_download(app.db.get(), extension_id, version)!
	if !exists { return collabserver.http(404, 'unknown extension version') }
	key := 'extensions/${*extension_id}/${*version}/archive.tar.gz'
	url := host.presign(blob.get(), &bucket, &key, extension_download_url_lifetime_seconds) or {
		return error('creating presigned extension download url: ${err.msg()}')
	}
	return Redirect{url: url}
}

pub struct PeriodicTask {
	app arc.Arc[collabserver.AppState]
	blob arc.Arc[collabserver.Resource]
	bucket string
}
pub fn fetch_extensions_from_blob_store_periodically(app arc.Arc[collabserver.AppState], mut host Host) {
	if app.get().blob_store_client.len == 0 { message := 'no blob store client'; host.log_info(&message); return }
	blob := app.get().blob_store_client[0].clone()
	bucket := app.get().config.blob_store_bucket or { message := 'no blob store bucket'; host.log_info(&message); return }
	host.spawn_detached(PeriodicTask{blob: blob, bucket: bucket.clone(), app: app})
}
// A native executor owns this continuation while sleeping, then runs it again.
// A failure is logged before the unconditional five-minute wait, as in Rust.
pub fn (task PeriodicTask) run(mut host Host) {
	fetch_extensions_from_blob_store(task.blob.get(), &task.bucket, task.app.get(), mut host) or {
		message := err.msg()
		host.log_error(&message)
	}
	host.sleep_then_resume(extension_fetch_interval_seconds, task)
}

fn contains_sorted(values &[]string, sought &string) bool {
	mut first := 0
	mut last := values.len
	for first < last {
		middle := first + (last - first) / 2
		if values[middle] == *sought { return true }
		if values[middle] < *sought { first = middle + 1 } else { last = middle }
	}
	return false
}

pub fn fetch_extensions_from_blob_store(blob &collabserver.Resource, bucket &string, app &collabserver.AppState, mut host Host) ! {
	start_message := 'fetching extensions from blob store'
	host.log_info(&start_message)
	mut next_marker := ?string(none)
	mut published_versions := map[string][]string{}
	prefix := 'extensions/'
	for {
		page := host.list_objects(blob, bucket, &prefix, next_marker)!
		next_marker = none
		message := 'fetched ${page.contents.len} object(s) from blob store'
		host.log_info(&message)
		for object in page.contents {
			key := object.key or { continue }
			parts := key.split('/')
			if parts.len < 4 || parts[0] != 'extensions' || parts[3] != 'manifest.json' { continue }
			mut versions := published_versions[parts[1]].clone()
			versions << parts[2].clone()
			published_versions[parts[1]] = versions
		}
		if (page.is_truncated or { false }) && page.contents.len > 0 {
			if marker := page.contents[page.contents.len - 1].key { next_marker = marker.clone() }
		} else { break }
	}
	count_message := 'found ${published_versions.len} published extensions'
	host.log_info(&count_message)
	known_versions := host.get_known_extension_versions(app.db.get())!
	mut new_versions := map[string][]NewExtensionVersion{}
	for extension_id, versions in published_versions {
		known := known_versions[extension_id] or { []string{} }
		for version in versions {
			if contains_sorted(&known, &version) { continue }
			extension := fetch_extension_manifest(blob, bucket, &extension_id, &version, mut host) or {
				message := err.msg()
				host.log_error(&message)
				continue
			}
			mut additions := new_versions[extension_id].clone()
			additions << extension
			new_versions[extension_id] = additions
		}
	}
	host.insert_extension_versions(app.db.get(), &new_versions)!
	mut count := 0
	for _, versions in new_versions { count += versions.len }
	new_message := 'fetched ${count} new extensions from blob store'
	host.log_info(&new_message)
}

pub fn fetch_extension_manifest(blob &collabserver.Resource, bucket &string, extension_id &string, version &string, mut host Host) !NewExtensionVersion {
	key := 'extensions/${*extension_id}/${*version}/manifest.json'
	object := host.get_manifest(blob, bucket, &key)!
	bytes := host.collect_body(&object) or {
		return error('failed to download manifest for extension ${*extension_id} version ${*version}: ${err.msg()}')
	}
	manifest := host.decode_manifest(&bytes) or {
		return error('invalid manifest for extension ${*extension_id} version ${*version}: ${utf8_lossy(&bytes)}: ${err.msg()}')
	}
	modified := object.last_modified or {
		return error('missing last modified timestamp for extension ${*extension_id} version ${*version}')
	}
	published_at := host.utc_from_timestamp(modified)!
	parsed_version := host.parse_version(&manifest.version) or {
		return error('invalid version for extension ${*extension_id} version ${*version}: ${err.msg()}')
	}
	return NewExtensionVersion{name: manifest.name.clone(), version: parsed_version,
		description: manifest.description or { '' }, authors: manifest.authors.clone(),
		repository: manifest.repository.clone(), schema_version: manifest.schema_version or { i32(0) },
		wasm_api_version: manifest.wasm_api_version, provides: manifest.provides.clone(), published_at: published_at}
}

// Equivalent to String::from_utf8_lossy for malformed manifest diagnostics:
// each invalid maximal UTF-8 subpart becomes one replacement character.
fn utf8_lossy(bytes &[]u8) string {
	mut output := []u8{cap: bytes.len}
	mut index := 0
	for index < bytes.len {
		first := bytes[index]
		if first < 0x80 { output << first; index++; continue }
		width := if first >= 0xc2 && first <= 0xdf { 2 }
			else if first >= 0xe0 && first <= 0xef { 3 }
			else if first >= 0xf0 && first <= 0xf4 { 4 } else { 0 }
		mut valid := width > 0
		mut consumed := 1
		if valid {
			for offset in 1 .. width {
				if index + offset >= bytes.len { valid = false; break }
				byte := bytes[index + offset]
				if byte < 0x80 || byte > 0xbf || (offset == 1 &&
					((first == 0xe0 && byte < 0xa0) || (first == 0xed && byte > 0x9f)
					|| (first == 0xf0 && byte < 0x90) || (first == 0xf4 && byte > 0x8f))) {
					valid = false
					break
				}
				consumed++
			}
		}
		if valid { output << bytes[index..index + width] }
		else { output << [u8(0xef), 0xbf, 0xbd] }
		index += consumed
	}
	return output.bytestr()
}

pub struct MissingHost {}
fn missing() IError { return error('extension HTTP/database/blob-store adapter is not connected') }
pub fn (_ &MissingHost) get_extension(_ &collabserver.Resource, _ &string, _ ?VersionConstraints) !ExtensionLookup { return missing() }
pub fn (_ &MissingHost) record_extension_download(_ &collabserver.Resource, _ &string, _ &string) !bool { return missing() }
pub fn (_ &MissingHost) presign(_ &collabserver.Resource, _ &string, _ &string, _ int) !string { return missing() }
pub fn (_ &MissingHost) list_objects(_ &collabserver.Resource, _ &string, _ &string, _ ?string) !ObjectPage { return missing() }
pub fn (_ &MissingHost) get_known_extension_versions(_ &collabserver.Resource) !map[string][]string { return missing() }
pub fn (_ &MissingHost) get_manifest(_ &collabserver.Resource, _ &string, _ &string) !ManifestObject { return missing() }
pub fn (_ &MissingHost) collect_body(_ &ManifestObject) ![]u8 { return missing() }
pub fn (_ &MissingHost) decode_manifest(_ &[]u8) !Manifest { return missing() }
pub fn (_ &MissingHost) parse_version(_ &string) !SemanticVersion { return missing() }
pub fn (_ &MissingHost) utc_from_timestamp(_ Timestamp) !PrimitiveDateTime { return missing() }
pub fn (_ &MissingHost) insert_extension_versions(_ &collabserver.Resource, _ &map[string][]NewExtensionVersion) ! { return missing() }
pub fn (_ &MissingHost) spawn_detached(_ PeriodicTask) { panic(missing().msg()) }
pub fn (_ &MissingHost) sleep_then_resume(_ int, _ PeriodicTask) { panic(missing().msg()) }
pub fn (_ &MissingHost) log_info(message &string) { println(*message) }
pub fn (_ &MissingHost) log_error(message &string) { eprintln(*message) }
