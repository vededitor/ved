// SPDX-License-Identifier: GPL-3.0-or-later
module pythonlang

pub const python_test_target = 'PYTHON_TEST_TARGET'
pub const python_active_toolchain = 'PYTHON_ACTIVE_ZED_TOOLCHAIN'
pub const python_module_name = 'PYTHON_MODULE_NAME'

pub fn test_runner_from_str(value &string) !TestRunner {
	return match *value {
		'unittest' { TestRunner.unittest }
		'pytest' { TestRunner.pytest }
		else { return error('unknown Python test runner') }
	}
}

pub fn selected_test_runner(host &Host, location &ContextLocation) !TestRunner {
	reply := call(host, &Request{ op: .task_settings, worktree_id: location.worktree_id, path: location.relative_path.clone(), text: 'Python' })!
	if 'TEST_RUNNER' !in reply.env { return .pytest }
	selected := reply.env['TEST_RUNNER'].clone()
	return test_runner_from_str(&selected) or { TestRunner.pytest }
}

pub fn python_module_name_from_relative_path(relative_path &string, host &Host) !Text {
	// RelPath validation and local platform separators belong to util::rel_path.
	reply := call(host, &Request{ op: .relative_path, path: relative_path.clone() })!
	if !reply.present { return Text{} }
	dots := reply.text.replace('/', '.')
	name := if dots.ends_with('.py') { dots[..dots.len - 3] } else { dots.clone() }
	return Text{ present: true, value: name.clone() }
}

pub fn build_unittest_target(variables &map[string]string, host &Host) !Text {
	if 'RELATIVE_FILE' !in variables { return Text{} }
	relative := variables['RELATIVE_FILE'].clone()
	module_name := python_module_name_from_relative_path(&relative, host)!
	if !module_name.present { return Text{} }
	has_class := '_unittest_class_name' in variables
	has_method := '_unittest_method_name' in variables
	if !has_class && has_method { return Text{} } // A TestCase class is the testing unit.
	mut target := module_name.value.clone()
	if has_class { target += '.' + variables['_unittest_class_name'] }
	if has_method { target += '.' + variables['_unittest_method_name'] }
	return Text{ present: true, value: target.clone() }
}

pub fn build_pytest_target(variables &map[string]string) Text {
	if 'RELATIVE_FILE' !in variables { return Text{} }
	relative := variables['RELATIVE_FILE'].clone()
	mut target := relative.clone()
	if '_pytest_class_name' in variables { target += '::' + variables['_pytest_class_name'] }
	if '_pytest_method_name' in variables { target += '::' + variables['_pytest_method_name'] }
	return Text{ present: true, value: target.clone() }
}

pub fn build_module_target(variables &map[string]string, host &Host) !string {
	if 'RELATIVE_FILE' !in variables { return '' }
	relative := variables['RELATIVE_FILE'].clone()
	module_name := python_module_name_from_relative_path(&relative, host)!
	return if module_name.present { module_name.value.clone() } else { '' }
}

pub fn build_context(variables &map[string]string, location &ContextLocation, host &Host) !map[string]string {
	runner := selected_test_runner(host, location)!
	test := if runner == .unittest {
		build_unittest_target(variables, host)!
	} else {
		build_pytest_target(variables)
	}
	module_name := build_module_target(variables, host)!
	mut active := 'python3'
	if location.has_file {
		parent := path_parent(host, location.relative_path.clone())!
		reply := call(host, &Request{ op: .active_toolchain, worktree_id: location.worktree_id, path: parent.value.clone(), text: 'Python' })!
		if reply.toolchain.present { active = reply.toolchain.path.clone() }
	}
	mut output := map[string]string{}
	if test.present { output[python_test_target] = test.value.clone() }
	output[python_module_name] = module_name.clone()
	output[python_active_toolchain] = active.clone()
	return output
}

fn task_template(label string, arguments []string, tags []string) TaskTemplate {
	return TaskTemplate{ label: label.clone(), command: '\$ZED_CUSTOM_PYTHON_ACTIVE_ZED_TOOLCHAIN', args: arguments.clone(), cwd: '\$ZED_WORKTREE_ROOT', tags: tags.clone() }
}

pub fn associated_tasks(runner TestRunner) []TaskTemplate {
	mut tasks := []TaskTemplate{}
	// Execute a selection, an entire file, then a file as a module.
	tasks << task_template('execute selection', ['-c', '"\$ZED_SELECTED_TEXT"'], [])
	tasks << task_template("run '\$ZED_FILE'", ['"\$ZED_FILE"'], [])
	tasks << task_template("run module '\$ZED_FILE'", ['-m', '\$ZED_CUSTOM_PYTHON_MODULE_NAME'], ['python-module-main-method'])
	name := if runner == .unittest { 'unittest' } else { 'pytest' }
	tasks << task_template(name + " '\$ZED_FILE'", ['-m', name.clone(), '"\$ZED_FILE"'], [])
	tasks << task_template(name + ' \$ZED_CUSTOM_PYTHON_TEST_TARGET', ['-m', name.clone(),
		'"\$ZED_CUSTOM_PYTHON_TEST_TARGET"'], ['python-' + name + '-class',
		'python-' + name + '-method'])
	return tasks
}

pub fn manifest_name() string { return 'pyproject.toml' }

pub fn manifest_search(path string, depth int, host &Host) !Text {
	mut candidate := path.clone()
	mut inner := Text{}
	mut outer := Text{}
	for _ in 0 .. depth {
		pyproject := path_join(host, candidate.clone(), 'pyproject.toml')!
		if path_exists(host, pyproject.clone(), true, false)! {
			if !inner.present { inner = Text{ present: true, value: candidate.clone() } }
			for lockfile in ['uv.lock', 'poetry.lock', 'pdm.lock', 'Pipfile.lock'] {
				lock_path := path_join(host, candidate.clone(), lockfile.clone())!
				if path_exists(host, lock_path.clone(), true, false)! {
					outer = Text{ present: true, value: candidate.clone() }
					break
				}
			}
		}
		parent := path_parent(host, candidate.clone())!
		if !parent.present { break }
		candidate = parent.value.clone()
	}
	return if outer.present { outer.clone() } else { inner.clone() }
}

pub fn example_summary() string {
	mut items := [Completion{ label: 'answer=', has_kind: true, kind: .variable },
		Completion{ label: '__init__', has_kind: true, kind: .method }]
	process_pyright_completions(mut items)
	return 'pythonlang: ' + items[0].sort_text.value + '; ' + associated_tasks(.pytest).len.str() + ' task templates'
}
