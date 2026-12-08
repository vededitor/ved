module collabextensionsquery

struct MemoryBackend implements IClone {
mut:
	extensions []Extension
	versions []ExtensionVersion
	saved_extensions []Extension
	saved_versions []ExtensionVersion
	events []string
	logs []string
	returning bool = true
	fail_total bool
	commits int
	rollbacks int
}

fn (mut backend MemoryBackend) begin() ! {
	backend.saved_extensions = backend.extensions.clone()
	backend.saved_versions = backend.versions.clone()
	backend.events << 'begin'
}
fn (mut backend MemoryBackend) commit() ! { backend.events << 'commit'; backend.commits++ }
fn (mut backend MemoryBackend) rollback() {
	backend.extensions = backend.saved_extensions.clone()
	backend.versions = backend.saved_versions.clone()
	backend.events << 'rollback'
	backend.rollbacks++
}
fn (mut backend MemoryBackend) find_extension(id &string) !ExtensionLookup {
	backend.events << 'find'
	for value in backend.extensions { if value.external_id == *id { return ExtensionLookup{value: value.clone()} } }
	return ExtensionLookup{}
}
fn (mut backend MemoryBackend) all_extensions() ![]Extension { return backend.extensions.clone() }
fn (mut backend MemoryBackend) versions_for(ids &[]i64) ![]ExtensionVersion {
	mut result := []ExtensionVersion{}
	for value in backend.versions { if value.extension_id in *ids { result << value.clone() } }
	return result
}
fn (mut backend MemoryBackend) all_versions() ![]ExtensionVersion { return backend.versions.clone() }
fn (mut backend MemoryBackend) support_returning() bool { return backend.returning }
fn (mut backend MemoryBackend) insert_extension(id &string, name &string, latest &string, returning bool) !ExtensionLookup {
	backend.events << if returning { 'insert-returning' } else { 'insert' }
	for value in backend.extensions { if value.external_id == *id { return if returning { ExtensionLookup{value: value.clone()} } else { ExtensionLookup{} } } }
	value := Extension{id: i64(backend.extensions.len + 1), external_id: id.clone(), name: name.clone(), latest_version: latest.clone()}
	backend.extensions << value.clone()
	return if returning { ExtensionLookup{value: value} } else { ExtensionLookup{} }
}
fn (mut backend MemoryBackend) insert_versions_ignore_conflicts(values []ExtensionVersion) ! {
	backend.events << 'versions'
	for value in values {
		mut duplicate := false
		for stored in backend.versions { if stored.extension_id == value.extension_id && stored.version == value.version { duplicate = true; break } }
		if !duplicate { backend.versions << value.clone() }
	}
}
fn (mut backend MemoryBackend) update_latest(id i64, name &string, version &string) ! {
	backend.events << 'update-latest'
	for index in 0 .. backend.extensions.len {
		if backend.extensions[index].id == id {
			backend.extensions[index].name = name.clone()
			backend.extensions[index].latest_version = version.clone()
		}
	}
}
fn (mut backend MemoryBackend) increment_version_downloads(id i64, version &string) ! {
	backend.events << 'increment-version'
	for index in 0 .. backend.versions.len {
		if backend.versions[index].extension_id == id && backend.versions[index].version == *version { backend.versions[index].download_count++ }
	}
}
fn (mut backend MemoryBackend) increment_total_downloads(id i64) ! {
	backend.events << 'increment-total'
	if backend.fail_total { return error('increment failure') }
	for index in 0 .. backend.extensions.len { if backend.extensions[index].id == id { backend.extensions[index].total_download_count++ } }
}
fn (mut backend MemoryBackend) log_error(message &string) { backend.logs << message.clone() }

fn fixture_version(text string) Version { return parse_version(text) or { panic('bad version fixture') } }

fn test_latest_version_constraints_invalid_versions_and_equal_version_replacement() {
	backend := MemoryBackend{extensions: [Extension{id: 1, external_id: 'one'}], versions: [
		ExtensionVersion{extension_id: 1, version: 'broken'},
		ExtensionVersion{extension_id: 1, version: '1.9.0', schema_version: 2},
		ExtensionVersion{extension_id: 1, version: '1.10.0', schema_version: 2, wasm_api_version: '0.1.0'},
		ExtensionVersion{extension_id: 1, version: '1.11.0', schema_version: 2, wasm_api_version: 'broken'},
		ExtensionVersion{extension_id: 1, version: '2.0.0', schema_version: 99},
		ExtensionVersion{extension_id: 1, version: '1.10.0', schema_version: 2, description: 'later equal'},
		ExtensionVersion{extension_id: 9, version: '9.0.0'},
	]}
	mut database := new_database(backend)
	items := [Extension{id: 1}]
	limits := ExtensionVersionConstraints{schema_versions: IntRange{2, 2}, wasm_api_versions: VersionRange{fixture_version('0.1.0'), fixture_version('0.2.0')}}
	latest := database.get_latest_versions_for_extensions(&items, &limits) or { panic(err) }
	assert latest.values.len == 1
	assert latest.values[1].model.version == '1.10.0'
	assert latest.values[1].model.description == 'later equal'
	snapshot := (database.backend as MemoryBackend).clone()
	assert snapshot.logs.len == 2
}

fn test_get_extension_distinguishes_missing_row_from_no_compatible_version() {
	mut database := new_database(MemoryBackend{extensions: [Extension{id: 1, external_id: 'one'}]})
	id := 'one'
	metadata := database.get_extension(&id, none) or { panic(err) }
	assert metadata.value == none
	absent := 'absent'
	mut failed := false
	database.get_extension(&absent, none) or { failed = true; assert err.msg() == 'no such extension: absent' }
	assert failed
	snapshot := (database.backend as MemoryBackend).clone()
	assert snapshot.commits == 1 && snapshot.rollbacks == 1
}

fn test_known_versions_are_lexically_sorted_unique_and_skip_unknown_extensions() {
	mut database := new_database(MemoryBackend{extensions: [Extension{id: 1, external_id: 'one'}, Extension{id: 2, external_id: 'empty'}],
		versions: [ExtensionVersion{extension_id: 1, version: '2.0.0'}, ExtensionVersion{extension_id: 1, version: '10.0.0'},
			ExtensionVersion{extension_id: 1, version: '2.0.0'}, ExtensionVersion{extension_id: 99, version: '1.0.0'}]})
	known := database.get_known_extension_versions() or { panic(err) }
	assert known.values['one'] == ['10.0.0', '2.0.0']
	assert 'empty' !in known.values
}

fn test_insert_versions_preserves_conflicts_chooses_semantic_max_and_sqlite_fallback() {
	mut database := new_database(MemoryBackend{returning: false,
		extensions: [Extension{id: 1, external_id: 'one', name: 'older', latest_version: '1.9.0'}]})
	updates := {'one': [NewExtensionVersion{name: 'newest', version: fixture_version('1.10.0'), authors: ['Alice', 'Bob'], schema_version: 1,
		provides: [.themes, .languages, .themes, .debug_adapters], published_at: PrimitiveDateTime{42, 999}},
		NewExtensionVersion{name: 'older input', version: fixture_version('1.8.0')}], 'empty': []NewExtensionVersion{}}
	database.insert_extension_versions(&updates) or { panic(err) }
	database.insert_extension_versions(&updates) or { panic(err) }
	snapshot := (database.backend as MemoryBackend).clone()
	assert snapshot.extensions.len == 1 && snapshot.extensions[0].latest_version == '1.10.0'
	assert snapshot.extensions[0].name == 'newest' && snapshot.versions.len == 2
	assert snapshot.versions[0].authors == 'Alice, Bob'
	assert snapshot.versions[0].provides == [ExtensionProvides.languages, .themes, .debug_adapters]
	assert snapshot.events[..4] == ['begin', 'insert', 'find', 'versions']
	mut update_count := 0
	for event in snapshot.events { if event == 'update-latest' { update_count++ } }
	assert update_count == 1
}

fn test_returning_insert_and_invalid_stored_latest_version() {
	mut database := new_database(MemoryBackend{extensions: [Extension{id: 1, external_id: 'one', name: 'old', latest_version: 'invalid'}]})
	updates := {'one': [NewExtensionVersion{name: 'corrected', version: fixture_version('1.0.0')}],
		'new': [NewExtensionVersion{name: 'created', version: fixture_version('2.0.0')}]}
	database.insert_extension_versions(&updates) or { panic(err) }
	snapshot := (database.backend as MemoryBackend).clone()
	assert snapshot.extensions.len == 2 && snapshot.extensions[0].name == 'corrected'
	assert 'insert-returning' in snapshot.events && 'find' !in snapshot.events
}

fn test_download_counts_missing_versions_and_transaction_rollback() {
	id := 'one'
	missing := 'absent'
	version_text := 'missing-version'
	mut database := new_database(MemoryBackend{extensions: [Extension{id: 1, external_id: 'one'}]})
	assert database.record_extension_download(&id, &version_text) or { panic(err) }
	assert !(database.record_extension_download(&missing, &version_text) or { panic(err) })
	snapshot := (database.backend as MemoryBackend).clone()
	assert snapshot.extensions[0].total_download_count == 1 && snapshot.commits == 2
	mut failing := new_database(MemoryBackend{fail_total: true, extensions: [Extension{id: 1, external_id: 'one'}],
		versions: [ExtensionVersion{extension_id: 1, version: '1.0.0'}]})
	present := '1.0.0'
	mut failed := false
	failing.record_extension_download(&id, &present) or { failed = true }
	assert failed
	rolled_back := (failing.backend as MemoryBackend).clone()
	assert rolled_back.versions[0].download_count == 0 && rolled_back.rollbacks == 1
}

fn test_metadata_consumes_records_trims_unicode_authors_and_drops_subseconds() {
	metadata := metadata_from_extension_and_version(Extension{external_id: 'one', name: 'Extension', total_download_count: -1},
		ExtensionVersion{version: '1.0.0', authors: '\u00a0Alice\u2000, Bob,', description: '', schema_version: 3,
			published_at: PrimitiveDateTime{-1, 999999999}, provides: [.themes, .themes, .languages]})
	assert metadata.id == 'one' && metadata.manifest.authors == ['Alice', 'Bob', '']
	assert metadata.manifest.description or { panic('description') } == ''
	assert metadata.manifest.schema_version or { panic('schema') } == 3
	assert metadata.published_at.unix_seconds == -1 && metadata.published_at.nanosecond == 0
	assert metadata.download_count == u64(18446744073709551615)
	assert metadata.manifest.provides == [ExtensionProvides.languages, .themes]
}

fn test_rust_semver_strictness_numeric_prerelease_and_build_total_order() {
	for text in ['01.0.0', '1.0', '1.0.0-01', '1.0.0+', '1.0.0-a..b'] { assert parse_version(text.clone()) == none }
	large := fixture_version('18446744073709551615.0.0')
	assert large.numbers[0] == u64(18446744073709551615)
	first := fixture_version('1.0.0-alpha.9')
	second := fixture_version('1.0.0-alpha.10')
	assert compare_versions(&first, &second) < 0
	a := fixture_version('1.0.0+9')
	b := fixture_version('1.0.0+10')
	assert compare_versions(&a, &b) < 0
}
