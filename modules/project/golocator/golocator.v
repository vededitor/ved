// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/project/src/debugger/locators/go.rs.
module golocator

import json2
import modules.tasks.taskcore
import modules.tasks.taskdebugformat

pub struct GoLocator {}

pub struct DelveLaunchRequest implements Owned {
pub:
	request string = 'launch'
	mode string
	program string
	cwd ?string
	args []string
	build_flags []string @[json: 'buildFlags']
	env map[string]string
}

// A recognized flag returns whether it consumes the following token.
fn is_debug_flag(arg &string) ?bool {
	part := arg.trim_string_left('test.').all_before('=')
	return match part {
		'benchmem', 'failfast', 'fullpath', 'fuzzworker', 'json', 'short', 'v',
		'paniconexit0' { false }
		'bench', 'benchtime', 'blockprofile', 'blockprofilerate', 'count', 'coverprofile',
		'cpu', 'cpuprofile', 'fuzz', 'fuzzcachedir', 'fuzzminimizetime', 'fuzztime',
		'gocoverdir', 'list', 'memprofile', 'memprofilerate', 'mutexprofile',
		'mutexprofilefraction', 'outputdir', 'parallel', 'run', 'shuffle', 'skip',
		'testlogfile', 'timeout', 'trace' { !arg.contains('=') }
		else {
			if !arg.starts_with('test.') { return none }
			false
		}
	}
}

fn is_build_flag(arg &string) ?bool {
	return match arg.all_before('=') {
		'a', 'n', 'race', 'msan', 'asan', 'cover', 'work', 'x', 'v', 'buildvcs',
		'json', 'linkshared', 'modcacherw', 'trimpath' { false }
		'p', 'covermode', 'coverpkg', 'asmflags', 'buildmode', 'compiler', 'gccgoflags',
		'gcflags', 'installsuffix', 'ldflags', 'mod', 'modfile', 'overlay', 'pgo',
		'pkgdir', 'tags', 'toolexec' { !arg.contains('=') }
		else { return none }
	}
}

fn anchored(arg &string) bool {
	return arg.starts_with(r'\^') && arg.ends_with(r'\$')
}

fn delve_argument(arg &string) string {
	if !anchored(arg) { return arg.clone() }
	if index := arg.index('/') {
		left := arg[..index]
		right := arg[index + 1..]
		if anchored(&left) && anchored(&right) {
			return left[1..left.len - 2] + '$/' + right[1..right.len - 2] + '$'
		}
	}
	return arg[1..arg.len - 2] + '$'
}

enum Destination {
	automatic
	build_value
	test_value
	test_tail
}

pub fn (locator GoLocator) name() string { return 'go-debug-locator' }

pub fn (locator GoLocator) create_scenario(task &taskcore.TaskTemplate, resolved_label &string,
	adapter &string) ?taskdebugformat.DebugScenario {
	if task.command != 'go' || task.args.len == 0 || task.args[0] !in ['run', 'test'] {
		return none
	}
	testing := task.args[0] == 'test'
	mut program := '.'.to_owned()
	mut args := []string{}
	mut flags := []string{}
	mut seen_pkg := false
	mut verbose := false
	mut next := Destination.automatic
	for i in 1 .. task.args.len {
		arg := task.args[i].clone()
		if !testing && seen_pkg {
			args << arg
		} else if next in [.test_tail, .test_value] {
			args << delve_argument(&arg)
			if next == .test_value { next = .automatic }
		} else if next == .build_value {
			flags << arg
			next = .automatic
		} else if arg.starts_with('-') {
			flag := arg.trim_left('-')
			if !testing {
				if is_build_flag(&flag) or { false } { next = .build_value }
				flags << arg
			} else if flag == 'args' {
				next = .test_tail
			} else if takes_value := is_debug_flag(&flag) {
				if flag in ['v', 'test.v'] { verbose = true }
				if flag.starts_with('test.') {
					args << arg
				} else {
					args << '-test.${flag}'
				}
				if takes_value { next = .test_value }
			} else if takes_value := is_build_flag(&flag) {
				flags << arg
				if takes_value { next = .build_value }
			}
		} else if !seen_pkg {
			program = arg
			seen_pkg = true
		} else {
			args << arg
		}
	}
	if testing && !verbose { args << '-test.v'.to_owned() }
	request := DelveLaunchRequest{
		mode: if testing { 'test' } else { 'debug' }
		program: program
		cwd: if path := task.cwd { ?string(path.clone()) } else { none }
		args: args
		build_flags: flags
		env: task.env.clone()
	}
	return taskdebugformat.DebugScenario{
		label: resolved_label.clone()
		adapter: adapter.clone()
		config_json: json2.encode(request)
	}
}

// Delve builds directly from the launch configuration, with no locator build step.
pub fn (locator GoLocator) run(_ taskcore.SpawnInTerminal) !taskdebugformat.DebugRequest {
	panic('GoLocator.run is unreachable')
}
