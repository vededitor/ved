// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/snippet_provider/src/lib.rs.
module snippetprovider

import os
import modules.language.snippetregistry
import sync.arc

pub const watch_interval_ms = u64(1000)

// Snippet with all of the metadata
struct SourceFile {
	/// Language name, or `None` if the snippet file is global.
	kind string
	contents string
	items []arc.Arc[snippetregistry.Snippet]
}

pub struct SnippetProvider implements Owned {
mut:
	directories []string
	files map[string]SourceFile
	last_scan_ms u64
}

// Watches global snippet directory, is created just once and reused across multiple projects
pub struct App {
pub mut:
	extensions snippetregistry.App
mut:
	user SnippetProvider
}

// The host supplies the application snippets path and extension registration hook.
pub fn init(directory &string, init_extensions fn (mut snippetregistry.App) !) !App {
	mut app := App{user: new_global_watcher(directory)}
	snippetregistry.init_global(mut app.extensions)
	init_extensions(mut app.extensions)!
	return app
}

fn new_global_watcher(directory &string) SnippetProvider {
	mut watcher := SnippetProvider{}
	watcher.watch_directory(directory)
	return watcher
}

pub fn new_provider(directories []string) SnippetProvider {
	mut provider := SnippetProvider{}
	for directory in directories {
		provider.watch_directory(&directory)
	}
	return provider
}

/// Add directory to be watched for content changes
fn (mut provider SnippetProvider) watch_directory(directory &string) {
	if *directory in provider.directories { return }
	provider.directories << directory.clone()
	provider.initial_scan(directory)
}

fn (mut provider SnippetProvider) initial_scan(directory &string) {
	names := os.ls(*directory) or { return }
	mut paths := []string{}
	for name in names {
		if name.len > 5 && name.ends_with('.json') {
			paths << os.join_path(*directory, name)
		}
	}
	provider.process_updates(paths)
}

fn (mut provider SnippetProvider) process_updates(paths []string) {
	for path in paths {
		// Don't process dirs.
		if !os.is_file(path) { continue }
		contents := os.read_file(path) or { continue }
		if path in provider.files && provider.files[path].contents == contents { continue }
		items := snippetregistry.file_to_snippets(&path, &contents) or { continue }
		provider.files[path] = SourceFile{
			kind: snippetregistry.file_kind(&path)
			contents: contents
			items: items
		}
	}
}

// Drive from the application's monotonic timer. Each provider throttles its own
// scans, so several projects can refresh the shared watcher in the same tick.
fn (mut provider SnippetProvider) poll(now_ms u64) {
	if now_ms >= provider.last_scan_ms && now_ms - provider.last_scan_ms < watch_interval_ms {
		return
	}
	provider.last_scan_ms = now_ms
	// Entry could have been removed, in which case we should no longer show completions for it.
	for path in provider.files.keys() {
		if !os.exists(path) { provider.files.delete(path) }
	}
	for i in 0 .. provider.directories.len {
		path := provider.directories[i].clone()
		provider.initial_scan(&path)
	}
}

pub fn (mut provider SnippetProvider) refresh(mut app App, now_ms u64) {
	app.user.poll(now_ms)
	provider.poll(now_ms)
}

fn (provider &SnippetProvider) append_files(language &string, mut result []arc.Arc[snippetregistry.Snippet]) {
	mut paths := provider.files.keys()
	paths.sort()
	for path in paths {
		if provider.files[path].kind != *language { continue }
		for i in 0 .. provider.files[path].items.len {
			result << provider.files[path].items[i].clone()
		}
	}
}

fn (provider &SnippetProvider) lookup_snippets(language &string, app &App, mut result []arc.Arc[snippetregistry.Snippet]) {
	provider.append_files(language, mut result)
	app.user.append_files(language, mut result)
	if registry := snippetregistry.try_global(&app.extensions) {
		result << registry.get_snippets(language)
	}
}

pub fn (provider &SnippetProvider) snippets_for(language &string, app &App) []arc.Arc[snippetregistry.Snippet] {
	mut result := []arc.Arc[snippetregistry.Snippet]{}
	provider.lookup_snippets(language, app, mut result)
	if language.len > 0 {
		// Look up global snippets as well.
		all := ''
		provider.lookup_snippets(&all, app, mut result)
	}
	return result
}
