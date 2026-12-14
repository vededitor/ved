// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

pub fn (mut manifest DevContainerManifest) run_docker_compose(resources DockerComposeResources, mut host Host) !DockerInspect {
	manifest.bind_host(mut host)
	manifest.start_docker_compose_services(&resources, .create, mut host)!
	existing := manifest.check_for_existing_container(mut host)!
	if value := existing.value {
		host.logs << 'Found newly created dev container'
		return host.inspect(value.id.clone())!
	}
	host.logs << 'Could not find existing container after docker compose up'
	return dc_error(.parse_failed, '')
}

pub fn (mut manifest DevContainerManifest) start_docker_compose_services(resources &DockerComposeResources,
	behavior ComposeUpBehavior, mut host Host) ! {
	manifest.bind_host(mut host)
	mut command := Command{ program: manifest.docker_cli.clone() }
	project_name := manifest.project_name(mut host)!
	mut services := ?[]string(none)
	config_snapshot := manifest.config.clone()
	if run_services := config_snapshot.run_services {
		service_name, _ := find_primary_service(resources, &manifest)!
		services = compose_service_list(service_name, run_services.clone())
	}
	command.add_args(['compose', '--project-name', project_name.clone()])
	for file in resources.files { command.add_args(['-f', file.clone()]) }
	command.add_args(['up', '-d'])
	if behavior == .resume { command.arg('--no-recreate') }
	if selected := services { command.add_args(selected.clone()) }
	output := host.run_command(command.clone()) or {
		host.logs << 'Error running docker compose up: ${err.msg()}'
		return dc_error(.command_failed, command.program.clone())
	}
	if !output.success {
		host.logs << 'Non-success status from docker compose up: ${output.stderr}'
		return dc_error(.command_failed, command.program.clone())
	}
}

pub fn (mut manifest DevContainerManifest) run_docker_image(resources DockerBuildResources, mut host Host) !DockerInspect {
	manifest.bind_host(mut host)
	command := manifest.create_docker_run_command(resources, mut host)!
	output := host.run_command(command.clone()) or {
		host.logs << 'Error running docker run: ${err.msg()}'
		return dc_error(.command_failed, command.program.clone())
	}
	if !output.success {
		host.logs << 'Non-success status from docker run. StdErr: ${output.stderr}'
		return dc_error(.command_failed, command.program.clone())
	}
	host.logs << 'Checking for container that was started'
	existing := manifest.check_for_existing_container(mut host)!
	value := existing.value or {
		host.logs << 'Could not locate container just created'
		return dc_error(.parse_failed, '')
	}
	return host.inspect(value.id.clone())!
}

pub fn (mut manifest DevContainerManifest) check_for_existing_devcontainer(mut host Host) !DevContainerUpOption {
	manifest.bind_host(mut host)
	existing := manifest.check_for_existing_container(mut host)!
	value := existing.value or {
		host.logs << 'Existing container not found.'
		return DevContainerUpOption{}
	}
	host.logs << 'Dev container already found. Proceeding with it'
	mut inspection := host.inspect(value.id.clone())!
	container_started := !inspection.is_running()
	if container_started {
		host.logs << 'Container not running. Will attempt to start, and then proceed'
		manifest.run_initialize_commands(mut host)!
		if manifest.config.build_type().kind == .docker_compose {
			resources := manifest.docker_compose_manifest(mut host)!
			manifest.start_docker_compose_services(&resources, .resume, mut host)!
		} else {
			host.start_container(value.id.clone())!
		}
		inspection = host.inspect(value.id.clone())!
	}
	user := get_remote_user_from_config(&inspection, &manifest)!
	folder := manifest.remote_workspace_folder()!
	environment := manifest.runtime_remote_env(inspection.config.env_as_map()!)!
	mut started_at := ?string(none)
	if state := inspection.state {
		if stamp := state.started_at { started_at = stamp.clone() }
	}
	up := DevContainerUp{
		container_id:            value.id.clone()
		remote_user:             user.clone()
		remote_workspace_folder: folder.clone()
		extension_ids:           manifest.extension_ids()
		remote_env:              environment.clone()
		started_at:              started_at
	}
	manifest.run_remote_scripts(up.clone(), false, container_started, mut host)!
	return DevContainerUpOption{ value: up.clone() }
}

pub fn (mut manifest DevContainerManifest) check_for_existing_container(mut host Host) !DockerPsOption {
	manifest.bind_host(mut host)
	mut filters := []string{}
	for label in manifest.identifying_labels() { filters << 'label=${label.key}=${label.value}' }
	return host.find_process_by_filters(filters)!
}
