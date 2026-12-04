// SPDX-License-Identifier: GPL-3.0-or-later
module typescriptlang

import json2

fn fields(raw &string) map[string]string {
	cleaned := jsonc_clean(raw) or { return map[string]string{} }
	parsed := json2.decode[json2.Any](cleaned, strict: true) or { return map[string]string{} }
	mut values := map[string]string{}
	if parsed is map[string]json2.Any {
		for key, val in parsed { values[key] = json2.encode(val) }
	}
	return values
}

fn text_value(raw &string) ?string {
	parsed := json2.decode[json2.Any](*raw, strict: false) or { return none }
	if parsed is string { return parsed.clone() }
	return none
}

fn child(values &map[string]string, key string) map[string]string {
	raw := (values[key] or { 'null' }).clone()
	return fields(&raw)
}

fn manager(raw &string) Text {
	if value := text_value(raw) {
		name := value.all_before('@')
		if name in ['pnpm', 'yarn', 'npm', 'bun'] {
			return Text{ present: true, value: name.clone() }
		}
	}
	return Text{}
}

// Supplemental implementation of the sibling PackageJsonData constructor and
// merge. These data-only operations are kept local until languages integrates.
pub fn package_data(path &string, raw &string) !PackageData {
	cleaned := jsonc_clean(raw)!
	_ = json2.decode[map[string]json2.Any](cleaned, strict: true)!
	values := fields(raw)
	mut result := PackageData{}
	mut engine := ''
	scripts := child(&values, 'scripts')
	mut names := scripts.keys()
	names.sort()
	for name in names { result.scripts << Script{ path: path.clone(), name: name.clone() } }
	for group in ['devDependencies', 'dependencies'] {
		deps := child(&values, group.clone())
		for key in ['jest', 'mocha', 'vitest', 'jasmine', '@types/bun', '@types/node'] {
			if key in deps { result.paths[key.replace('@types/', '')] = path.clone() }
		}
	}
	pm := (values['packageManager'] or { 'null' }).clone()
	result.package_manager = manager(&pm)
	if !result.package_manager.present {
		dev := child(&values, 'devEngines')
		engine = (dev['packageManager'] or { 'null' }).clone()
		result.package_manager = dev_engine_manager(&engine)
	}
	return result
}

fn (mut into PackageData) merge(other PackageData) {
	for key, path in other.paths { if key !in into.paths { into.paths[key] = path.clone() } }
	for entry in other.scripts {
		if !into.scripts.any(it.path == entry.path && it.name == entry.name) {
			into.scripts << entry.clone()
		}
	}
	into.scripts.sort_with_compare(compare_scripts)
	if !into.package_manager.present { into.package_manager = other.package_manager.clone() }
}

fn compare_scripts(a &Script, b &Script) int {
	if a.path < b.path { return -1 }
	if a.path > b.path { return 1 }
	if a.name < b.name { return -1 }
	if a.name > b.name { return 1 }
	return 0
}

fn dev_engine_manager(raw &string) Text {
	parsed := json2.decode[json2.Any](*raw, strict: false) or { return Text{} }
	if parsed is []json2.Any {
		for entry in parsed {
			encoded := json2.encode(entry)
			object := fields(&encoded)
			candidate := (object['name'] or { 'null' }).clone()
			found := manager(&candidate)
			if found.present { return found }
		}
		return Text{}
	}
	object := fields(raw)
	candidate := (object['name'] or { 'null' }).clone()
	return manager(&candidate)
}
