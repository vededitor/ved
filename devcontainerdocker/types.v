// SPDX-License-Identifier: GPL-3.0-or-later
// Primary translation of crates/dev_container/src/docker.rs.
module devcontainerdocker

pub struct DockerPs implements IClone {
pub:
	id string
}

pub struct DockerState implements IClone {
pub:
	running bool
	started_at ?string
}

pub struct DockerInspect implements IClone {
pub:
	id string
	config DockerInspectConfig
	mounts ?[]DockerInspectMount
	state ?DockerState
}

pub struct DockerConfigLabels implements IClone {
pub:
	metadata ?[]map[string]Value
}

pub struct DockerInspectConfig implements IClone {
pub:
	labels DockerConfigLabels
	image_user ?string
	env []string
}

pub struct DockerInspectMount implements IClone {
pub:
	source string
	destination string
}

pub struct DockerComposeServiceBuild implements IClone {
pub:
	context ?string
	dockerfile ?string
	target ?string
	args ?map[string]string
	additional_contexts ?map[string]string
}

pub struct DockerComposeServicePort implements IClone {
pub:
	target string
	published string
	mode ?string
	protocol ?string
	host_ip ?string
	app_protocol ?string
	name ?string
}

// Sibling devcontainer_json::MountDefinition. `options` is skipped by serde.
pub struct MountDefinition implements IClone {
pub:
	source ?string
	target string
	mount_type ?string
	read_only bool
	options []string
}

pub struct DockerComposeService implements IClone {
pub:
	image ?string
	entrypoint ?[]string
	cap_add ?[]string
	security_opt ?[]string
	labels ?map[string]string
	build ?DockerComposeServiceBuild
	privileged ?bool
	init ?bool
	volumes []MountDefinition
	env_file ?[]string
	ports []DockerComposeServicePort
	network_mode ?string
	command []string
	environment ?map[string]string
}

pub struct DockerComposeVolume implements IClone {
pub:
	name ?string
}

pub struct DockerComposeConfig implements IClone {
pub:
	name ?string
	services map[string]DockerComposeService
	volumes map[string]DockerComposeVolume
}

pub struct Docker implements IClone {
	cli string
	has_buildx bool
}

pub enum ErrorKind {
	resource_fetch_failed
	command_failed
	container_not_valid
	dev_container_scripts_failed
	multiple_matching_containers
}

pub struct DevContainerError implements IError {
pub:
	kind ErrorKind
	detail string
	container_ids []string
}

pub fn (err &DevContainerError) msg() string {
	return match err.kind {
		.resource_fetch_failed { 'ResourceFetchFailed' }
		.command_failed { 'CommandFailed: ${err.detail}' }
		.container_not_valid { 'ContainerNotValid: ${err.detail}' }
		.dev_container_scripts_failed { 'DevContainerScriptsFailed' }
		.multiple_matching_containers { 'MultipleMatchingContainers: ${err.container_ids.join(", ")}' }
	}
}

pub fn (err &DevContainerError) code() int { return int(err.kind) + 1 }

pub enum ValueKind { null_ string_ number boolean array object }

// Owned serde_json_lenient::Value boundary. Number spelling retains integer
// precision; the external codec supplies JSON's scalar/string validation.
pub struct Value implements IClone {
pub:
	kind ValueKind
	text string
	boolean bool
	array []Value
	object map[string]Value
}

pub interface JsonCodec {
mut:
	parse_json(raw &string) !Value
	parse_json_stream(raw &string) ![]Value
	serialize_json(value &Value) string
}

pub enum LogLevel { debug info warn error }

pub interface Logger {
mut:
	log(level LogLevel, message string)
}

pub struct Command implements IClone {
pub:
	program string
pub mut:
	args []string
	env map[string]string
}

pub fn new_command(program string) Command {
	return Command{program: program}
}

pub fn (config &DockerInspectConfig) env_as_map(mut logger Logger) !map[string]string {
	mut result := map[string]string{}
	for entry in &config.env {
		if index := entry.index('=') {
			result[entry[..index].to_owned()] = entry[index + 1..].to_owned()
		} else {
			logger.log(.warn, 'Skipping environment variable without a value: ${*entry}')
		}
	}
	return result
}

pub fn (inspect &DockerInspect) is_running() bool {
	if state := inspect.state { return state.running }
	return false
}

pub fn (docker &Docker) is_podman() bool { return docker.cli == 'podman' }

pub fn (docker &Docker) docker_cli() string { return docker.cli.clone() }

pub fn (docker &Docker) supports_compose_buildkit() bool { return docker.has_buildx }

pub struct Optional[T] {
pub:
	value ?T
}
