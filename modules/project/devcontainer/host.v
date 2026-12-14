// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

// Operational startup awaits cross this synchronous boundary. A real backend
// blocks until its native async operation completes; the default backend fails
// explicitly. Source-local decisions and control flow remain in this module.
pub struct FsEntry implements IClone {
pub mut:
	path   string
	is_dir bool
}

pub struct HostRequest implements IClone {
pub mut:
	fs_id             u64
	http_client_id    u64
	docker_client_id  u64
	command_runner_id u64
	operation         string
	path              string
	text              string
	paths             []string
	bytes             []u8
	parameters        map[string]string
	environment       map[string]string
	command           Command
	commands          []Command
	config            DevContainer
	compose           DockerComposeConfig
	script            LifecycleScript
	json              JsonValue
}

pub struct HostVoid {}

pub struct HostText implements IClone {
pub:
	text string
}

pub struct HostBytes implements IClone {
pub:
	data []u8
}

pub struct HostBool {
pub:
	value bool
}

pub struct HostStringList implements IClone {
pub:
	values []string
}

pub struct HostJson implements IClone {
pub:
	value JsonValue
}

pub struct HostConfig implements IClone {
pub:
	value DevContainer
}

pub struct HostInspect implements IClone {
pub:
	value DockerInspect
}

pub struct HostCompose implements IClone {
pub:
	value ?DockerComposeConfig
}

pub struct HostProcesses implements IClone {
pub:
	values []DockerPs
}

pub struct HostOutput implements IClone {
pub:
	value CommandOutput
}

pub struct HostEntries implements IClone {
pub:
	values []FsEntry
}

pub struct HostOciManifest implements IClone {
pub:
	value OciManifest
}

pub struct HostFeature implements IClone {
pub:
	value FeatureJson
}

pub type HostValue = HostVoid
	| HostAssignments
	| HostDockerBackend
	| HostText
	| HostBytes
	| HostBool
	| HostStringList
	| HostJson
	| HostConfig
	| HostInspect
	| HostCompose
	| HostProcesses
	| HostOutput
	| HostEntries
	| HostOciManifest
	| HostFeature
pub type HostHandler = fn (request &HostRequest) !HostValue

pub struct HostDockerBackend implements IClone {
pub:
	id                u64
	cli               string
	supports_buildkit bool
}

pub fn (mut host Host) initialize_docker(use_podman bool, use_buildkit ?bool) ! {
	cli := if use_podman { 'podman' } else { 'docker' }
	preference := if value := use_buildkit { value.str() } else { 'auto' }
	result := host.perform(HostRequest{
		operation:  'docker.new'
		text:       cli.clone()
		parameters: {
			'use_buildkit': preference
		}
	})!
	if result is HostDockerBackend {
		host.docker_client_id = result.id
		host.docker_cli = result.cli.clone()
		host.supports_compose_buildkit = result.supports_buildkit
		return
	}
	return missing_reply('docker.new')
}

pub struct Host {
pub mut:
	handler                   ?HostHandler
	requests                  []HostRequest
	logs                      []string
	warnings                  []string
	errors                    []string
	platform                  string = native_platform_name
	docker_cli                string = 'docker'
	supports_compose_buildkit bool
	temp_directory            string = '/tmp'
	now_unix_ms               i64
	fs_id                     u64
	http_client_id            u64
	docker_client_id          u64
	command_runner_id         u64
}

pub fn (mut host Host) perform(request HostRequest) !HostValue {
	mut routed := request.clone()
	routed.fs_id = host.fs_id
	routed.http_client_id = host.http_client_id
	routed.docker_client_id = host.docker_client_id
	routed.command_runner_id = host.command_runner_id
	host.requests << routed.clone()
	handler := host.handler or { return error('External adapter is not connected: ${request.operation}') }
	return handler(&routed)
}

fn missing_reply(operation string) IError {
	return error('External adapter returned an incompatible result: ${operation}')
}

pub fn (mut host Host) load(path string) !string {
	value := host.perform(HostRequest{ operation: 'fs.load', path: path.clone() })!
	if value is HostText { return value.text.clone() }
	return missing_reply('fs.load')
}

pub fn (mut host Host) load_file(path string) !string { return host.load(path)! }

pub fn (mut host Host) load_bytes(path string) ![]u8 {
	value := host.perform(HostRequest{ operation: 'fs.load_bytes', path: path.clone() })!
	if value is HostBytes { return value.data.clone() }
	return missing_reply('fs.load_bytes')
}

pub fn (mut host Host) write(path string, data []u8) ! {
	value := host.perform(HostRequest{ operation: 'fs.write', path: path.clone(), bytes: data.clone() })!
	if value is HostVoid { return }
	return missing_reply('fs.write')
}

pub fn (mut host Host) write_file(path string, content string) ! {
	host.write(path, content.bytes())!
}

pub fn (mut host Host) create_dir(path string) ! {
	value := host.perform(HostRequest{ operation: 'fs.create_dir', path: path.clone() })!
	if value is HostVoid { return }
	return missing_reply('fs.create_dir')
}

pub fn (mut host Host) is_dir(path string) !bool {
	value := host.perform(HostRequest{ operation: 'fs.is_dir', path: path.clone() })!
	if value is HostBool { return value.value }
	return missing_reply('fs.is_dir')
}

pub fn (mut host Host) is_file(path string) !bool {
	value := host.perform(HostRequest{ operation: 'fs.is_file', path: path.clone() })!
	if value is HostBool { return value.value }
	return missing_reply('fs.is_file')
}

pub fn (mut host Host) read_dir_items(path string) ![]FsEntry {
	// fs::read_dir_items is recursive preorder, including the requested root.
	value := host.perform(HostRequest{ operation: 'fs.read_dir_items', path: path.clone() })!
	if value is HostEntries { return value.values.clone() }
	return missing_reply('fs.read_dir_items')
}

pub fn (mut host Host) inspect(id string) !DockerInspect {
	value := host.perform(HostRequest{ operation: 'docker.inspect', text: id.clone() })!
	if value is HostInspect { return value.value.clone() }
	return missing_reply('docker.inspect')
}

pub fn (mut host Host) inspect_image(id string) !DockerInspect { return host.inspect(id)! }

pub fn (mut host Host) run_command(command Command) !CommandOutput {
	value := host.perform(HostRequest{ operation: 'command.run', command: command.clone() })!
	if value is HostOutput { return value.value.clone() }
	return missing_reply('command.run')
}

pub fn (mut host Host) direct_command(command Command) !CommandOutput {
	value := host.perform(HostRequest{ operation: 'command.output', command: command.clone() })!
	if value is HostOutput { return value.value.clone() }
	return missing_reply('command.output')
}

pub fn (mut host Host) run_docker_exec(container_id string, folder string, user string, environment map[string]string, command Command) ! {
	value := host.perform(HostRequest{
		operation:   'docker.exec'
		command:     command.clone()
		environment: environment.clone()
		parameters:  {
			'container_id': container_id.clone()
			'folder':       folder.clone()
			'user':         user.clone()
		}
	})!
	if value is HostVoid { return }
	return missing_reply('docker.exec')
}

pub fn (mut host Host) run_lifecycle_script(script LifecycleScript, directory string) ! {
	value := host.perform(HostRequest{ operation: 'lifecycle.run', script: script.clone(), path: directory.clone() })!
	if value is HostVoid { return }
	return missing_reply('lifecycle.run')
}

pub fn (mut host Host) validate_devcontainer_contents(config DevContainer) ! {
	config.validate_devcontainer_contents()!
}

pub fn (mut host Host) deserialize_devcontainer_json(content string) !DevContainer {
	value := host.perform(HostRequest{ operation: 'config.deserialize', text: content.clone() })!
	if value is HostConfig { return value.value.clone() }
	return missing_reply('config.deserialize')
}

pub fn (mut host Host) deserialize_devcontainer_json_to_value(content string) !JsonValue {
	value := host.perform(HostRequest{ operation: 'json_lenient.deserialize', text: content.clone() })!
	if value is HostJson { return value.value.clone() }
	return missing_reply('json_lenient.deserialize')
}

pub fn (mut host Host) deserialize_devcontainer_json_from_value(content JsonValue) !DevContainer {
	value := host.perform(HostRequest{ operation: 'config.deserialize_value', json: content.clone() })!
	if value is HostConfig { return value.value.clone() }
	return missing_reply('config.deserialize_value')
}
