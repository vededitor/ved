// SPDX-License-Identifier: GPL-3.0-or-later
module typescriptlang

import os

pub fn (p &ContextProvider) package_json_data(directory &string) !PackageData {
	path := os.join_path(*directory, 'package.json')
	meta := call(&p.host, &Request{ op: .metadata, path: path.clone() }) or { return error('getting metadata for ${path}: ${err}') }
	if !meta.present { return error('missing FS metadata for ${path}') }
	// Arc keeps the cell alive. The single interior-mutability boundary is guarded
	// by the same mutex for reads and writes, matching Rust Arc<RwLock<HashMap>>.
	mut cache := unsafe { p.cache.get() }
	cache.mutex.lock()
	if existing := cache.values[path] {
		if existing.mtime == meta.mtime {
			data := existing.data.clone()
			cache.mutex.unlock()
			return data
		}
	}
	cache.mutex.unlock()
	loaded := call(&p.host, &Request{ op: .load, path: path.clone() }) or { return error('loading package.json from ${path}: ${err}') }
	data := package_data(&path, &loaded.text) or { return error('parsing package.json from ${path}: ${err}') }
	cache.mutex.lock()
	cache.values[path] = PackageJson{ mtime: meta.mtime, data: data.clone() }
	cache.mutex.unlock()
	return data
}

pub fn (p &ContextProvider) combined_package_json_data(worktree_root &string, relative_path &string) PackageData {
	mut result := PackageData{}
	mut path := relative_path.clone()
	for {
		absolute := os.join_path(*worktree_root, path)
		if data := p.package_json_data(&absolute) { result.merge(data) }
		if path == '' || path == '.' { break }
		parent := os.dir(path.clone())
		path = if parent == '.' { '' } else { parent.clone() }
	}
	return result
}

pub fn detect_package_manager(worktree_root &string, host &Host, data &PackageData) !string {
	if data.package_manager.present { return data.package_manager.value.clone() }
	pnpm := call(host, &Request{ op: .is_file, path: os.join_path(*worktree_root, 'pnpm-lock.yaml') })!
	if pnpm.present { return 'pnpm' }
	yarn := call(host, &Request{ op: .is_file, path: os.join_path(*worktree_root, 'yarn.lock') })!
	return if yarn.present { 'yarn' } else { 'npm' }
}

pub fn (p &ContextProvider) associated_tasks(location &ContextLocation) ?[]TaskTemplate {
	if !location.worktree_root.present || !location.relative_path.present { return none }
	data := p.combined_package_json_data(&location.worktree_root.value, &location.relative_path.value)
	mut tasks := [TaskTemplate{
		label:   'execute selection $ZED_SELECTED_TEXT'
		command: 'node'
		args:    [
			'-e',
			'"$ZED_SELECTED_TEXT"',
		]
	}]
	data.fill_task_templates(mut tasks)
	return tasks
}

pub fn (p &ContextProvider) build_context(current_vars &map[string]string, location &ContextLocation) !map[string]string {
	mut vars := map[string]string{}
	if symbol := current_vars['ZED_SYMBOL'] {
		for key in ['TYPESCRIPT_JEST_TEST_NAME', 'TYPESCRIPT_VITEST_TEST_NAME',
			'TYPESCRIPT_BUN_TEST_NAME'] {
			vars[key] = replace_test_name_parameters(&symbol)
		}
	}
	if location.worktree_root.present && location.relative_path.present {
		data := p.combined_package_json_data(&location.worktree_root.value, &location.relative_path.value)
		vars['TYPESCRIPT_RUNNER'] = detect_package_manager(&location.worktree_root.value, &p.host, &data)!
		for framework, path in data.paths {
			vars['TYPESCRIPT_${framework.to_upper()}_PACKAGE_PATH'] = os.dir(path)
		}
	}
	return vars
}

pub fn replace_test_name_parameters(test_name &string) string {
	mut result := ''
	chars := test_name.runes()
	mut i := 0
	for i < chars.len {
		mut end := i
		if chars[i] == `$` && i + 1 < chars.len {
			if chars[i + 1] == `#` {
				end = i + 2
			} else {
				end = i + 1
				for end < chars.len && ((chars[end] >= `A` && chars[end] <= `Z`) || (chars[end] >= `a` && chars[end] <= `z`) || (chars[end] >= `0` && chars[end] <= `9`) || chars[end] in [
					`_`,
					`.`,
				]) {
					end++
				}
				if end == i + 1 { end = i }
			}
		} else if chars[i] == `%` && i + 1 < chars.len && chars[i + 1] in [`p`, `s`, `d`, `i`,
			`f`, `j`, `o`, `#`, `$`, `%`] {
			end = i + 2
		}
		if end > i {
			result += '(.+?)'
			i = end
			continue
		}
		c := chars[i]
		if c in [`\\`, `.`, `+`, `*`, `?`, `(`, `)`, `|`, `[`, `]`, `{`, `}`, `^`, `$`, `#`, `&`,
			`-`, `~`] {
			result += '\\'
		}
		result += c.str()
		i++
	}
	return result
}
