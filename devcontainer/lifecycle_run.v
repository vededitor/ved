// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2
import log

fn lifecycle_json_string(value &JsonValue) ?string {
	if value is string { return string(value).clone() }
	return none
}

pub fn get_remote_user_from_config(image &DockerInspect, manifest &DevContainerManifest) !string {
	if user := manifest.config.remote_user { return user.clone() }
	if metadata := image.config.labels.metadata {
		for entry in metadata {
			if value := entry['remoteUser'] {
				if user := lifecycle_json_string(&value) { return user }
			}
		}
	}
	if user := image.config.image_user {
		if user.len > 0 { return user.clone() }
	}
	return 'root'
}

// This should come from the specification; see the upstream documentation.
pub fn get_container_user_from_config(image &DockerInspect, manifest &DevContainerManifest) !string {
	if user := manifest.config.container_user { return user.clone() }
	if metadata := image.config.labels.metadata {
		for entry in metadata {
			if value := entry['containerUser'] {
				if user := lifecycle_json_string(&value) { return user }
			}
		}
	}
	// The container-user fallback preserves an explicitly empty image user.
	if user := image.config.image_user { return user.clone() }
	return 'root'
}

fn lifecycle_run_arg_if_missing(run_arguments &[]string, prefix string, value string, mut command Command) {
	for argument in run_arguments { if argument.starts_with(prefix) { return } }
	command.arg(value)
}

pub fn (manifest &DevContainerManifest) create_docker_run_command(resources DockerBuildResources, mut host Host) !Command {
	manifest.bind_host(mut host)
	workspace_mount := manifest.remote_workspace_mount()!
	config := manifest.dev_container()
	mut command := Command{ program: manifest.docker_cli.clone(), arguments: ['run'] }
	if resources.privileged { command.arg('--privileged') }
	if resources.init { command.arg('--init') }
	run_arguments := config.run_args or { []string{} }
	command.add_args(run_arguments.clone())
	if manifest.docker_cli == 'podman' {
		lifecycle_run_arg_if_missing(&run_arguments, '--security-opt', '--security-opt=label=disable', mut command)
		lifecycle_run_arg_if_missing(&run_arguments, '--userns', '--userns=keep-id', mut command)
	}
	lifecycle_run_arg_if_missing(&run_arguments, '--sig-proxy', '--sig-proxy=false', mut command)
	command.add_args(['-d', '--mount', workspace_mount.to_string()])
	for mount in resources.additional_mounts { command.add_args(['--mount', mount.to_string()]) }
	for label in manifest.identifying_labels() {
		command.add_args(['-l', '${label.key}=${label.value}'])
	}
	mut metadata_entries := []JsonValue{}
	if metadata := resources.image.config.labels.metadata {
		for entry in metadata { metadata_entries << json_object(entry.clone()) }
	}
	for feature in manifest.features {
		entry := feature.build_metadata_entry()
		if entry.len > 0 { metadata_entries << JsonValue(entry.clone()) }
	}
	if substituted := manifest.parse_nonremote_vars_for_content(manifest.raw_config.clone(), mut host) {
		entry := build_devcontainer_metadata_entry(&substituted)
		if entry.len > 0 { metadata_entries << json_object(entry.clone()) }
	}
	if metadata_entries.len > 0 {
		// JsonValue is already a validated JSON tree. Its serialization has no
		// user-defined serializer that could fail, unlike arbitrary serde types.
		serialized := json2.encode(metadata_entries)
		command.add_args(['-l', 'devcontainer.metadata=${serialized}'])
	}
	for capability in resources.cap_add { command.add_args(['--cap-add', capability.clone()]) }
	for option in resources.security_opt { command.add_args(['--security-opt', option.clone()]) }
	if ports := config.forward_ports {
		for port in ports {
			if port.kind == .number { command.add_args(['-p', '${port.number}:${port.number}']) }
		}
	}
	for port in config.app_port { command.add_args(['-p', port.clone()]) }
	for key, value in resources.container_env { command.add_args(['-e', '${key}=${value}']) }
	if script := resources.entrypoint_script {
		command.add_args(['--entrypoint', '/bin/sh', resources.image_tag.clone(), '-c', script.clone(),
			'-'])
	} else {
		command.arg(resources.image_tag.clone())
	}
	return command
}

pub fn (mut manifest DevContainerManifest) build_and_run(mut host Host) !DevContainerUp {
	manifest.bind_host(mut host)
	host.validate_devcontainer_contents(manifest.dev_container())!
	manifest.run_initialize_commands(mut host)!
	manifest.download_feature_and_dockerfile_resources(mut host)!
	resources := manifest.build_resources(mut host)!
	started := manifest.run_dev_container(resources, mut host)!
	manifest.run_remote_scripts(&started, true, true, mut host)!
	return started
}

fn (manifest &DevContainerManifest) run_script_stage(script &LifecycleScript, stage string, started &DevContainerUp, folder string, mut host Host) ! {
	manifest.bind_host(mut host)
	for name, command in script.to_commands() {
		log.debug('Running ${stage} command ${name}')
		host.run_docker_exec(started.container_id.clone(), folder.clone(), started.remote_user.clone(), started.remote_env.clone(), command.clone())!
	}
}

pub fn (manifest &DevContainerManifest) run_remote_scripts(started &DevContainerUp, new_container bool, container_started bool, mut host Host) ! {
	manifest.bind_host(mut host)
	if manifest.config_status != .variable_parsed {
		log.error('Config not yet parsed, cannot proceed with remote scripts')
		return dc_error(.scripts_failed, '')
	}
	config := manifest.dev_container()
	folder := manifest.remote_workspace_folder()!
	if new_container {
		if script := config.on_create_command {
			manifest.run_script_stage(&script, 'on create', started, folder.clone(), mut host)!
		}
		if script := config.update_content_command {
			manifest.run_script_stage(&script, 'update content', started, folder.clone(), mut host)!
		}
		if script := config.post_create_command {
			manifest.run_script_stage(&script, 'post create', started, folder.clone(), mut host)!
		}
	}
	if script := config.post_start_command {
		commands := script.to_commands()
		if started_at := started.started_at {
			if commands.len > 0 {
				for name, _ in commands { log.debug('Running post start command ${name}') }
				marker_script := post_start_marker_script(started_at.clone(), commands.clone())
				host.run_docker_exec(started.container_id.clone(), folder.clone(), started.remote_user.clone(), started.remote_env.clone(), Command{ program: marker_script })!
			}
		} else if container_started {
			manifest.run_script_stage(&script, 'post start', started, folder.clone(), mut host)!
		}
	}
	if script := config.post_attach_command {
		manifest.run_script_stage(&script, 'post attach', started, folder.clone(), mut host)!
	}
}

pub fn (manifest &DevContainerManifest) run_initialize_commands(mut host Host) ! {
	manifest.bind_host(mut host)
	if manifest.config_status != .variable_parsed {
		log.error('Config not yet parsed, cannot proceed with initializeCommand')
		return dc_error(.parse_failed, '')
	}
	if script := manifest.config.initialize_command {
		log.debug('Running initialize command')
		host.run_lifecycle_script(script.clone(), manifest.local_project_directory.clone())!
	} else {
		log.warn('No initialize command found')
	}
}
