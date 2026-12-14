// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2

pub fn (mut host Host) get_docker_compose_config(files []string) !DockerComposeConfigOption {
	response := host.perform(HostRequest{ operation: 'docker.get_compose_config', paths: files.clone() })!
	if response is HostCompose {
		if value := response.value { return DockerComposeConfigOption{ value: value.clone() } }
		return DockerComposeConfigOption{}
	}
	return error('Docker Compose adapter returned the wrong result type')
}

pub fn (mut host Host) docker_compose_build(files []string, project_name string, services ?[]string) ! {
	mut parameters := {
		'project_name':     project_name.clone()
		'services_present': 'false'
	}
	if values := services {
		parameters['services_present'] = 'true'
		parameters['services'] = json2.encode(values)
	}
	response := host.perform(HostRequest{ operation: 'docker.compose_build', paths: files.clone(), parameters: parameters.clone() })!
	if response is HostVoid { return }
	return error('Docker Compose build adapter returned the wrong result type')
}

pub fn (mut host Host) start_container(id string) ! {
	response := host.perform(HostRequest{ operation: 'docker.start_container', text: id.clone() })!
	if response is HostVoid { return }
	return error('Docker container-start adapter returned the wrong result type')
}

pub fn (mut host Host) find_process_by_filters(filters []string) !DockerPsOption {
	response := host.perform(HostRequest{ operation: 'docker.find_process_by_filters', paths: filters.clone() })!
	if response is HostProcesses {
		if response.values.len == 0 { return DockerPsOption{} }
		if response.values.len == 1 { return DockerPsOption{ value: response.values[0].clone() } }
		mut ids := []string{}
		for value in response.values { ids << value.id.clone() }
		return dc_error(.multiple_matching_containers, json2.encode(ids))
	}
	return error('Docker process adapter returned the wrong result type')
}

pub fn (mut host Host) yaml_root_mapping_keys(contents string) ![]string {
	response := host.perform(HostRequest{ operation: 'yaml.first_document_mapping_keys', text: contents.clone() })!
	if response is HostStringList { return response.values.clone() }
	return error('YAML adapter returned the wrong result type')
}
