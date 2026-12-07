// SPDX-License-Identifier: GPL-3.0-or-later
module storedprompts

// Watch template overrides; initially scan, await creation, reload changes,
// and restore built-ins when the directory vanishes.
pub fn run_template_watch(job TemplateWatch, mut host WatchHost) {
	parent := host.parent(&job.directory) or { return }
	mut found_dir_once := false
	for {
		// Check if the templates directory exists and handle its status
		// If it exists, log its presence and check if it's a symlink
		// If it doesn't exist:
		//   - Log that we're using built-in prompts
		//   - Check if it's a broken symlink and log if so
		//   - Set up a watcher to detect when it's created
		// After the first check, set the `found_dir_once` flag
		// This allows us to avoid logging when looping back around after deleting the prompt overrides directory.
		dir_exists := host.is_dir(job.fs.get().native.id, &job.directory)
		symlink := if target := host.read_link(job.fs.get().native.id, &job.directory) {
			?string(target)
		} else {
			?string(none)
		}
		if dir_exists {
			mut message := 'Prompt template overrides directory found at ${job.directory}'
			if target := symlink { message += ' -> ${target}' }
			host.log(.trace, message + '.')
		} else {
			if !found_dir_once {
				host.log(.trace, 'No prompt template overrides directory found at ${job.directory}. Using built-in prompts.')
				if target := symlink {
					host.log(.trace, 'Symlink found pointing to ${target}, but target is invalid.')
				}
			}
			if host.is_dir(job.fs.get().native.id, &parent) {
				watcher := host.watch(job.fs.get().native.id, &parent, 1)
				for {
					batch := host.next_change(watcher.id) or { break }
					if contains_directory(&batch, &job.directory) {
						mut message := 'Prompt template overrides directory detected at ${job.directory}'
						if target := host.read_link(job.fs.get().native.id, &job.directory) {
							message += ' -> ${target}'
						}
						host.log(.trace, message + '.')
						break
					}
				}
			} else {
				return
			}
		}
		found_dir_once = true
		scan_overrides(&job, mut host)
		watch_changes(&job, &parent, mut host)
	}
}

fn contains_directory(batch &ChangeBatch, directory &string) bool {
	for event in batch.events { if event.path == *directory { return true } }
	return false
}

fn restore_built_ins(engine &Engine, mut host WatchHost) {
	mut guard := engine.lock(engine.native.id)
	defer { guard.drop() }
	register_built_in_templates(engine, mut host) or { host.log(.error, err.msg()) }
}

fn scan_overrides(job &TemplateWatch, mut host WatchHost) {
	// Initial scan of the prompt overrides directory
	if entries := host.read_dir(job.fs.get().native.id, &job.directory) {
		for entry in entries.entries {
			if entry.error_message != none { break }
			if entry.path.ends_with('.hbs') {
				if content := host.load(job.fs.get().native.id, &entry.path) {
					name := host.file_stem(&entry.path) or { panic('template file has no stem') }
					host.log(.debug, 'Registering prompt template override: ${name}')
					register_override(job.engine.get(), &name, &content) or { host.log(.error, err.msg()) }
				}
			}
		}
	}
}

fn watch_changes(job &TemplateWatch, parent &string, mut host WatchHost) {
	// Watch both the parent directory and the template overrides directory:
	// - Monitor the parent directory to detect if the template overrides directory is deleted.
	// - Monitor the template overrides directory to re-register templates when they change.
	// Combine both watch streams into a single stream.
	parent_watcher := host.watch(job.fs.get().native.id, parent, 1)
	watcher := host.watch(job.fs.get().native.id, &job.directory, 1)
	combined := host.select_changes(watcher.id, parent_watcher.id)
	for {
		batch := host.next_change(combined.id) or { break }
		if contains_directory(&batch, &job.directory) && !host.is_dir(job.fs.get().native.id, &job.directory) {
			host.log(.info, 'Prompt template overrides directory removed. Restoring built-in prompt templates.')
			restore_built_ins(job.engine.get(), mut host)
			break
		}
		for event in batch.events {
			if host.path_starts_with(&event.path, &job.directory) && host.has_hbs_extension(&event.path) {
				host.log(.info, 'Reloading prompt template override: ${event.path}')
				if content := host.load(job.fs.get().native.id, &event.path) {
					name := host.file_stem(&event.path) or { panic('template file has no stem') }
					register_override(job.engine.get(), &name, &content) or { host.log(.error, err.msg()) }
				} else {
					host.log(.error, err.msg())
				}
			}
		}
	}
	drop_owned(watcher)
	drop_owned(parent_watcher)
}
