// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/snippet_provider/src/registry.rs.
module snippetregistry

import modules.settings.settingsjson
import modules.language.snippetcore
import sync
import sync.arc

pub struct Snippet {
pub:
	name string
	prefix []string
	body string
	description ?string
}

struct FileSnippets {
	path string
	kind string
	items []arc.Arc[Snippet]
}

struct RegistryState implements Drop {
mut:
	mutex sync.RwMutex
	files []FileSnippets
}

@[markused]
fn (mut state RegistryState) drop() {
	state.mutex.destroy()
	drop_owned(state.files)
}

pub struct SnippetRegistry implements Owned, IClone {
	state arc.Arc[RegistryState]
}

pub fn (registry &SnippetRegistry) clone() SnippetRegistry {
	return SnippetRegistry{state: registry.state.clone()}
}

pub fn new_registry() SnippetRegistry {
	registry := SnippetRegistry{state: arc.new(RegistryState{})}
	// Initialize the native lock at its final address inside the Arc.
	mut state := unsafe { registry.state.get() }
	state.mutex.init()
	return registry
}

// Embed one slot in each application. Reinitializing it leaves prior handles valid.
pub struct App {
mut:
	registry ?SnippetRegistry
}

pub fn init_global(mut app App) {
	app.registry = new_registry()
}

pub fn try_global(app &App) ?SnippetRegistry {
	if registry := app.registry {
		return registry.clone()
	}
	return none
}

pub fn global(app &App) SnippetRegistry {
	return try_global(app) or { panic('SnippetRegistry is not initialized') }
}

// An empty key denotes the global snippets file.
pub fn file_kind(path &string) string {
	name := path.all_after_last('/')
	if name in ['.', '..'] { return '' }
	dot := name.last_index('.') or { name.len }
	stem := if dot == 0 { name.clone() } else { name[..dot].clone() }
	return if stem == 'snippets' { '' } else { stem }
}

fn strings_for(value &settingsjson.JsonValue) ![]string {
	if value.kind == .string_value { return [value.text.clone()] }
	if value.kind != .array_value { return error('expected a string or list of strings') }
	mut parts := []string{}
	for i in 0 .. value.children.len {
		if value.children[i].kind != .string_value { return error('expected a string in snippet list') }
		parts << value.children[i].text.clone()
	}
	return parts
}

fn decode_snippet(name &string, value &settingsjson.JsonValue) !Snippet {
	if value.kind != .object_value { return error('expected a snippet object') }
	for key in value.duplicate_keys {
		if key in ['body', 'description', 'prefix'] { return error('duplicate field ${key}') }
	}
	body := value.keys.index('body')
	if body < 0 { return error('missing snippet body') }
	prefix := value.keys.index('prefix')
	description := value.keys.index('description')
	mut detail := ?string(none)
	if description >= 0 && value.children[description].kind != .null_value {
		detail = strings_for(&value.children[description])!.join('\n')
	}
	return Snippet{
		name: name.clone()
		body: strings_for(&value.children[body])!.join('\n')
		prefix: if prefix < 0 || value.children[prefix].kind == .null_value {
			[name.clone()]
		} else {
			strings_for(&value.children[prefix])!
		}
		description: detail
	}
}

pub fn file_to_snippets(file_path &string, contents &string) ![]arc.Arc[Snippet] {
	document := settingsjson.parse_json_with_comments(contents)!
	if document.kind != .object_value { return error('expected a snippet file object') }
	mut items := []arc.Arc[Snippet]{}
	for i, name in document.keys {
		snippet := decode_snippet(&name, &document.children[i])!
		snippetcore.parse(&snippet.body) or {
			eprintln("Invalid snippet '${name}' in ${*file_path}: ${err.msg()}")
			continue
		}
		items << arc.new(snippet)
	}
	return items
}

pub fn (registry &SnippetRegistry) register_snippets(file_path &string, contents &string) ! {
	items := file_to_snippets(file_path, contents)!
	// Publish a whole file at once, preserving the order of extension registrations.
	file := FileSnippets{path: file_path.clone(), kind: file_kind(file_path), items: items}
	mut state := unsafe { registry.state.get() }
	state.mutex.lock()
	defer { state.mutex.unlock() }
	for i in 0 .. state.files.len {
		if state.files[i].path == *file_path {
			state.files[i] = file
			return
		}
	}
	state.files << file
}

pub fn (registry &SnippetRegistry) get_snippets(kind &string) []arc.Arc[Snippet] {
	mut state := unsafe { registry.state.get() }
	state.mutex.rlock()
	defer { state.mutex.runlock() }
	mut result := []arc.Arc[Snippet]{}
	for i in 0 .. state.files.len {
		if state.files[i].kind == *kind {
			for j in 0 .. state.files[i].items.len {
				result << state.files[i].items[j].clone()
			}
		}
	}
	return result
}
