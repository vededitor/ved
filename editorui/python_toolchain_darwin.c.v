// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import os

// Zed's status bar shows the active Python toolchain beside the language
// of a Python file (ActiveToolchain). Zed's PythonToolchainProvider asks
// pet for the environments and takes the first after sorting virtual
// environments in the project first, then by kind (uv, Poetry, Pipenv,
// virtualenvwrapper, venv, virtualenv, pyenv virtualenvs, pixi, Conda,
// pyenv, global paths, Homebrew, then the rest), then by executable path.
// It names one "Python {version} ({name}; {kind})". zed.v finds the
// project's virtual environments from their pyvenv.cfg, pyenv's versions,
// Homebrew's interpreters and the Command Line Tools' without running
// them.
struct PythonToolchain {
	priority   int
	executable string
	label      string
}

// The kinds in Zed's ENV_PRIORITY_LIST that zed.v detects.
const python_priority_uv = 1
const python_priority_venv = 5
const python_priority_virtualenv = 6
const python_priority_pyenv = 10
const python_priority_homebrew = 12
const python_priority_other = 13

fn (mut editor Editor) zed_status_toolchain() string {
	if zed_language_name(&editor.document().path) != 'Python' { return ''.to_owned() }
	root := if editor.project.tree.root.len > 0 { editor.project.tree.root.clone() } else { os.dir(editor.document().path) }
	defer { drop_owned(root) }
	if label := editor.python_toolchains[root] { return label.clone() }
	label := detect_python_toolchain(&root)
	editor.python_toolchains[root.clone()] = label.clone()
	return label
}

fn detect_python_toolchain(root &string) string {
	mut found := []PythonToolchain{}
	// The project's virtual environments: the root and its folders.
	mut candidates := [root.clone()]
	for name in os.ls(*root) or { []string{} } {
		candidates << os.join_path(*root, name)
	}
	for directory in candidates {
		if toolchain := virtual_environment(&directory) { found << toolchain }
	}
	if found.len == 0 {
		home := os.home_dir()
		for version in os.ls(os.join_path(home, '.pyenv', 'versions')) or { []string{} } {
			executable := os.join_path(home, '.pyenv', 'versions', version, 'bin', 'python')
			if os.exists(executable) {
				found << PythonToolchain{ priority: python_priority_pyenv, executable: executable,
					label: 'Python ${version} (global (Pyenv))' }
			}
		}
		for prefix in ['/opt/homebrew', '/usr/local'] {
			bin := os.join_path(prefix, 'bin')
			for name in os.ls(bin) or { []string{} } {
				if !name.starts_with('python3') || name.contains('-') { continue }
				executable := os.join_path(bin, name)
				target := os.real_path(executable)
				version := homebrew_python_version(&target) or { continue }
				found << PythonToolchain{ priority: python_priority_homebrew, executable: executable,
					label: 'Python ${version} (Homebrew)' }
			}
		}
		command_line_tools := '/Library/Developer/CommandLineTools/Library/Frameworks/Python3.framework/Versions'
		for version in os.ls(command_line_tools) or { []string{} } {
			if version == 'Current' { continue }
			found << PythonToolchain{ priority: python_priority_other, executable: '/usr/bin/python3',
				label: 'Python ${version} (global (Command Line Tools for Xcode))' }
		}
	}
	if found.len == 0 { return ''.to_owned() }
	found.sort_with_compare(compare_python_toolchains)
	return found[0].label.clone()
}

fn compare_python_toolchains(a &PythonToolchain, b &PythonToolchain) int {
	if a.priority != b.priority { return if a.priority < b.priority { -1 } else { 1 } }
	return if a.executable < b.executable { -1 } else if a.executable > b.executable { 1 } else { 0 }
}

// virtual_environment reads a folder's pyvenv.cfg: uv and virtualenv mark
// their own, and the version is `version_info` or `version`.
fn virtual_environment(directory &string) ?PythonToolchain {
	config := os.read_file(os.join_path(*directory, 'pyvenv.cfg')) or { return none }
	mut kind := 'venv'
	mut priority := python_priority_venv
	mut version := ''
	for line in config.split_into_lines() {
		key := line.all_before('=').trim_space().to_lower()
		value := line.all_after('=').trim_space()
		match key {
			'uv' {
				kind = 'uv'
				priority = python_priority_uv
			}
			'virtualenv' {
				if kind != 'uv' {
					kind = 'virtualenv'
					priority = python_priority_virtualenv
				}
			}
			'version_info', 'version' {
				if version.len == 0 || key == 'version_info' { version = value }
			}
			else {}
		}
	}
	name := os.file_name(*directory)
	label := if version.len > 0 { 'Python ${version} (${name}; ${kind})' } else { 'Python (${name}; ${kind})' }
	return PythonToolchain{ priority: priority, executable: os.join_path(*directory, 'bin', 'python'), label: label }
}

// homebrew_python_version reads the version from a Cellar path such as
// .../Cellar/python@3.15/3.15.2/Frameworks/...
fn homebrew_python_version(target &string) ?string {
	marker := '/Cellar/python@'
	at := target.index(marker) or { return none }
	rest := (*target)[at + marker.len..]
	parts := rest.split('/')
	if parts.len < 2 || parts[1].len == 0 { return none }
	// Homebrew's revisions, as in 3.12.1_1, aren't part of the version.
	return parts[1].all_before('_')
}

// status_toolchain is the toolchain the status bar shows, for tests.
pub fn (mut editor Editor) status_toolchain() string { return editor.zed_status_toolchain() }

// python_version_from_cellar exposes the Cellar version parsing, for tests.
pub fn python_version_from_cellar(target string) string {
	return homebrew_python_version(&target) or { '' }
}
