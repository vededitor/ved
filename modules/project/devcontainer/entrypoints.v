// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

pub fn read_devcontainer_configuration(config DevContainerConfig, context DevContainerContext, environment map[string]string, mut host Host) !DevContainer {
	host.initialize_docker(context.use_podman, context.use_buildkit)!
	mut manifest := DevContainerManifest.new_manifest(context.clone(), environment.clone(), host.docker_client_id, host.command_runner_id, config.clone(), context.project_directory.clone(), mut host)!
	manifest.parse_nonremote_vars(mut host)!
	return manifest.dev_container()
}

pub fn spawn_dev_container(context DevContainerContext, environment map[string]string, config DevContainerConfig, local_project_path string, mut host Host) !DevContainerUp {
	host.initialize_docker(context.use_podman, context.use_buildkit)!
	mut manifest := DevContainerManifest.new_manifest(context.clone(), environment.clone(), host.docker_client_id, host.command_runner_id, config.clone(), local_project_path.clone(), mut host)!
	manifest.parse_nonremote_vars(mut host)!
	manifest.config.validate_environment_names()!
	host.logs << 'Checking for existing container'
	existing := manifest.check_for_existing_devcontainer(mut host)!
	if up := existing.value { return up.clone() }
	host.logs << 'Existing container not found. Building'
	return manifest.build_and_run(mut host)!
}

pub fn (config &DevContainer) validate_environment_names() ! {
	if values := config.container_env {
		for name, _ in values {
			if !valid_environment_name(name) {
				return dc_error(.validation_failed, 'containerEnv contains an invalid environment variable name')
			}
		}
	}
	if values := config.remote_env {
		for name, _ in values {
			if !valid_environment_name(name) {
				return dc_error(.validation_failed, 'remoteEnv contains an invalid environment variable name')
			}
		}
	}
}

fn valid_environment_name(name string) bool {
	if name.len == 0 { return false }
	for letter in name.runes() {
		if letter == `=` || letter <= 0x1f || (letter >= 0x7f && letter <= 0x9f) { return false }
	}
	return true
}

pub fn (config &DevContainer) validate_devcontainer_contents() ! {
	config.validate_environment_names()!
	match config.build_type().kind {
		.dockerfile {
			if (config.workspace_folder != none) != (config.workspace_mount != none) {
				return dc_error(.validation_failed, 'workspaceMount and workspaceFolder must both be defined, or neither defined')
			}
		}
		.docker_compose {
			if config.service == none {
				return dc_error(.validation_failed, 'must specify a connecting service for docker-compose')
			}
		}
		else {}
	}
}
