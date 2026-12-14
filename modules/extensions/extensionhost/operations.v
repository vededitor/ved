// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

pub fn (mut store ExtensionStore) fetch_extensions(search ?string, provides_filter ?[]string) Task {
	mut query := [Pair{ name: 'max_schema_version', value: schema_current.str() }]
	if text := search { query << Pair{ name: 'filter', value: text.clone() } }
	if filter := provides_filter {
		mut sorted := filter.clone()
		sorted.sort()
		mut unique := []string{}
		for value in sorted { if value !in unique { unique << value.clone() } }
		query << Pair{ name: 'provides', value: unique.join(',') }
	}
	return store.fetch_extensions_from_api('/extensions', query, false)
}

pub fn (mut store ExtensionStore) fetch_extensions_from_api(path string, query []Pair, updates bool) Task {
	mut job := store.job(.fetch)
	job.path = path
	job.query = query
	job.updates = updates
	return store.spawn(job)
}

pub fn (mut store ExtensionStore) fetch_extension_versions(id &string) Task {
	return store.fetch_extensions_from_api('/extensions/${*id}', []Pair{}, false)
}

pub fn (mut store ExtensionStore) fetch_extensions_with_update_available(host &Host) Task {
	low, high := host.wasm_range(store.channel) or { return ready_task(Outcome{ failure: err.msg() }) }
	mut ids := []string{}
	for id in sorted_extension_ids(&store.extension_index) {
		if !store.extension_index.extensions[id].dev && (store.settings.auto_update_extensions[id] or { true }) {
			ids << id.clone()
		}
	}
	query := [Pair{ name: 'min_schema_version', value: '0' },
		Pair{ name: 'max_schema_version', value: schema_current.str() },
		Pair{ name: 'min_wasm_api_version', value: low },
		Pair{ name: 'max_wasm_api_version', value: high }, Pair{ name: 'ids', value: ids.join(',') }]
	return store.fetch_extensions_from_api('/extensions/updates', query, true)
}

pub fn (mut store ExtensionStore) auto_install_extensions(host &Host) {
	if host.test_mode { return }
	for id in sorted_strings(&store.settings.auto_install_extensions) {
		if !(store.settings.auto_install_extensions[id] or { true }) { continue }
		if id !in store.extension_index.extensions && !suppressed(&id) {
			store.install_latest_extension(id.clone(), host)
		}
	}
}

pub fn (mut store ExtensionStore) check_for_updates(host &Host) {
	mut job := store.job(.upgrade_list)
	job.updates = true
	job.detached = true
	_ = store.spawn(job)
}

pub fn (mut store ExtensionStore) upgrade_extensions(extensions []ExtensionMetadata) Task {
	mut job := store.job(.upgrade_list)
	job.extensions = extensions
	return store.spawn(job)
}

pub fn (mut store ExtensionStore) install_extension(id string, version string, host &Host) {
	mut task := store.install_or_upgrade_extension(id, version, .install, host)
	store.detach(&task)
	task.drop()
}

pub fn (mut store ExtensionStore) upgrade_extension(id string, version string, host &Host) Task {
	return store.install_or_upgrade_extension(id, version, .upgrade, host)
}

fn (mut store ExtensionStore) detach(task &Task) {
	for index in 0 .. store.jobs.len {
		if task_identity(&store.jobs[index].ticket, task) {
			store.jobs[index].detached = true
			return
		}
	}
}

pub fn (mut store ExtensionStore) install_latest_extension(id string, host &Host) {
	initial_message := 'installing extension ${id} latest version'
	host.log(&initial_message)
	low, high := host.wasm_range(store.channel) or {
		message := err.msg()
		host.log(&message)
		return
	}
	query := [Pair{ name: 'min_schema_version', value: '0' },
		Pair{ name: 'max_schema_version', value: schema_current.str() },
		Pair{ name: 'min_wasm_api_version', value: low },
		Pair{ name: 'max_wasm_api_version', value: high }]
	url := build_url(&store.dependencies, '/extensions/${id}/download', query, host) or {
		message := err.msg()
		host.log(&message)
		return
	}
	mut task := store.install_or_upgrade_extension_at_endpoint(id, url, .install, host)
	store.detach(&task)
	task.drop()
}

pub fn (mut store ExtensionStore) install_or_upgrade_extension(id string, version string, operation ExtensionOperation, host &Host) Task {
	initial_message := 'installing extension ${id} ${version}'
	host.log(&initial_message)
	url := build_url(&store.dependencies, '/extensions/${id}/${version}/download', []Pair{}, host) or {
		message := err.msg()
		host.log(&message)
		return ready_task(Outcome{})
	}
	return store.install_or_upgrade_extension_at_endpoint(id, url, operation, host)
}

fn build_url(dependencies &Dependencies, path string, query []Pair, host &Host) !string {
	values := block_native(host, dependencies, [NativeRequest{ kind: .build_api_url, path: path, query: query }])!
	if values.len != 1 { return error('extensionhost: URL builder returned wrong arity') }
	if values[0].failure.len > 0 { return error(values[0].failure.clone()) }
	return values[0].text.clone()
}

pub fn (mut store ExtensionStore) install_or_upgrade_extension_at_endpoint(id string, url string, operation ExtensionOperation, host &Host) Task {
	if id in store.operations { return ready_task(Outcome{}) }
	store.operations[id.clone()] = operation
	host.notify()
	mut job := store.job(.install)
	job.id = id.clone()
	job.url = url
	job.operation = operation
	job.run.reserved = [id]
	return store.spawn(job)
}

pub fn (mut store ExtensionStore) uninstall_extension(id string, host &Host) Task {
	if id in store.operations { return ready_task(Outcome{}) }
	store.operations[id.clone()] = .remove
	mut job := store.job(.uninstall)
	job.id = id.clone()
	job.index = store.extension_index.clone()
	job.run.reserved = [id]
	return store.spawn(job)
}

pub fn (mut store ExtensionStore) install_dev_extension(path string) Task {
	mut job := store.job(.install_dev)
	job.path = path
	return store.spawn(job)
}

pub fn (mut store ExtensionStore) rebuild_dev_extension(id string, host &Host) {
	if id in store.operations { return }
	store.operations[id.clone()] = .upgrade
	host.notify()
	mut job := store.job(.rebuild_dev)
	job.id = id.clone()
	job.run.reserved = [id]
	job.detached = true
	_ = store.spawn(job)
}

fn (mut run Runner) snapshot(store &ExtensionStore) ExtensionIndex {
	if cached := run.cached() { return cached.replies[0].index.clone() }
	value := store.extension_index.clone()
	run.remember(Memo{ replies: [Reply{ index: value.clone() }] })
	return value
}

fn (mut run Runner) reserve(mut store ExtensionStore, id &string, operation ExtensionOperation, host &Host) bool {
	if cached := run.cached() { return cached.replies[0].flag }
	result := *id !in store.operations
	if result {
		store.operations[id.clone()] = operation
		run.reserved << id.clone()
		host.notify()
	}
	run.remember(Memo{ replies: [Reply{ flag: result }] })
	return result
}

fn (mut run Runner) release_reservation(mut store ExtensionStore, id &string, host &Host) {
	if _ := run.cached() { return }
	store.operations.delete(*id)
	host.notify()
	mut kept := []string{}
	for value in run.reserved { if value != *id { kept << value.clone() } }
	run.reserved = kept
	run.remember(Memo{})
}

fn (mut run Runner) reload(mut store ExtensionStore, id ?string, host &Host) ! {
	mut task := if cached := run.cached() {
		cached.tasks[0].clone()
	} else {
		value := store.reload(id, host)
		run.remember(Memo{ tasks: [value.clone()] })
		value
	}
	defer { task.drop() }
	_ = run.await_task(&task)!
}

fn (mut run Runner) uninstall(mut store ExtensionStore, id string, host &Host) !Outcome {
	mut task := if cached := run.cached() {
		cached.tasks[0].clone()
	} else {
		value := store.uninstall_extension(id, host)
		run.remember(Memo{ tasks: [value.clone()] })
		value
	}
	defer { task.drop() }
	return run.await_task(&task)!
}

fn (mut run Runner) upgrade(mut store ExtensionStore, id string, version string, host &Host) !Outcome {
	mut task := if cached := run.cached() {
		cached.tasks[0].clone()
	} else {
		value := store.upgrade_extension(id, version, host)
		run.remember(Memo{ tasks: [value.clone()] })
		value
	}
	defer { task.drop() }
	return run.await_task(&task)!
}

fn (mut run Runner) fetch_updates(mut store ExtensionStore, host &Host) !Outcome {
	mut task := if cached := run.cached() {
		cached.tasks[0].clone()
	} else {
		value := store.fetch_extensions_with_update_available(host)
		run.remember(Memo{ tasks: [value.clone()] })
		value
	}
	defer { task.drop() }
	return run.await_task(&task)!
}

fn (mut run Runner) wait_duration(duration u64, host &Host) ! {
	start := run.timestamp(host)
	if _ := run.cached() { return }
	if host.monotonic_ms() < start + duration { return Yield{} }
	run.remember(Memo{})
}

fn (mut run Runner) installed_event(id &string, kind EventKind, manifest_index &ExtensionIndex, host &Host) {
	run.emit(Event{ kind: kind, id: id.clone() }, host)
	if host.extensions_events {
		if manifest := manifest_index.extensions[*id] {
			run.emit(Event{ kind: kind, id: id.clone(), global_bus: true, manifest: [manifest.manifest.get().clone()] }, host)
		}
	}
}

fn fetch_extensions_from_api(mut run Runner, path &string, query &[]Pair, host &Host) ![]ExtensionMetadata {
	url := run.require(NativeRequest{ kind: .build_api_url, path: path.clone(), query: query.clone() }, host)!
	response := run.require(NativeRequest{ kind: .http_get, path: url.text.clone(), follow_redirects: true }, host)!
	body := contextual(run.raw(NativeRequest{ kind: .read_http_body, resources: response.resources.clone() }, host)!, 'error reading extensions')!
	if response.status >= 400 && response.status < 500 {
		text := utf8_lossy(&body.bytes)
		return error('status error ${response.status}, response: ${debug_string(&text)}')
	}
	decoded := run.require(NativeRequest{ kind: .parse_extension_list, bytes: body.bytes.clone() }, host)!
	mut result := []ExtensionMetadata{}
	for extension in decoded.extensions {
		if !suppressed(&extension.id) { result << extension.clone() }
	}
	return result
}

fn install_at_endpoint(mut run Runner, mut store ExtensionStore, id &string, url &string, operation ExtensionOperation, host &Host) ! {
	resource_start := run.cursor
	directory := joined(store.path_style, &store.installed_dir, id)
	response := contextual(run.raw(NativeRequest{ kind: .http_get, path: url.clone(), follow_redirects: true }, host)!, 'downloading extension')!
	mut content_length := ?u64(none)
	for header in response.headers {
		if header.name.to_lower() == 'content-length' {
			content_length = header_length(&header.value)
			break
		}
	}
	body := run.require(NativeRequest{ kind: .read_http_body, resources: response.resources.clone() }, host)!
	if length := content_length {
		if length != u64(body.bytes.len) {
			return error('downloaded extension size ${body.bytes.len} does not match content length ${length}')
		}
	}
	staging := run.raw(NativeRequest{ kind: .create_dir, path: store.staging_dir.clone() }, host)!
	mut temp := Reply{ failure: staging.failure.clone() }
	if staging.failure.len == 0 {
		temp = run.raw(NativeRequest{ kind: .create_temp_dir, path: store.staging_dir.clone() }, host)!
	}
	if temp.failure.len == 0 {
		_ = run.require(NativeRequest{ kind: .unpack_gzip_tar, path: temp.text.clone(), bytes: body.bytes.clone() }, host)!
		_ = run.require(NativeRequest{ kind: .remove_dir, path: directory.clone(), recursive: true, ignore_missing: true }, host)!
		_ = run.require(NativeRequest{ kind: .rename, path: temp.text.clone(), other_path: directory.clone(), overwrite: true, ignore_existing: true, create_parents: true }, host)!
	} else {
		_ = run.require(NativeRequest{ kind: .remove_dir, path: directory.clone(), recursive: true, ignore_missing: true }, host)!
		_ = run.require(NativeRequest{ kind: .unpack_gzip_tar, path: directory.clone(), bytes: body.bytes.clone() }, host)!
	}
	run.release_resources_since(resource_start)
	run.reload(mut store, id.clone(), host)!
	if operation == .install {
		index := run.snapshot(store)
		run.installed_event(id, .installed, &index, host)
	}
}

fn uninstall_extension(mut run Runner, mut store ExtensionStore, id &string, manifest_index &ExtensionIndex, host &Host) ! {
	directory := joined(store.path_style, &store.installed_dir, id)
	work := joined(store.path_style, &store.work_dir, id)
	_ = contextual(run.raw(NativeRequest{ kind: .remove_dir, path: directory.clone(), recursive: true, ignore_missing: true }, host)!, 'Removing extension dir "${directory}"')!
	run.reload(mut store, none, host)!
	for attempt in 0 .. 3 {
		run.wait_duration(u64(attempt * 100), host)!
		removal := run.raw(NativeRequest{ kind: .remove_dir, path: work.clone(), recursive: true, ignore_missing: true }, host)!
		if removal.failure.len == 0 { break }
		if attempt == 2 {
			run.log('Failed to remove extension work dir "${work}" : ${removal.failure}', host)
		}
	}
	run.installed_event(id, .uninstalled, manifest_index, host)
}

fn install_dev_extension(mut run Runner, mut store ExtensionStore, path &string, host &Host) ! {
	loaded := run.require(NativeRequest{ kind: .load_manifest, path: path.clone() }, host)!
	id := loaded.manifest.id.clone()
	current := run.snapshot(store)
	if value := current.extensions[id] {
		if !value.dev {
			result := run.uninstall(mut store, id.clone(), host)!
			if result.failure.len > 0 { run.log(result.failure.clone(), host) }
		}
	}
	if !run.reserve(mut store, &id, .install, host) { return }
	compiled := run.raw(NativeRequest{ kind: .compile_extension, path: path.clone(), manifest: loaded.manifest.clone(), dev: true }, host)!
	if compiled.failure.len > 0 {
		run.log(compiled.failure.clone(), host)
		return error(compiled.failure.clone())
	}
	output := joined(store.path_style, &store.installed_dir, &id)
	metadata_reply := run.require(NativeRequest{ kind: .metadata, path: output.clone() }, host)!
	if metadata := copy_option(metadata_reply.metadata) {
		if metadata.is_symlink {
			_ = run.require(NativeRequest{ kind: .remove_file, path: output.clone(), ignore_missing: true }, host)!
		} else {
			return error('extension ${id} is still installed')
		}
	}
	_ = run.require(NativeRequest{ kind: .create_symlink, path: output, other_path: path.clone() }, host)!
	run.reload(mut store, none, host)!
	index := run.snapshot(store)
	run.installed_event(&id, .installed, &index, host)
}

fn rebuild_dev_extension(mut run Runner, mut store ExtensionStore, id &string, host &Host) ! {
	path := joined(store.path_style, &store.installed_dir, id)
	loaded := run.raw(NativeRequest{ kind: .load_manifest, path: path.clone() }, host)!
	mut result := loaded.clone()
	if loaded.failure.len == 0 {
		result = run.raw(NativeRequest{ kind: .compile_extension, path: path, manifest: loaded.manifest.clone(), dev: true }, host)!
	}
	run.release_reservation(mut store, id, host)
	if result.failure.len == 0 {
		run.reload(mut store, id.clone(), host)!
	} else {
		return error(result.failure.clone())
	}
}

fn upgrade_extensions(mut run Runner, mut store ExtensionStore, extensions &[]ExtensionMetadata, host &Host) ! {
	for extension in extensions {
		index := run.snapshot(store)
		if installed := index.extensions[extension.id] {
			current := parse_version(&installed.manifest.get().version) or { continue }
			latest := parse_version(&extension.manifest.version) or { continue }
			if compare_versions(&current, &latest) >= 0 { continue }
		}
		result := run.upgrade(mut store, extension.id.clone(), extension.manifest.version.clone(), host)!
		if result.failure.len > 0 { run.log(result.failure.clone(), host) }
	}
}

fn header_length(text &string) ?u64 {
	for byte in text.bytes() { if byte != 9 && (byte < 32 || byte > 126) { return none } }
	value := if text.starts_with('+') { text[1..].clone() } else { text.clone() }
	return unsigned_decimal(&value) or { return none }
}

fn debug_string(text &string) string {
	mut result := '"'
	for ch in text.runes() {
		match ch {
			`\n` { result += r'\n' }
			`\r` { result += r'\r' }
			`\t` { result += r'\t' }
			`\0` { result += r'\0' }
			`\\` { result += r'\\' }
			`"` { result += r'\"' }
			else {
				if ch < 32 || ch == 127 {
					result += '\\u{${u32(ch):x}}'
				} else {
					result += ch.str()
				}
			}
		}
	}
	return result + '"'
}

fn utf8_lossy(bytes &[]u8) string {
	mut output := []u8{}
	mut index := 0
	for index < bytes.len {
		first := (*bytes)[index]
		if first < 128 {
			output << first
			index++
			continue
		}
		length := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			0
		}
		if length == 0 {
			output << [u8(0xef), 0xbf, 0xbd]
			index++
			continue
		}
		mut consumed := 1
		mut valid := true
		for consumed < length {
			if index + consumed >= bytes.len {
				valid = false
				break
			}
			byte := (*bytes)[index + consumed]
			if byte < 0x80 || byte > 0xbf || (consumed == 1 && ((first == 0xe0 && byte < 0xa0) || (first == 0xed && byte >= 0xa0) || (first == 0xf0 && byte < 0x90) || (first == 0xf4 && byte >= 0x90))) {
				valid = false
				break
			}
			consumed++
		}
		if valid {
			for offset in 0 .. length { output << (*bytes)[index + offset] }
		} else {
			output << [u8(0xef), 0xbf, 0xbd]
		}
		index += consumed
	}
	return output.bytestr()
}
