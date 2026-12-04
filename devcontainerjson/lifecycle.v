// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerjson

import json2
import log

pub fn LifecycleScriptInternal.from_args(args []string) LifecycleScriptInternal {
	if args.len == 0 { return LifecycleScriptInternal{} }
	return LifecycleScriptInternal{ command: args[0].clone(), args: args[1..].clone() }
}

pub fn LifecycleScript.from_map(args map[string][]string) LifecycleScript {
	mut scripts := map[string]LifecycleScriptInternal{}
	for name, argv in args { scripts[name] = LifecycleScriptInternal.from_args(argv.clone()) }
	return LifecycleScript{ scripts: scripts }
}

pub fn shell_command(script &string) []string { return ['/bin/sh', '-c', script.clone()] }

pub fn LifecycleScript.from_str(text &string) LifecycleScript {
	return LifecycleScript.from_args(shell_command(text))
}

pub fn LifecycleScript.from_args(args []string) LifecycleScript {
	return LifecycleScript.from_map({
		'default': args
	})
}

pub fn (script &LifecycleScript) script_commands() map[string]Command {
	mut result := map[string]Command{}
	for name, inner in script.scripts {
		if command := inner.command {
			result[name] = Command{ program: command.clone(), arguments: inner.args.clone() }
		} else {
			log.warn('Lifecycle script command ${name} has no program to run. Skipping')
		}
		continue
	}
	return result.clone()
}

// Each awaited external command is completed by the runner before the next
// command starts. A nonzero process status is logged, just as in the source;
// only transport/start failure aborts the lifecycle sequence.
pub fn (script &LifecycleScript) run(runner &CommandRunner, directory &string) ! {
	native := runner.native.get()
	commands := script.script_commands()
	for name, command in commands {
		request := Command{ program: command.program.clone(), arguments: command.arguments.clone(), working_directory: directory.clone() }
		log.debug('Running script ${name}')
		output := native.run(&native.state, &request) or {
			log.error('Error running command ${name}: ${err}')
			return error('CommandFailed: ${name}')
		}
		if !output.success {
			log.error('Command ${name} produced a non-successful output. StdErr: ${utf8_lossy(&output.stderr)}')
		}
		log.debug('Command ${name} output:\n ${utf8_lossy(&output.stdout)}')
	}
}

pub fn lifecycle_expected() string { return 'a string, an array of strings, or a map of arrays' }

pub fn LifecycleScript.deserialize(value &json2.Any) !LifecycleScript {
	match value {
		string { return LifecycleScript.from_str(value) }
		[]json2.Any { return lifecycle_visit_seq(value)! }
		map[string]json2.Any { return lifecycle_visit_map(value)! }
		else { return error(lifecycle_expected()) }
	}
}

pub fn lifecycle_visit_seq(values &[]json2.Any) !LifecycleScript {
	mut args := []string{}
	for value in *values {
		if value is string {
			args << value.clone()
		} else {
			return error('expected string in lifecycle array')
		}
	}
	return LifecycleScript.from_args(args)
}

pub fn lifecycle_visit_map(values &map[string]json2.Any) !LifecycleScript {
	mut args := map[string][]string{}
	for name, value in *values {
		match value {
			string { args[name] = shell_command(&value) }
			[]json2.Any {
				mut strings := []string{}
				for item in value { if item is string { strings << item.clone() } }
				args[name] = strings
			}
			else { continue }
		}
	}
	return LifecycleScript.from_map(args)
}
