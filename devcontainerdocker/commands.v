// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerdocker

pub fn (docker &Docker) create_docker_query_containers(filters []string) Command {
	mut command := new_command(docker.cli.clone())
	command.args = ['ps', '-a']
	mut pending := filters
	for pending.len > 0 {
		command.args << '--filter'
		command.args << pending.pop_left()
	}
	command.args << '--format={{ json . }}'
	return command
}

pub fn (docker &Docker) create_docker_inspect(id &string) Command {
	return Command{program: docker.cli.clone(), args: ['inspect', '--format={{json . }}', id.clone()]}
}

pub fn (docker &Docker) create_docker_compose_config_command(files &[]string) Command {
	mut command := new_command(docker.cli.clone())
	command.args << 'compose'
	for path in files { command.args << '-f'; command.args << path.clone() }
	command.args << 'config'
	return command
}

pub fn new_docker(cli &string, use_buildkit ?bool) DockerTask {
	return task(.discover, TaskCapture{cli: cli.clone(), use_buildkit: use_buildkit,
		command: Command{program: cli.clone(), args: ['buildx', 'version']}})
}

pub fn (docker &Docker) pull_image(image &string) DockerTask {
	return task(.pull, TaskCapture{cli: docker.cli.clone(), command: Command{program: docker.cli.clone(), args: ['pull', '--', image.clone()]}})
}

pub fn (docker &Docker) inspect(id &string) DockerTask {
	return task(.inspect, TaskCapture{cli: docker.cli.clone(), id: id.clone(), command: docker.create_docker_inspect(id)})
}

pub fn (docker &Docker) get_docker_compose_config(files &[]string) DockerTask {
	return task(.compose_config, TaskCapture{cli: docker.cli.clone(), command: docker.create_docker_compose_config_command(files)})
}

pub fn (docker &Docker) docker_compose_build(files &[]string, project_name &string, services ?&[]string) DockerTask {
	mut command := new_command(docker.cli.clone())
	if !docker.is_podman() {
		if docker.has_buildx { command.env['DOCKER_BUILDKIT'] = '1' }
		else {
			// Without a usable BuildKit, build through the classic builder so
			// multi-stage `FROM` of locally-built images (the feature content
			// image) resolves from the daemon's image store.
			command.env['DOCKER_BUILDKIT'] = '0'
			command.env['COMPOSE_DOCKER_CLI_BUILD'] = '0'
		}
	}
	command.args = ['compose', '--project-name', project_name.clone()]
	for file in files { command.args << '-f'; command.args << file.clone() }
	command.args << 'build'
	if names := services {
		for name in names { command.args << name.clone() }
	}
	return task(.compose_build, TaskCapture{cli: docker.cli.clone(), command: command})
}

pub fn (docker &Docker) run_docker_exec(container_id &string, remote_folder &string, user &string, environment &map[string]string, inner_command Command) DockerTask {
	mut command := new_command(docker.cli.clone())
	command.args = ['exec', '-w', remote_folder.clone(), '-u', user.clone()]
	for key, value in environment { command.args << '-e'; command.args << '${key}=${*value}' }
	command.args << container_id.clone()
	command.args << 'sh'
	mut script := [inner_command.program.clone()]
	for argument in &inner_command.args { script << argument.clone() }
	command.args << '-c'
	command.args << script.join(' ')
	return task(.exec, TaskCapture{cli: docker.cli.clone(), id: container_id.clone(), command: command})
}

pub fn (docker &Docker) start_container(id &string) DockerTask {
	return task(.start, TaskCapture{cli: docker.cli.clone(), command: Command{program: docker.cli.clone(), args: ['start', id.clone()]}})
}

pub fn (docker &Docker) find_process_by_filters(filters []string) DockerTask {
	return task(.find, TaskCapture{cli: docker.cli.clone(), command: docker.create_docker_query_containers(filters)})
}

// Async trait methods return owned resumable operations. Native callers poll
// until ready and keep the task alive while awaiting; dropping cancels it.
pub interface DockerClient {
	inspect(id &string) DockerTask
	get_docker_compose_config(files &[]string) DockerTask
	docker_compose_build(files &[]string, project_name &string, services ?&[]string) DockerTask
	run_docker_exec(container_id &string, remote_folder &string, user &string, environment &map[string]string, inner_command Command) DockerTask
	start_container(id &string) DockerTask
	find_process_by_filters(filters []string) DockerTask
	supports_compose_buildkit() bool
	/// This operates as an escape hatch for more custom uses of the docker API.
	/// See DevContainerManifest::create_docker_build as an example
	docker_cli() string
}
