// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2
import log

pub type JsonValue = json2.Any

pub enum ConfigStatus {
	deserialized
	variable_parsed
}

pub enum BuildKind {
	none
	image
	dockerfile
	docker_compose
}

pub enum FeatureOptionsKind {
	boolean
	string_value
	options
}

pub enum ForwardPortKind {
	number
	string_value
}

pub struct FeatureOptions implements IClone {
pub mut:
	kind         FeatureOptionsKind
	bool_value   bool
	string_value string
	options      map[string]JsonValue
}

pub struct ForwardPort implements IClone {
pub mut:
	kind         ForwardPortKind
	number       u16
	string_value string
}

pub fn (port &ForwardPort) port_string() string {
	return if port.kind == .number { port.number.str() } else { port.string_value.clone() }
}

pub struct ContainerBuild implements IClone {
pub mut:
	dockerfile string
	context    ?string
	args       ?map[string]string
	options    ?[]string
	target     ?string
	cache_from ?[]string
}

pub struct DevContainerBuildType implements IClone {
pub mut:
	kind  BuildKind
	image string
	build ContainerBuild
}

pub struct MountDefinition implements IClone {
pub mut:
	source     ?string
	target     string
	mount_type ?string
	read_only  bool
	options    []string
}

pub struct Command implements IClone {
pub mut:
	program           string
	arguments         []string
	environment       map[string]string
	current_directory ?string
}

pub fn (mut command Command) arg(value string) { command.arguments << value.clone() }

pub fn (mut command Command) add_args(values []string) { command.arguments << values.clone() }

pub fn (mut command Command) set_env(name string, value string) {
	command.environment[name] = value.clone()
}

pub fn (mut command Command) set_current_directory(path string) {
	command.current_directory = path.clone()
}

pub struct CommandOutput implements IClone {
pub mut:
	success           bool
	stdout            string
	stderr            string
	exit_code         int
	stdout_valid_utf8 bool = true
	stderr_valid_utf8 bool = true
}

pub struct LifecycleScript implements IClone {
pub mut:
	scripts map[string]Command
}

pub fn (script &LifecycleScript) to_commands() map[string]Command { return script.scripts.clone() }

pub struct ZedCustomization implements IClone {
pub mut:
	extensions []string
}

pub struct ZedCustomizationsWrapper implements IClone {
pub mut:
	zed ZedCustomization
}

// These are owning snapshots of devcontainer_json.rs dependency types. Optional
// fields retain absent versus explicitly empty/false values.
pub struct DevContainer implements IClone {
pub mut:
	image                          ?string
	name                           ?string
	remote_user                    ?string
	forward_ports                  ?[]ForwardPort
	ports_attributes               ?map[string]JsonValue
	other_ports_attributes         ?JsonValue
	container_env                  ?map[string]string
	remote_env                     ?map[string]string
	container_user                 ?string
	update_remote_user_uid         ?bool
	user_env_probe                 ?string
	override_command               ?bool
	shutdown_action                ?string
	init                           ?bool
	privileged                     ?bool
	cap_add                        ?[]string
	security_opt                   ?[]string
	mounts                         ?[]MountDefinition
	features                       ?map[string]FeatureOptions
	override_feature_install_order ?[]string
	customizations                 ?ZedCustomizationsWrapper
	build                          ?ContainerBuild
	app_port                       []string
	workspace_mount                ?MountDefinition
	workspace_folder               ?string
	run_args                       ?[]string
	docker_compose_file            ?[]string
	service                        ?string
	run_services                   ?[]string
	initialize_command             ?LifecycleScript
	on_create_command              ?LifecycleScript
	update_content_command         ?LifecycleScript
	post_create_command            ?LifecycleScript
	post_start_command             ?LifecycleScript
	post_attach_command            ?LifecycleScript
	wait_for                       ?string
	host_requirements              ?JsonValue
}

pub fn (config &DevContainer) build_type() DevContainerBuildType {
	if image := config.image { return DevContainerBuildType{ kind: .image, image: image.clone() } }
	if config.docker_compose_file != none { return DevContainerBuildType{ kind: .docker_compose } }
	if build := config.build {
		return DevContainerBuildType{ kind: .dockerfile, build: build.clone() }
	}
	return DevContainerBuildType{}
}

pub fn (config &DevContainer) override_command_enabled() bool {
	if value := config.override_command { return value }
	return config.build_type().kind != .docker_compose
}

pub struct DevContainerConfig implements IClone {
pub mut:
	name        string
	config_path string
}

pub struct DevContainerContext implements IClone {
pub mut:
	fs_id             u64
	http_client_id    u64
	project_directory string
	use_podman        bool
	use_buildkit      ?bool
}

pub struct DevContainerUp implements IClone {
pub mut:
	container_id            string
	remote_user             string
	remote_workspace_folder string
	extension_ids           []string
	remote_env              map[string]string
	started_at              ?string
}

pub struct DockerPs implements IClone {
pub mut:
	id string
}

pub struct DockerState implements IClone {
pub mut:
	running    bool
	started_at ?string
}

pub struct DockerInspectMount implements IClone {
pub mut:
	destination string
	source      string
}

pub struct DockerConfigLabels implements IClone {
pub mut:
	metadata ?[]map[string]JsonValue
}

pub struct DockerInspectConfig implements IClone {
pub mut:
	image_user ?string
	env        []string
	labels     DockerConfigLabels
}

pub struct DockerInspect implements IClone {
pub mut:
	id     string
	config DockerInspectConfig
	mounts ?[]DockerInspectMount
	state  ?DockerState
}

pub fn (config &DockerInspectConfig) env_as_map() !map[string]string {
	mut result := map[string]string{}
	for item in config.env {
		position := item.index('=') or {
			log.warn('Skipping environment variable without a value: ${item}')
			continue
		}
		result[item[..position]] = item[position + 1..].clone()
	}
	return result
}

pub struct DevContainerManifest implements IClone {
pub mut:
	http_client_id          u64
	fs_id                   u64
	docker_client_id        u64
	command_runner_id       u64
	raw_config              string
	config                  DevContainer
	config_status           ConfigStatus
	local_environment       map[string]string
	local_project_directory string
	config_directory        string
	file_name               string
	root_image              ?DockerInspect
	features_build_info     ?FeaturesBuildInfo
	features                []FeatureManifest
	platform                string = native_platform_name
	docker_cli              string = 'docker'
	supports_buildkit       bool
}

pub enum ErrorKind {
	parse_failed
	not_in_valid_project
	filesystem
	resource_fetch_failed
	command_failed
	scripts_failed
	container_not_valid
	up_failed
	validation_failed
	not_found
	multiple_matching_containers
	docker_not_available
}

pub struct DevContainerError implements IClone {
pub:
	kind   ErrorKind
	detail string
}

pub fn (error_value DevContainerError) msg() string {
	return match error_value.kind {
		.parse_failed { 'Failed to parse file .devcontainer/devcontainer.json' }
		.not_in_valid_project { 'Not within a valid project' }
		.filesystem { 'Error downloading resources locally' }
		.resource_fetch_failed { 'Failed to fetch resources from template or feature repository' }
		.command_failed { 'Failure running external program ${error_value.detail}' }
		.scripts_failed { 'lifecycle scripts could not execute for dev container' }
		.container_not_valid {
			'docker image ${error_value.detail} did not have expected configuration for a dev container'
		}
		.up_failed { 'DevContainer creation failed' }
		.validation_failed { error_value.detail.clone() }
		.not_found { 'No valid dev container definition found in project' }
		.multiple_matching_containers {
			"Multiple containers match this project's dev container labels (${error_value.detail}). Zed can't decide which to connect to. Stop and remove the stale one(s) with `docker stop <id>` and `docker rm <id>`, then try again."
		}
		.docker_not_available { 'docker CLI not found on \$PATH' }
	}
}

pub fn (error_value DevContainerError) code() int { return int(error_value.kind) + 1 }

pub fn dc_error(kind ErrorKind, detail string) IError {
	return DevContainerError{ kind: kind, detail: detail.clone() }
}

pub enum IoErrorKind {
	not_found
	is_a_directory
	other
}

pub struct HostIoError implements IClone {
pub:
	kind    IoErrorKind
	message string
}

pub fn (error_value HostIoError) msg() string { return error_value.message.clone() }

pub fn (error_value HostIoError) code() int { return 100 + int(error_value.kind) }
