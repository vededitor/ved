// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

pub fn (mut store ExtensionStore) extensions_updated(index ExtensionIndex, host &Host) Task {
	mut job := store.job(.update_extensions)
	job.index = index
	job.old_index = store.extension_index.clone()
	job.modified = store.modified_extensions.clone()
	store.modified_extensions.clear()
	ticket := job.ticket.clone()
	// Source synchronous registration executes before returning its load task.
	// Native adapters for synchronous proxy methods must return Ready.
	if result := job.advance(mut store, host) {
		job.ticket.complete(result)
		store.finish_job(&job, host)
		job.drop()
	} else {
		if is_yield(err) {
			store.jobs << job
		} else {
			message := err.msg()
			host.log(&message)
			job.ticket.complete(Outcome{ failure: message })
			store.finish_job(&job, host)
			job.drop()
		}
	}
	return ticket
}

fn (mut run Runner) finish_reload(mut store ExtensionStore) {
	if _ := run.cached() { return }
	store.complete_reload()
	run.remember(Memo{})
}

fn (mut run Runner) suppressed_removal(mut store ExtensionStore, ids &[]string, host &Host) {
	if _ := run.cached() { return }
	for id in ids {
		mut task := store.uninstall_extension(id.clone(), host)
		store.detach(&task)
		task.drop()
	}
	run.remember(Memo{})
}

fn (mut run Runner) apply_index(mut store ExtensionStore, index ExtensionIndex, remote_changed bool, host &Host) {
	if _ := run.cached() { return }
	store.extension_index = index
	host.notify()
	host.emit(Event{ kind: .updated })
	if remote_changed { store.sync_remote_clients() }
	run.remember(Memo{})
}

fn (mut run Runner) retain_wasm(mut store ExtensionStore, values []LoadedWasm) {
	if _ := run.cached() { return }
	store.wasm_extensions << values
	run.remember(Memo{})
}

fn (mut run Runner) remove_wasm(mut store ExtensionStore, ids &[]string) {
	if _ := run.cached() { return }
	mut retained := []LoadedWasm{}
	for i in 0 .. store.wasm_extensions.len {
		if store.wasm_extensions[i].manifest.get().id !in *ids {
			retained << store.wasm_extensions[i].clone()
		}
	}
	store.wasm_extensions = retained
	run.remember(Memo{})
}

fn (mut run Runner) telemetry(values []Pair, host &Host) {
	if _ := run.cached() { return }
	host.telemetry_loaded(&values)
	run.remember(Memo{})
}

fn extensions_updated(mut run Runner, mut store ExtensionStore, input &ExtensionIndex, old &ExtensionIndex, modified &map[string]bool, host &Host) ! {
	mut new_index := input.clone()
	mut suppressed_ids := []string{}
	for id in sorted_extension_ids(&new_index) {
		if suppressed(&id) {
			suppressed_ids << id.clone()
			new_index.extensions.delete(id)
		}
	}
	mut unload := []string{}
	mut load := []string{}
	for id in sorted_extension_ids(old) {
		if next := new_index.extensions[id] {
			previous := old.extensions[id] or { continue }
			if !extension_entry_equal(&previous, &next) || (*modified)[id] {
				unload << id.clone()
				load << id.clone()
			}
		} else {
			unload << id.clone()
		}
	}
	for id in sorted_extension_ids(&new_index) { if id !in old.extensions { load << id.clone() } }
	load.sort()
	unload.sort()
	if load.len == 0 && unload.len == 0 {
		run.finish_reload(mut store)
		run.suppressed_removal(mut store, &suppressed_ids, host)
		return
	}
	mut reloads := 0
	for id in unload { if id in load { reloads++ } }
	run.log('extensions updated. loading ${load.len - reloads}, reloading ${reloads}, unloading ${unload.len - reloads}', host)
	old_remote := old.extensions_to_sync_to_remote()
	new_remote := new_index.extensions_to_sync_to_remote()
	mut remote_changed := false
	for id in unload { if old_remote.contains(&id) { remote_changed = true } }
	for id in load { if new_remote.contains(&id) { remote_changed = true } }
	mut versions := []Pair{}
	for id in load {
		if id in new_index.extensions {
			versions << Pair{ name: id.clone(), value: new_index.extensions[id].manifest.get().version.clone() }
		}
	}
	run.telemetry(versions, host)
	mut themes_remove := []string{}
	mut icons_remove := []string{}
	for name in sorted_strings(&old.themes) {
		if old.themes[name].extension in unload { themes_remove << name.clone() }
	}
	for name in sorted_strings(&old.icon_themes) {
		if old.icon_themes[name].extension in unload { icons_remove << name.clone() }
	}
	mut languages_remove := []string{}
	mut languages_readd := []LanguageCandidate{}
	for name in sorted_strings(&old.languages) {
		if old.languages[name].extension !in unload { continue }
		if next := new_index.languages[name] {
			if next.extension !in load {
				languages_readd << LanguageCandidate{ name: name.clone(), entry: next.clone() }
				continue
			}
		}
		languages_remove << name.clone()
	}
	mut grammars_remove := []string{}
	mut servers_remove := []NativeRequest{}
	for id in unload {
		manifest := old.extensions[id].manifest.get()
		grammars_remove << sorted_strings(&manifest.grammars)
		for server in sorted_strings(&manifest.language_servers) {
			for language in manifest.language_servers[server] {
				servers_remove << NativeRequest{ kind: .remove_language_server, id: server.clone(), name: language.clone() }
			}
		}
	}
	removal_group := run.start_group(servers_remove, host)
	for id in unload {
		manifest := old.extensions[id].manifest.get()
		for context in manifest.context_servers {
			_ = run.require(NativeRequest{ kind: .unregister_context_server, id: context.clone() }, host)!
		}
		for adapter in sorted_strings(&manifest.debug_adapters) {
			_ = run.require(NativeRequest{ kind: .unregister_debug_adapter, id: adapter.clone() }, host)!
		}
		for locator in manifest.debug_locators {
			_ = run.require(NativeRequest{ kind: .unregister_debug_locator, id: locator.clone() }, host)!
		}
	}
	run.remove_wasm(mut store, &unload)
	_ = run.require(NativeRequest{ kind: .remove_themes, names: themes_remove }, host)!
	_ = run.require(NativeRequest{ kind: .remove_icon_themes, names: icons_remove }, host)!
	_ = run.require(NativeRequest{ kind: .update_languages, names: []string{}, grammars: grammars_remove.map(Pair{ name: it }) }, host)!
	mut grammars_add := []Pair{}
	mut themes_add := []string{}
	mut icons_add := []Pair{}
	mut snippets_add := []string{}
	for id in load {
		manifest := new_index.extensions[id].manifest.get()
		root := joined(store.path_style, &store.installed_dir, &id)
		for name in sorted_strings(&manifest.grammars) {
			grammar_root := child(&root, 'grammars', store.path_style)
			path := joined(store.path_style, &grammar_root, &name)
			ext := 'wasm'
			grammars_add << Pair{ name: name.clone(), value: with_extension(&path, &ext, store.path_style) }
		}
		for path in manifest.themes { themes_add << joined(store.path_style, &root, &path) }
		for path in manifest.icon_themes {
			icons_add << Pair{ name: joined(store.path_style, &root, &path), value: root.clone() }
		}
		for path in manifest.snippets { snippets_add << joined(store.path_style, &root, &path) }
	}
	for registration in languages_readd {
		grammar := copy_option(registration.entry.grammar) or { continue }
		if grammar !in grammars_remove { continue }
		mut owner := ''
		mut candidates := [registration.entry.extension.clone()]
		candidates << sorted_extension_ids(&new_index)
		for id in candidates {
			if id in new_index.extensions {
				if grammar in new_index.extensions[id].manifest.get().grammars {
					owner = id.clone()
					break
				}
			}
		}
		if owner.len == 0 {
			run.log('not re-registering grammar ${grammar} for language ${registration.name}: no installed extension provides it', host)
			continue
		}
		root := joined(store.path_style, &store.installed_dir, &owner)
		grammar_root := child(&root, 'grammars', store.path_style)
		path := joined(store.path_style, &grammar_root, &grammar)
		ext := 'wasm'
		grammars_add << Pair{ name: grammar.clone(), value: with_extension(&path, &ext, store.path_style) }
	}
	_ = run.require(NativeRequest{ kind: .register_grammars, grammars: grammars_add }, host)!
	mut languages_add := []LanguageCandidate{}
	for name in sorted_strings(&new_index.languages) {
		if new_index.languages[name].extension in load {
			languages_add << LanguageCandidate{ name: name.clone(), entry: new_index.languages[name].clone() }
		}
	}
	languages_add << languages_readd.clone()
	mut registrations := []LanguageRegistration{}
	for value in languages_add {
		root := joined(store.path_style, &store.installed_dir, &value.entry.extension)
		path := joined(store.path_style, &root, &value.entry.path)
		registrations << LanguageRegistration{ name: value.name.clone(), entry: value.entry.clone(), path: path.clone(), loader: LanguageLoader{ dependencies: run.dependencies.clone(), path: path, query_files: copy_option(value.entry.query_files), style: store.path_style } }
	}
	update := run.require(NativeRequest{ kind: .update_languages, names: languages_remove, language_registrations: registrations.clone() }, host)!
	if update.registered.len != registrations.len {
		return error('extensionhost: language registration status arity mismatch')
	}
	mut rules_paths := []Pair{}
	for i in 0 .. registrations.len {
		if update.registered[i] {
			rules_paths << Pair{ name: registrations[i].name.clone(), value: joined(store.path_style, &registrations[i].path, &host.rules_file_name) }
		}
	}
	mut rules_remove := update.removed.clone()
	start := registrations.len - languages_readd.len
	for i in 0 .. languages_readd.len {
		if update.registered[start + i] { rules_remove << languages_readd[i].name.clone() }
	}
	if rules_remove.len > 0 {
		_ = run.require(NativeRequest{ kind: .remove_rules, names: rules_remove }, host)!
	}
	run.apply_index(mut store, new_index.clone(), remote_changed, host)
	// The asynchronous part waits for every removed server before loading files.
	run.finish_group(removal_group)!
	for path in themes_add {
		result := run.raw(NativeRequest{ kind: .load_theme, path: path.clone() }, host)!
		if result.failure.len > 0 { run.log(result.failure.clone(), host) }
	}
	for paths in icons_add {
		result := run.raw(NativeRequest{ kind: .load_icon_theme, path: paths.name.clone(), other_path: paths.value.clone() }, host)!
		if result.failure.len > 0 { run.log(result.failure.clone(), host) }
	}
	for path in snippets_add {
		content := run.raw(NativeRequest{ kind: .load_file, path: path.clone() }, host)!
		if content.failure.len > 0 {
			run.log('Cannot load snippets: Loading snippets from ${debug_string(&path)}: ${content.failure}', host)
			continue
		}
		result := run.raw(NativeRequest{ kind: .register_snippet, path: path.clone(), text: content.text.clone() }, host)!
		if result.failure.len > 0 { run.log(result.failure.clone(), host) }
	}
	mut rules := []Pair{}
	for path in rules_paths {
		exists := run.raw(NativeRequest{ kind: .is_file, path: path.value.clone() }, host)!
		if !exists.flag { continue }
		content := run.raw(NativeRequest{ kind: .load_file, path: path.value.clone() }, host)!
		if content.failure.len > 0 {
			run.log(content.failure.clone(), host)
			continue
		}
		parsed := run.raw(NativeRequest{ kind: .parse_rules, text: content.text.clone() }, host)!
		if parsed.failure.len > 0 {
			run.log(parsed.failure.clone(), host)
		} else {
			rules << Pair{ name: path.name.clone(), value: parsed.text.clone() }
		}
	}
	if rules.len > 0 { _ = run.require(NativeRequest{ kind: .set_rules, query: rules }, host)! }
	mut loaded_wasm := []LoadedWasm{}
	for id in load {
		manifest := new_index.extensions[id].manifest.get()
		if manifest.library_kind == none { continue }
		path := joined(store.path_style, &store.installed_dir, &manifest.id)
		wasm := run.raw(NativeRequest{ kind: .wasm_load, path: path.clone(), manifest: manifest.clone() }, host)!
		if wasm.failure.len == 0 && wasm.resources.len > 0 {
			loaded_wasm << LoadedWasm{ manifest: new_index.extensions[id].manifest.clone(), resource: wasm.resources[0].clone() }
		} else {
			run.log('Failed to load extension: ${manifest.id}, Loading extension from ${debug_string(&path)}: ${wasm_failure(&wasm)}', host)
			run.emit(Event{ kind: .failed_to_load, id: manifest.id.clone() }, host)
		}
	}
	run.finish_reload(mut store)
	for value in loaded_wasm {
		manifest := value.manifest.get()
		for server in sorted_strings(&manifest.language_servers) {
			for language in manifest.language_servers[server] {
				_ = run.require(NativeRequest{ kind: .register_language_server, id: server.clone(), name: language.clone(), resources: [value.resource.clone()] }, host)!
			}
		}
		for context in manifest.context_servers {
			_ = run.require(NativeRequest{ kind: .register_context_server, id: context.clone(), resources: [value.resource.clone()] }, host)!
		}
		for adapter in sorted_strings(&manifest.debug_adapters) {
			meta := manifest.debug_adapters[adapter] or { continue }
			root := joined(store.path_style, &store.installed_dir, &manifest.id)
			path := adapter_schema_location(&root, &adapter, &meta, store.path_style)
			_ = run.require(NativeRequest{ kind: .register_debug_adapter, id: adapter.clone(), path: path, resources: [value.resource.clone()] }, host)!
		}
		for locator in manifest.debug_locators {
			_ = run.require(NativeRequest{ kind: .register_debug_locator, id: locator.clone(), resources: [value.resource.clone()] }, host)!
		}
	}
	run.retain_wasm(mut store, loaded_wasm)
	_ = run.require(NativeRequest{ kind: .extensions_loaded }, host)!
	_ = run.require(NativeRequest{ kind: .reload_theme }, host)!
	_ = run.require(NativeRequest{ kind: .reload_icon_theme }, host)!
	run.suppressed_removal(mut store, &suppressed_ids, host)
	if host.extensions_events {
		run.emit(Event{ kind: .installed_changed, global_bus: true }, host)
	}
}

fn wasm_failure(reply &Reply) string {
	if reply.failure.len > 0 { return reply.failure.clone() }
	return 'Wasm adapter did not return an owned extension'
}

fn adapter_schema_location(root &string, name &string, meta &DebugAdapter, style PathStyle) string {
	if schema := copy_option(meta.schema_path) { return joined(style, root, &schema) }
	schemas := child(root, 'debug_adapter_schemas', style)
	ext := 'json'
	file := with_extension(name, &ext, style)
	return joined(style, &schemas, &file)
}
