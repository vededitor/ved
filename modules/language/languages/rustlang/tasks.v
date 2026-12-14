// SPDX-License-Identifier: GPL-3.0-or-later
module rustlang

pub const rust_package = 'RUST_PACKAGE'
// The bin name corresponding to the current file in Cargo.toml.
pub const rust_bin_name = 'RUST_BIN_NAME'
// The bin kind (bin/example) corresponding to the current file in Cargo.toml.
pub const rust_bin_kind = 'RUST_BIN_KIND'
// The flag to list required features for executing a bin, if any.
pub const rust_bin_required_features_flag = 'RUST_BIN_REQUIRED_FEATURES_FLAG'
// The list of required features for executing a bin, if any.
pub const rust_bin_required_features = 'RUST_BIN_REQUIRED_FEATURES'
pub const rust_test_fragment = 'RUST_TEST_FRAGMENT'
pub const rust_doc_test_name = 'RUST_DOC_TEST_NAME'
pub const rust_test_name = 'RUST_TEST_NAME'
pub const rust_manifest_dirname = 'RUST_MANIFEST_DIRNAME'

// Path operations use the host's native Rust Path/RelPath semantics. In
// particular, a Windows drive/UNC/verbatim root has no parent; it must not
// become a relative path and continue traversal in the application's cwd.
fn parent_path(host &Host, path &string, relative bool) ?string {
	reply := call(host, &Request{ op: .path_parent, path: path.clone(), relative_path: relative }) or { return none }
	if !reply.present { return none }
	return reply.text.clone()
}

fn path_join(host &Host, path &string, child string, relative bool) !string {
	reply := call(host, &Request{ op: .path_join, path: path.clone(), text: child, relative_path: relative })!
	return reply.text.clone()
}

fn relative_components(host &Host, path &string, ancestor &string) ?int {
	reply := call(host, &Request{ op: .path_strip_prefix, path: path.clone(), text: ancestor.clone() }) or { return none }
	if !reply.present { return none }
	return reply.component_count
}

fn path_equal(host &Host, left &string, right &string) bool {
	reply := call(host, &Request{ op: .path_equal, path: left.clone(), text: right.clone() }) or { return false }
	return reply.success
}

pub fn manifest_name() string { return 'Cargo.toml' }

pub fn manifest_search(host &Host, path &string, depth int) ?string {
	mut current := path.clone()
	mut outermost := Text{}
	for _ in 0 .. depth {
		candidate := path_join(host, &current, 'Cargo.toml', true) or { return none }
		reply := call(host, &Request{ op: .manifest_exists, path: candidate }) or { return none }
		if reply.present { outermost = Text{ present: true, value: current.clone() } }
		current = parent_path(host, &current, true) or { break }
	}
	if outermost.present { return outermost.value.clone() }
	return none
}

pub fn target_kind_from_string(value &string) ?TargetKind {
	return match *value {
		'bin' { TargetKind.bin }
		'example' { TargetKind.example }
		else { return none }
	}
}

pub fn target_kind_string(kind TargetKind) string {
	return match kind {
		.bin { 'bin' }
		.example { 'example' }
	}
}

pub fn target_info_from_metadata(host &Host, metadata CargoMetadata, abs_path &string) ?TargetMatch {
	mut manifest := Text{}
	mut current_length := 0
	for package in metadata.packages {
		directory := parent_path(host, &package.manifest_path, false) or { continue }
		length := relative_components(host, abs_path, &directory) or { continue }
		// Pick the most specific manifest path.
		// Preserve the source's greater-than comparison (the comment and comparison disagree).
		if !manifest.present || length > current_length {
			manifest = Text{ present: true, value: directory.clone() }
			current_length = length
		}
		for target in package.targets {
			mut kind := TargetKind.bin
			mut found := false
			for item in target.kind {
				if parsed := target_kind_from_string(&item) {
					kind = parsed
					found = true
					break
				}
			}
			if !found { continue }
			if path_equal(host, &target.src_path, abs_path) {
				if package_name := package_name_from_pkgid(&package.id) {
					return TargetMatch{
						has_target:   true
						target:       TargetInfo{
							package_name:      package_name.clone()
							target_name:       target.name.clone()
							target_kind:       kind
							required_features: target.required_features.clone()
						}
						manifest_dir: manifest.value.clone()
					}
				}
				return TargetMatch{ manifest_dir: manifest.value.clone() }
			}
		}
	}
	if manifest.present { return TargetMatch{ manifest_dir: manifest.value.clone() } }
	return none
}

pub fn has_cargo_manifest(host &Host, directory &string) !bool {
	resolved := call(host, &Request{ op: .canonicalize, path: directory.clone() })!
	mut current := resolved.text.clone()
	for {
		candidate := path_join(host, &current, 'Cargo.toml', false)!
		reply := call(host, &Request{ op: .metadata, path: candidate })!
		if reply.metadata_status == .found { return true }
		parent := call(host, &Request{ op: .path_parent, path: current.clone() })!
		if !parent.present { break }
		current = parent.text.clone()
	}
	return false
}

pub fn target_info_from_abs_path(host &Host, abs_path &string, env &map[string]string, has_env bool) !TargetResult {
	directory := parent_path(host, abs_path, false) or { return error('failed to get parent directory') }
	if !has_cargo_manifest(host, &directory)! { return TargetResult{} }
	output := call(host, &Request{
		op:      .exec
		path:    'cargo'
		text:    directory.clone()
		args:    ['metadata', '--no-deps', '--format-version', '1']
		has_env: has_env
		env:     env.clone()
	})!
	if !output.success { return error('Cargo metadata failed\n ${output.stderr}') }
	raw := json_parse(&output.text)!
	metadata := parse_cargo_metadata(&raw)!
	value := target_info_from_metadata(host, metadata, abs_path) or { return TargetResult{} }
	return TargetResult{ present: true, value: value }
}

pub fn human_readable_package_name(host &Host, directory &string, env &map[string]string, has_env bool) ?string {
	output := call(host, &Request{
		op:      .exec
		path:    'cargo'
		text:    directory.clone()
		args:    ['pkgid']
		has_env: has_env
		env:     env.clone()
	}) or {
		native_log(host, 'error', 'cargo pkgid failed: ${err}')
		return none
	}
	// cargo pkgid's status is intentionally not inspected in the original.
	name := package_name_from_pkgid(&output.text)?
	return name.clone()
}

fn trimmed_range(value &string) Range {
	mut start := 0
	mut end := value.len
	runes := value.runes()
	for r in runes {
		if !rust_whitespace(r) { break }
		start += r.str().len
	}
	for i := runes.len - 1; i >= 0; i-- {
		if !rust_whitespace(runes[i]) { break }
		end -= runes[i].str().len
	}
	return Range{start, if end < start { start } else { end }}
}

fn split_off_suffix['a](input &'a string, suffix_start string) &'a string {
	end := input.last_index(suffix_start) or { input.len }
	return &(*input)[..end]
}

// Only the package name is needed for local cargo check -p tasks.
// cargo pkgid zed may return path+file:///.../crates/zed#0.131.0.
// A custom name may be path+file:///.../custom-package#my-custom-package@0.1.0.
// Extract according to https://doc.rust-lang.org/cargo/reference/pkgid-spec.html#specification-grammar.
// Rust returns a borrowed substring. Return independent owning storage in V:
// the current compiler does not retain returned string-slice loans at callers.
pub fn package_name_from_pkgid(pkgid &string) ?string {
	bounds := trimmed_range(pkgid)
	view := &(*pkgid)[bounds.start..bounds.end]
	hash := view.last_index('#')?
	suffix := &(*pkgid)[bounds.start + hash + 1..bounds.end]
	if at := suffix.last_index('@') {
		return (*pkgid)[bounds.start + hash + 1..bounds.start + hash + 1 + at].clone()
	}
	prefix := &(*pkgid)[bounds.start..bounds.start + hash]
	host_path := split_off_suffix(prefix, '?')
	slash := host_path.last_index('/')?
	return (*pkgid)[bounds.start + slash + 1..bounds.start + host_path.len].clone()
}

// Keep the owned parent in a function scope: current V's ownership codegen
// duplicates cleanup when this body returns from a nested conditional scope.
fn module_test_fragment(host &Host, path &string) string {
	parent := parent_path(host, path, false) or { return '--' }
	filename := call(host, &Request{ op: .path_file_name, path: parent.clone() }) or { return '--' }
	if !filename.present { return '--' }
	return filename.text.clone()
}

pub fn test_fragment(host &Host, variables &map[string]string, path &string, stem &string) string {
	if *stem == 'lib' {
		// This runs the entire library's tests, rather than only top-level mod tests.
		// The source has no means to filter only that module.
		return '--lib'
	}
	if *stem == 'mod' { return module_test_fragment(host, path) }
	if *stem == 'main' {
		if rust_bin_name in variables && rust_bin_kind in variables {
			return '--' + variables[rust_bin_kind] + '=' + variables[rust_bin_name]
		}
		return '--'
	}
	return stem.clone()
}

pub fn build_context(host &Host, input &map[string]string, local_abs_path &Text, project_env &map[string]string, has_env bool) !map[string]string {
	mut variables := map[string]string{}
	if local_abs_path.present && 'STEM' in input {
		stem := input['STEM'].clone()
		// This intentionally precedes target metadata, matching the source.
		variables[rust_test_fragment] = test_fragment(host, &variables, &local_abs_path.value, &stem)
	}
	if '_test_name' in input { variables[rust_test_name] = input['_test_name'].clone() }
	if '_doc_test_name' in input { variables[rust_doc_test_name] = input['_doc_test_name'].clone() }
	if local_abs_path.present {
		if directory := parent_path(host, &local_abs_path.value, false) {
			if package := human_readable_package_name(host, &directory, project_env, has_env) {
				variables[rust_package] = package.clone()
			}
		}
		result := target_info_from_abs_path(host, &local_abs_path.value, project_env, has_env)!
		if result.present {
			target_match := result.value.clone()
			if target_match.has_target {
				variables[rust_package] = target_match.target.package_name.clone()
				variables[rust_bin_name] = target_match.target.target_name.clone()
				variables[rust_bin_kind] = target_kind_string(target_match.target.target_kind)
				variables[rust_bin_required_features_flag] = if target_match.target.required_features.len == 0 {
					''
				} else {
					'--features'
				}
				variables[rust_bin_required_features] = target_match.target.required_features.join(',')
			}
			variables[rust_manifest_dirname] = target_match.manifest_dir.clone()
		}
	}
	return variables
}

fn template_value(name string) string { return '\$ZED_CUSTOM_' + name }

pub fn associated_tasks(settings &map[string]string) []TaskTemplate {
	package := template_value(rust_package)
	test_name := template_value(rust_test_name)
	doc_test := template_value(rust_doc_test_name)
	fragment := template_value(rust_test_fragment)
	bin_kind := template_value(rust_bin_kind)
	bin_name := template_value(rust_bin_name)
	features_flag := template_value(rust_bin_required_features_flag)
	features := template_value(rust_bin_required_features)
	dir := template_value(rust_manifest_dirname)
	mut run_args := ['run']
	if 'RUST_DEFAULT_PACKAGE_RUN' in settings {
		run_args << '-p'
		run_args << settings['RUST_DEFAULT_PACKAGE_RUN'].clone()
	}
	mut tasks := [
		TaskTemplate{ label: 'Check (package: ${package})', args: ['check', '-p', package.clone()], cwd: '\$ZED_DIRNAME' },
		TaskTemplate{
			label: 'Check all targets (workspace)'
			args:  ['check', '--workspace', '--all-targets']
			cwd:   '\$ZED_DIRNAME'
		},
		TaskTemplate{
			label: "Test '${test_name}' (package: ${package})"
			args:  ['test', '-p', package.clone(), '--', '--nocapture', '--include-ignored',
				test_name.clone()]
			tags:  ['rust-test']
			cwd:   dir.clone()
		},
		TaskTemplate{
			label: "Doc test '${doc_test}' (package: ${package})"
			args:  ['test', '--doc', '-p', package.clone(), '--', '--nocapture', '--include-ignored',
				doc_test.clone()]
			tags:  ['rust-doc-test']
			cwd:   dir.clone()
		},
		TaskTemplate{
			label: "Test mod '\$ZED_STEM' (package: ${package})"
			args:  ['test', '-p', package.clone(), '--', fragment.clone()]
			tags:  ['rust-mod-test']
			cwd:   dir.clone()
		},
		TaskTemplate{
			label: 'Run ${bin_kind} ${bin_name} (package: ${package})'
			args:  ['run', '-p', package.clone(), '--' + bin_kind, bin_name.clone(),
				features_flag.clone(), features.clone()]
			tags:  ['rust-main']
			cwd:   dir.clone()
		},
		TaskTemplate{ label: 'Test (package: ${package})', args: ['test', '-p', package.clone()], cwd: dir.clone() },
		TaskTemplate{ label: 'Run', args: run_args, cwd: dir.clone() },
		TaskTemplate{ label: 'Clean', args: ['clean'], cwd: dir.clone() },
	]
	if 'RUST_TARGET_DIR' in settings {
		for mut task in tasks {
			mut args := [task.args[0].clone(), '--target-dir', settings['RUST_TARGET_DIR'].clone()]
			for arg in task.args[1..] { args << arg.clone() }
			task.args = args
		}
	}
	return tasks
}

pub fn lsp_task_source() string { return server_name }
