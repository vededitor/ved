// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

fn (mut job WorkJob) advance(mut store ExtensionStore, host &Host) !Outcome {
	match job.kind {
		.fetch {
			values := fetch_extensions_from_api(mut job.run, &job.path, &job.query, host)!
			if !job.updates { return Outcome{ extensions: values } }
			index := job.run.snapshot(store)
			mut filtered := []ExtensionMetadata{}
			for value in values {
				if installed := index.extensions[value.id] {
					if installed.manifest.get().version == value.manifest.version { continue }
				}
				filtered << value.clone()
			}
			return Outcome{ extensions: filtered }
		}
		.install {
			install_at_endpoint(mut job.run, mut store, &job.id, &job.url, job.operation, host)!
		}
		.uninstall { uninstall_extension(mut job.run, mut store, &job.id, &job.index, host)! }
		.install_dev { install_dev_extension(mut job.run, mut store, &job.path, host)! }
		.rebuild_dev { rebuild_dev_extension(mut job.run, mut store, &job.id, host)! }
		.upgrade_list {
			mut extensions := job.extensions.clone()
			if job.updates {
				result := job.run.fetch_updates(mut store, host)!
				if result.failure.len > 0 { return error(result.failure.clone()) }
				extensions = result.extensions.clone()
			}
			upgrade_extensions(mut job.run, mut store, &extensions, host)!
		}
		.rebuild_index {
			return Outcome{ index: rebuild_extension_index(mut job.run, &store.work_dir, &store.installed_dir, &store.index_path, store.path_style, host)! }
		}
		.update_extensions {
			extensions_updated(mut job.run, mut store, &job.index, &job.old_index, &job.modified, host)!
		}
		.prepare_remote {
			loaded := job.index.extensions[job.id] or { return error('extension no longer installed') }
			prepare_remote_extension(mut job.run, &store.installed_dir, &job.id, job.dev, &job.path, &loaded, store.path_style, host)!
		}
		.plugin_language {
			return Outcome{ language: load_plugin_language(mut job.run, &job.path, copy_option(job.query_files), store.path_style, host)! }
		}
		.remote_sync { sync_extensions_to_remote(mut job.run, mut store, job.client_id, host)! }
	}
	return Outcome{}
}

pub fn (mut store ExtensionStore) prepare_remote_extension(id string, is_dev bool, directory string) Task {
	if id !in store.extension_index.extensions {
		return ready_task(Outcome{ failure: 'extension no longer installed' })
	}
	mut job := store.job(.prepare_remote)
	job.id = id
	job.dev = is_dev
	job.path = directory
	job.index = store.extension_index.clone()
	return store.spawn(job)
}

pub fn (store &ExtensionStore) language_loader(path string, query_files ?[]string) LanguageLoader {
	return LanguageLoader{ dependencies: store.dependencies.clone(), path: path, query_files: query_files, style: store.path_style }
}
