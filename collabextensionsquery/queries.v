// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/collab/src/db/queries/extensions.rs.
module collabextensionsquery

pub fn (mut database Database) get_latest_versions_for_extensions(extensions &[]Extension, constraints ?&ExtensionVersionConstraints) !LatestVersions {
	mut ids := []i64{}
	for extension in *extensions { ids << extension.id }
	versions := database.backend.versions_for(&ids)!
	mut maximum := map[i64]LatestVersion{}
	for model in versions {
		parsed := parse_version(model.version.clone()) or {
			message := 'invalid extension version: ${model.version}'
			database.backend.log_error(&message)
			continue
		}
		if model.extension_id in maximum {
			current := maximum[model.extension_id].clone()
			if compare_versions(&current.version, &parsed) > 0 { continue }
		}
		if limits := constraints {
			if model.schema_version < limits.schema_versions.first || model.schema_version > limits.schema_versions.last { continue }
			if wasm := model.wasm_api_version {
				parsed_wasm := parse_version(wasm.clone()) or {
					message := 'invalid wasm API version: ${wasm}'
					database.backend.log_error(&message)
					continue
				}
				if compare_versions(&parsed_wasm, &limits.wasm_api_versions.first) < 0
					|| compare_versions(&parsed_wasm, &limits.wasm_api_versions.last) > 0 { continue }
			}
		}
		maximum[model.extension_id] = LatestVersion{model: model.clone(), version: parsed}
	}
	return LatestVersions{values: maximum}
}

pub fn (mut database Database) get_extension(external_id &string, constraints ?&ExtensionVersionConstraints) !MetadataLookup {
	database.backend.begin()!
	mut committed := false
	defer { if !committed { database.backend.rollback() } }
	found := database.backend.find_extension(external_id)!
	extension := found.value or { return error('no such extension: ${*external_id}') }
	items := [extension.clone()]
	versions := database.get_latest_versions_for_extensions(&items, constraints)!
	mut result := ?ExtensionMetadata(none)
	if latest := versions.values[extension.id] { result = metadata_from_extension_and_version(extension, latest.model.clone()) }
	database.backend.commit()!
	committed = true
	return MetadataLookup{value: result}
}

pub fn (mut database Database) get_known_extension_versions() !KnownVersions {
	database.backend.begin()!
	mut committed := false
	defer { if !committed { database.backend.rollback() } }
	mut external_ids := map[i64]string{}
	extensions := database.backend.all_extensions()!
	for extension in extensions { external_ids[extension.id] = extension.external_id.clone() }
	mut known := map[string][]string{}
	rows := database.backend.all_versions()!
	for row in rows {
		if row.extension_id !in external_ids { continue }
		external_id := external_ids[row.extension_id].clone()
		mut versions := if external_id in known { known[external_id].clone() } else { []string{} }
		mut lower := 0
		mut upper := versions.len
		for lower < upper {
			middle := lower + (upper - lower) / 2
			if versions[middle] < row.version { lower = middle + 1 } else { upper = middle }
		}
		if lower == versions.len || versions[lower] != row.version { versions.insert(lower, row.version.clone()) }
		known[external_id.clone()] = versions
	}
	database.backend.commit()!
	committed = true
	return KnownVersions{values: known}
}

pub fn (mut database Database) insert_extension_versions(versions_by_id &map[string][]NewExtensionVersion) ! {
	database.backend.begin()!
	mut committed := false
	defer { if !committed { database.backend.rollback() } }
	for external_id, versions in *versions_by_id {
		if versions.len == 0 { continue }
		mut latest_index := 0
		for index in 1 .. versions.len {
			if compare_versions(&versions[index].version, &versions[latest_index].version) >= 0 { latest_index = index }
		}
		latest := versions[latest_index].clone()
		latest_text := latest.version.str()
		returning := database.backend.support_returning()
		inserted := database.backend.insert_extension(&external_id, &latest.name, &latest_text, returning)!
		mut selected := ?Extension(none)
		if returning { selected = inserted.value } else {
			// Sqlite
			fallback := database.backend.find_extension(&external_id)!
			selected = fallback.value
		}
		extension := selected or { return error('failed to insert extension') }
		mut pending := []ExtensionVersion{}
		for version in versions {
			pending << ExtensionVersion{extension_id: extension.id, published_at: version.published_at,
				version: version.version.str(), authors: version.authors.join(', '), repository: version.repository.clone(),
				description: version.description.clone(), schema_version: version.schema_version,
				wasm_api_version: clone_optional_string(version.wasm_api_version), provides: normalized_provides(&version.provides)}
		}
		database.backend.insert_versions_ignore_conflicts(pending)!
		if stored := parse_version(extension.latest_version.clone()) {
			if compare_versions(&stored, &latest.version) >= 0 { continue }
		}
		database.backend.update_latest(extension.id, &latest.name, &latest_text)!
	}
	database.backend.commit()!
	committed = true
}

pub fn (mut database Database) record_extension_download(external_id &string, version &string) !bool {
	database.backend.begin()!
	mut committed := false
	defer { if !committed { database.backend.rollback() } }
	model := database.backend.find_extension(external_id)!
	if extension := model.value {
		database.backend.increment_version_downloads(extension.id, version)!
		database.backend.increment_total_downloads(extension.id)!
		database.backend.commit()!
		committed = true
		return true
	}
	database.backend.commit()!
	committed = true
	return false
}

pub fn metadata_from_extension_and_version(extension Extension, version ExtensionVersion) ExtensionMetadata {
	mut authors := []string{}
	for author in version.authors.split(',') { authors << rust_trim(&author) }
	return ExtensionMetadata{id: extension.external_id,
		manifest: ExtensionApiManifest{name: extension.name, version: version.version, authors: authors,
			description: version.description, repository: version.repository, schema_version: version.schema_version,
			wasm_api_version: version.wasm_api_version, provides: normalized_provides(&version.provides)},
		published_at: convert_time_to_chrono(version.published_at), download_count: u64(extension.total_download_count)}
}

pub fn convert_time_to_chrono(value PrimitiveDateTime) UtcDateTime {
	// The Rust conversion rebuilds from integer seconds and intentionally drops
	// the source PrimitiveDateTime's subsecond portion.
	return UtcDateTime{unix_seconds: value.unix_seconds, nanosecond: 0}
}

fn clone_optional_string(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

fn normalized_provides(values &[]ExtensionProvides) []ExtensionProvides {
	mut result := []ExtensionProvides{}
	for candidate in [ExtensionProvides.languages, .themes, .icon_themes, .grammars, .language_servers,
		.debug_adapters, .context_servers, .agent_servers, .slash_commands, .indexed_docs_providers, .snippets] {
		if candidate in *values { result << candidate }
	}
	return result
}

fn rust_trim(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && rust_whitespace(runes[start]) { start++ }
	for end > start && rust_whitespace(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

fn rust_whitespace(value rune) bool {
	return value in [rune(9), 10, 11, 12, 13, 32, 133, 160, 5760, 8232, 8233, 8239, 8287, 12288]
		|| (value >= 8192 && value <= 8202)
}
