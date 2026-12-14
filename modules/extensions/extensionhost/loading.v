// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

fn child(base &string, name string, style PathStyle) string { return joined(style, base, &name) }

fn contextual(reply Reply, context string) !Reply {
	if reply.failure.len > 0 { return error(context + ': ' + reply.failure) }
	return reply
}

fn discover_query_files(mut run Runner, root_path &string, style PathStyle, host &Host) ![]string {
	listing := run.require(NativeRequest{ kind: .read_directory, path: root_path.clone() }, host)!
	mut found := map[string]bool{}
	for entry in listing.paths {
		if entry.failure.len > 0 { return error(entry.failure.clone()) }
		if name := filename(&entry.path, style) {
			if name in host.query_file_names { found[name.clone()] = true }
		}
	}
	mut result := []string{}
	for name in host.query_file_names { if found[name] { result << name.clone() } }
	return result
}

fn load_plugin_queries(mut run Runner, root_path &string, query_files ?[]string, style PathStyle, host &Host) !map[string]string {
	files := copy_option(query_files) or { host.query_file_names.clone() }
	mut requests := []NativeRequest{}
	for file in files {
		requests << NativeRequest{ kind: .load_file, path: joined(style, root_path, &file) }
	}
	values := run.raw_many(requests, -1, -1, host)!
	mut queries := map[string]string{}
	for index in 0 .. files.len {
		if values[index].failure.len == 0 {
			queries[files[index].clone()] = values[index].text.clone()
		}
	}
	return queries
}

fn load_plugin_language(mut run Runner, language_path &string, query_files ?[]string, style PathStyle, host &Host) !LoadedLanguage {
	config_path := joined(style, language_path, &host.language_config_name)
	tasks_path := joined(style, language_path, &host.tasks_file_name)
	files := copy_option(query_files) or { host.query_file_names.clone() }

	mut requests := [NativeRequest{ kind: .load_file, path: config_path }]
	for file in files {
		requests << NativeRequest{ kind: .load_file, path: joined(style, language_path, &file) }
	}
	requests << NativeRequest{ kind: .load_file, path: tasks_path }
	tasks_index := files.len + 1
	values := run.raw_many(requests, 0, tasks_index, host)!
	if values[0].failure.len > 0 { return error(values[0].failure.clone()) }
	mut context := ?string(none)
	if values[tasks_index].failure.len == 0 { context = values[tasks_index].text.clone() }
	mut queries := map[string]string{}
	for i in 0 .. files.len {
		if values[i + 1].failure.len == 0 { queries[files[i].clone()] = values[i + 1].text.clone() }
	}

	return LoadedLanguage{ config: values[0].language.clone(), queries: queries, context_provider_json: context }
}

fn add_extension_to_index(mut run Runner, extension_dir &string, mut index ExtensionIndex, style PathStyle, host &Host) ! {
	loaded := run.require(NativeRequest{ kind: .load_manifest, path: extension_dir.clone() }, host)!
	mut manifest := loaded.manifest.clone()
	id := manifest.id.clone()
	metadata_reply := run.require(NativeRequest{ kind: .metadata, path: extension_dir.clone() }, host)!
	metadata := copy_option(metadata_reply.metadata) or { return error('missing extension directory "${*extension_dir}"') }
	language_dir := child(extension_dir, 'languages', style)
	languages := run.raw(NativeRequest{ kind: .read_directory, path: language_dir.clone() }, host)!
	if languages.failure.len == 0 {
		for language_path in languages.paths {
			if language_path.failure.len > 0 {
				return error('reading entries in language dir "${language_dir}": ${language_path.failure}')
			}
			relative := strip_prefix(&language_path.path, extension_dir, style) or { continue }
			meta := run.raw(NativeRequest{ kind: .metadata, path: language_path.path.clone() }, host)!
			if meta.failure.len > 0 { continue }
			md := copy_option(meta.metadata) or { continue }
			if !md.is_dir { continue }
			config_path := joined(style, &language_path.path, &host.language_config_name)
			// Config and query directory discovery start together, as in try_join.
			joined_results := run.raw_many([
				NativeRequest{ kind: .load_file, path: config_path.clone() },
				NativeRequest{ kind: .read_directory, path: language_path.path.clone() },
			], 0, -1, host)!
			if joined_results[0].failure.len > 0 {
				return error('loading language config from "${config_path}": ${joined_results[0].failure}')
			}
			mut query_files := ?[]string(none)
			if joined_results[1].failure.len > 0 {
				run.log(joined_results[1].failure.clone(), host)
			} else {
				mut found := map[string]bool{}
				mut discovery_error := ''
				for file in joined_results[1].paths {
					if file.failure.len > 0 {
						discovery_error = file.failure.clone()
						break
					}
					if name := filename(&file.path, style) {
						if name in host.query_file_names { found[name.clone()] = true }
					}
				}
				if discovery_error.len > 0 {
					run.log(discovery_error, host)
				} else {
					mut discovered := []string{}
					for name in host.query_file_names {
						if found[name] { discovered << name.clone() }
					}
					query_files = discovered
				}
			}
			relative_valid := relative_path(&relative, style)!
			if relative_valid !in manifest.languages {
				manifest.languages << relative_valid.clone()
			}
			config := &joined_results[0].language
			index.languages[config.name.clone()] = LanguageEntry{ extension: id.clone(), path: relative_valid, matcher_json: config.matcher_json.clone(), hidden: config.hidden, grammar: copy_option(config.grammar), query_files: query_files }
		}
	}
	for icon in [false, true] {
		directory := child(extension_dir, if icon { 'icon_themes' } else { 'themes' }, style)
		listing := run.raw(NativeRequest{ kind: .read_directory, path: directory }, host)!
		if listing.failure.len > 0 { continue }
		for path in listing.paths {
			if path.failure.len > 0 { return error(path.failure.clone()) }
			relative := strip_prefix(&path.path, extension_dir, style) or { continue }
			names := run.raw(NativeRequest{
				kind: if icon {
					.list_icon_theme_names
				} else {
					.list_theme_names
				}
				path: path.path.clone()
			}, host)!
			if names.failure.len > 0 {
				run.log(names.failure.clone(), host)
				continue
			}
			relative_valid := relative_path(&relative, style)!
			if icon {
				if relative_valid !in manifest.icon_themes {
					manifest.icon_themes << relative_valid.clone()
				}
			} else {
				if relative_valid !in manifest.themes { manifest.themes << relative_valid.clone() }
			}
			for name in names.names {
				value := ThemeEntry{ extension: id.clone(), path: relative_valid.clone() }
				if icon {
					index.icon_themes[name.clone()] = value
				} else {
					index.themes[name.clone()] = value
				}
			}
		}
	}
	wasm_path := child(extension_dir, 'extension.wasm', style)
	wasm := run.raw(NativeRequest{ kind: .is_file, path: wasm_path }, host)!
	if wasm.flag && manifest.library_kind == none { manifest.library_kind = 'Rust' }
	index.extensions[id] = entry(manifest, metadata.is_symlink)
}

fn rebuild_extension_index(mut run Runner, work_dir &string, installed_dir &string, index_path &string, style PathStyle, host &Host) !ExtensionIndex {
	start := run.timestamp(host)
	mut index := ExtensionIndex{}
	for path in [work_dir.clone(), installed_dir.clone()] {
		result := run.raw(NativeRequest{ kind: .create_dir, path: path }, host)!
		if result.failure.len > 0 { run.log(result.failure.clone(), host) }
	}
	listing := run.raw(NativeRequest{ kind: .read_directory, path: installed_dir.clone() }, host)!
	if listing.failure.len == 0 {
		for path in listing.paths {
			if path.failure.len > 0 { continue }
			if name := filename(&path.path, style) {
				if name == '.DS_Store' { continue }
			}
			add_extension_to_index(mut run, &path.path, mut index, style, host) or {
				if is_yield(err) { return err }
				run.log(err.msg(), host)
			}
		}
	}
	encoded := run.raw(NativeRequest{ kind: .serialize_index, index: index.clone() }, host)!
	if encoded.failure.len == 0 {
		saved := run.raw(NativeRequest{ kind: .save_file, path: index_path.clone(), text: encoded.text.clone() }, host)!
		if saved.failure.len > 0 {
			run.log('failed to save extension index: ${saved.failure}', host)
		}
	}
	run.log('rebuilt extension index in ${host.monotonic_ms() - start}ms', host)
	return index
}

fn prepare_remote_extension(mut run Runner, installed_dir &string, extension_id &string, is_dev bool, tmp_dir &string, loaded &ExtensionIndexEntry, style PathStyle, host &Host) ! {
	src := joined(style, installed_dir, extension_id)
	manifest := loaded.manifest.get()
	manifest_dest := child(tmp_dir, 'extension.toml', style)
	if is_dev {
		encoded := run.require(NativeRequest{ kind: .serialize_manifest, manifest: manifest.clone() }, host)!
		_ = run.require(NativeRequest{ kind: .save_file, path: manifest_dest, text: encoded.text.clone(), unix_line_ending: true }, host)!
	} else {
		_ = run.require(NativeRequest{ kind: .copy_file, path: child(&src, 'extension.toml', style), other_path: manifest_dest }, host)!
	}
	wasm_source := child(&src, 'extension.wasm', style)
	wasm := run.raw(NativeRequest{ kind: .is_file, path: wasm_source.clone() }, host)!
	if wasm.flag {
		_ = run.require(NativeRequest{ kind: .copy_file, path: wasm_source, other_path: child(tmp_dir, 'extension.wasm', style) }, host)!
	}
	for language in manifest.languages {
		language_source := joined(style, &src, &language)
		config_source := joined(style, &language_source, &host.language_config_name)
		exists := run.raw(NativeRequest{ kind: .is_file, path: config_source.clone() }, host)!
		if exists.flag {
			dest := joined(style, tmp_dir, &language)
			_ = run.require(NativeRequest{ kind: .create_dir, path: dest.clone() }, host)!
			_ = run.require(NativeRequest{ kind: .copy_file, path: config_source, other_path: joined(style, &dest, &host.language_config_name) }, host)!
		}
	}
	for name in sorted_strings(&manifest.debug_adapters) {
		meta := manifest.debug_adapters[name] or { continue }
		schema := debug_schema_path(&name, &meta, style)!
		source := joined(style, &src, &schema)
		exists := run.raw(NativeRequest{ kind: .is_file, path: source.clone() }, host)!
		if exists.flag {
			if parent := parent_path_for_platform(&schema, style == .windows) {
				_ = run.require(NativeRequest{ kind: .create_dir, path: joined(style, tmp_dir, &parent) }, host)!
			}
			_ = run.require(NativeRequest{ kind: .copy_file, path: source, other_path: joined(style, tmp_dir, &schema) }, host)!
		}
	}
}

pub struct LanguageLoader implements Owned, IClone, Drop {
mut:
	dependencies Dependencies
pub mut:
	path        string
	query_files ?[]string
	style       PathStyle
}

pub struct LanguageLoadTask implements Owned, Drop {
mut:
	run         Runner
	path        string
	query_files ?[]string
	style       PathStyle
	completed   bool
}

pub fn (loader &LanguageLoader) start() LanguageLoadTask {
	return LanguageLoadTask{ run: Runner{ dependencies: loader.dependencies.clone() }, path: loader.path.clone(), query_files: copy_option(loader.query_files), style: loader.style }
}

pub fn (mut task LanguageLoadTask) poll(host &Host) ?Outcome {
	if task.completed { return none }
	task.run.restart()
	if language := load_plugin_language(mut task.run, &task.path, copy_option(task.query_files), task.style, host) {
		task.completed = true
		task.run.drop()
		return Outcome{ language: language }
	} else {
		if is_yield(err) { return none }
		task.completed = true
		task.run.drop()
		return Outcome{ failure: err.msg() }
	}
}

@[markused]
pub fn (mut task LanguageLoadTask) drop() {
	task.run.drop()
	task.path = ''
	task.query_files = none
}

@[markused]
pub fn (mut loader LanguageLoader) drop() {
	loader.dependencies.drop()
	loader.path = ''
	loader.query_files = none
}
