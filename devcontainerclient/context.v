// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

import encoding.utf8

pub struct DevContainerContext implements Owned, IClone, Drop {
pub:
	project_directory   Object
	use_podman          bool
	use_buildkit        OptionalBool
	fs                  Object
	http_client         Object
	project_environment WeakObject
mut:
	released bool
}

pub fn (context &DevContainerContext) clone() DevContainerContext {
	return DevContainerContext{ project_directory: context.project_directory.clone(), use_podman: context.use_podman, use_buildkit: context.use_buildkit, fs: context.fs.clone(), http_client: context.http_client.clone(), project_environment: context.project_environment.clone() }
}

pub fn context_from_workspace(workspace &Object, host &Host) ![]DevContainerContext {
	mut directory := host.request(NativeRequest{ op: .active_project_directory, objects: [workspace.clone()] })!
	defer { drop_owned(directory) }
	if directory.objects.len == 0 { return []DevContainerContext{} }
	settings_reply := host.request(NativeRequest{ op: .settings })!
	settings := settings_from_content(&settings_reply.settings)
	drop_owned(settings_reply)
	http := host.object(NativeRequest{ op: .http_client })!
	fs := host.object(NativeRequest{ op: .workspace_fs, objects: [workspace.clone()] })!
	environment := host.object(NativeRequest{ op: .project_environment, objects: [workspace.clone()] })!
	weak := environment.downgrade()
	drop_owned(environment)
	return [DevContainerContext{ project_directory: directory.objects.pop(), use_podman: settings.use_podman, use_buildkit: settings.use_buildkit, fs: fs, http_client: http, project_environment: weak }]
}

pub fn use_podman(host &Host) !bool {
	reply := host.request(NativeRequest{ op: .settings })!
	settings := settings_from_content(&reply.settings)
	drop_owned(reply)
	return settings.use_podman
}

pub struct EnvironmentResult implements Owned {
pub mut:
	values map[string]string
}

pub struct EnvironmentTask implements Owned, Drop {
	host   Host
	source DevContainerContext
mut:
	started        bool
	operations     []NativeOperation
	project_values map[string]string
	results        []EnvironmentResult
	complete       bool
	released       bool
}

pub fn (context &DevContainerContext) environment(host &Host) EnvironmentTask {
	return EnvironmentTask{ host: host.clone(), source: context.clone() }
}

pub fn (mut task EnvironmentTask) poll() !bool {
	if task.complete { return true }
	if !task.started {
		task.started = true
		if environment := task.source.project_environment.upgrade() {
			operation := start_operation(&task.host, NativeRequest{ op: .local_directory_environment, objects: [
				environment,
				task.source.project_directory.clone(),
			], shell_system: true }) or {
				if err.code() == 9001 { return err }
				return task.collect_process_environment()
			}
			task.operations << operation
		}
	}
	if task.operations.len > 0 {
		if !task.operations[0].poll()! { return false }
		mut reply := task.operations[0].take()!
		if reply.environment_present { task.project_values = reply.environment.move() }
		drop_owned(reply)
		mut operation := take_native_operation(mut task.operations)
		operation.drop()
	}
	return task.collect_process_environment()
}

fn (mut task EnvironmentTask) collect_process_environment() !bool {
	reply := task.host.request(NativeRequest{ op: .process_environment })!
	defer { drop_owned(reply) }
	mut values := map[string]string{}
	for i in 0 .. reply.process_environment.len {
		entry := &reply.process_environment[i]
		if utf8.validate(entry.name.str, entry.name.len) && utf8.validate(entry.value.str, entry.value.len) {
			values[entry.name.clone()] = entry.value.clone()
		}
	}
	keys := task.project_values.keys()
	for i in 0 .. keys.len { values[keys[i].clone()] = task.project_values[keys[i]].clone() }
	drop_owned(keys)
	task.results << EnvironmentResult{ values: values }
	task.complete = true
	return true
}

pub fn (mut task EnvironmentTask) take() !EnvironmentResult {
	if task.results.len != 1 { return error('Environment task has no unconsumed result') }
	return task.results.pop()
}

@[markused]
pub fn (mut task EnvironmentTask) drop() {
	if task.released { return }
	task.released = true
	for task.operations.len > 0 {
		mut value := take_native_operation(mut task.operations)
		value.drop()
	}
	for task.results.len > 0 {
		value := task.results.pop()
		drop_owned(value)
	}
	unsafe {
		task.operations.free()
		task.results.free()
	}
	release_environment(mut task.project_values)
	task.source.drop()
	task.host.drop()
}

@[markused]
pub fn (mut context DevContainerContext) drop() {
	if context.released { return }
	context.released = true
	context.project_directory.drop()
	context.fs.drop()
	context.http_client.drop()
	context.project_environment.drop()
}
