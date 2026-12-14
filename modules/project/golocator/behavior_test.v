// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module golocator

import json2
import modules.tasks.taskcore

fn launch(task &taskcore.TaskTemplate) !DelveLaunchRequest {
	label := 'resolved Go task'
	adapter := 'Delve'
	scenario := GoLocator{}.create_scenario(task, &label, &adapter) or { return error('no scenario') }
	assert scenario.label == label && scenario.adapter == adapter
	assert scenario.build == none && scenario.tcp_connection == none
	assert scenario.config_json.contains('"buildFlags"')
	assert scenario.config_json.contains('"cwd"') == (task.cwd != none)
	request := json2.decode[DelveLaunchRequest](scenario.config_json)!
	assert request.request == 'launch'
	return request
}

fn test_selection() {
	locator := GoLocator{}
	assert locator.name() == 'go-debug-locator'
	label := 'task'
	adapter := 'Delve'
	for task in [taskcore.TaskTemplate{command: 'go'},
		taskcore.TaskTemplate{command: 'go', args: ['build']},
		taskcore.TaskTemplate{command: 'other', args: ['test']}] {
		assert locator.create_scenario(&task, &label, &adapter) == none
	}
}

fn test_run_package_boundary_and_environment() {
	task := taskcore.TaskTemplate{
		command: 'go'
		args: ['run', '-race', '--tags', 'debug', '-unknown', '-ldflags=-s', './cmd', '-tags', 'arg']
		cwd: '/tmp/go project'
		env: {'GOFLAGS': '-mod=vendor'}
	}
	req := launch(&task)!
	assert req.mode == 'debug' && req.program == './cmd'
	assert req.build_flags == ['-race', '--tags', 'debug', '-unknown', '-ldflags=-s']
	assert req.args == ['-tags', 'arg']
	assert req.cwd? == '/tmp/go project' && req.env['GOFLAGS'] == '-mod=vendor'
	assert task.args[0] == 'run' && task.args.len == 9
}

fn test_test_flags_and_regexes() {
	task := taskcore.TaskTemplate{
		command: 'go'
		args: ['test', '-tags', '-tag', '-run', r'\^Parent\$/\^Child\$', './pkg',
			'-bench', r'\^Bench\$', '-json', '-race', '-ignored', '--test.custom', '-count=2',
			'-coverpkg=./...', 'extra', '-args', '-race', r'\^Tail\$']
	}
	req := launch(&task)!
	assert req.mode == 'test' && req.program == './pkg'
	assert req.build_flags == ['-tags', '-tag', '-race', '-coverpkg=./...']
	assert req.args == ['-test.run', '^Parent$/^Child$', '-test.bench', '^Bench$', '-test.json',
		'--test.custom', '-test.count=2', 'extra', '-race', '^Tail$', '-test.v']
}

fn test_defaults_and_verbosity() {
	for action in ['run', 'test'] {
		task := taskcore.TaskTemplate{command: 'go', args: [action.clone()]}
		req := launch(&task)!
		assert req.program == '.' && req.build_flags.len == 0 && req.cwd == none
		assert req.args.len == if action == 'test' { 1 } else { 0 }
	}
	for verbose in ['-v', '-test.v'] {
		task := taskcore.TaskTemplate{command: 'go', args: ['test', verbose, '-test.run', 'plain']}
		req := launch(&task)!
		assert req.args == ['-test.v', '-test.run', 'plain']
	}
	task := taskcore.TaskTemplate{command: 'go', args: ['test', '-v=false', '-args', './pkg']}
	req := launch(&task)!
	assert req.program == '.' && req.args == ['-test.v=false', './pkg', '-test.v']
}

fn test_regex_boundaries_and_missing_values() {
	task := taskcore.TaskTemplate{
		command: 'go'
		args: ['test', '-run', r'\^Parent/Child\$', '-skip', r'\^Partial', '-tags=tools',
			'./pkg', r'\^literal\$', '-timeout']
	}
	req := launch(&task)!
	assert req.program == './pkg'
	assert req.build_flags == ['-tags=tools']
	assert req.args == ['-test.run', '^Parent/Child$', '-test.skip', r'\^Partial',
		r'\^literal\$', '-test.timeout', '-test.v']
}
