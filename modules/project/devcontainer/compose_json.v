// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2

fn compose_strings_json(values &[]string) []json2.Any {
	mut result := []json2.Any{}
	for value in values { result << json2.Any(value.clone()) }
	return result
}

fn compose_string_map_json(values &map[string]string) map[string]json2.Any {
	mut result := map[string]json2.Any{}
	for key, value in values { result[key] = json2.Any(value.clone()) }
	return result
}

fn compose_mount_json(mount &MountDefinition) json2.Any {
	mut result := map[string]json2.Any{}
	result['source'] = json2.Null{}
	result['target'] = mount.target.clone()
	result['type'] = json2.Null{}
	if source := mount.source { result['source'] = source.clone() }
	if kind := mount.mount_type { result['type'] = kind.clone() }
	if mount.read_only { result['read_only'] = true }
	// MountDefinition.options is serde(skip); it remains part of docker-run
	// --mount spelling but does not become an invalid Compose object property.
	return result
}

fn compose_port_json(port &DockerComposeServicePort) json2.Any {
	mut value := map[string]json2.Any{}
	value['target'] = port.target.clone()
	value['published'] = port.published.clone()
	if field := port.mode { value['mode'] = field.clone() }
	if field := port.protocol { value['protocol'] = field.clone() }
	if field := port.host_ip { value['host_ip'] = field.clone() }
	if field := port.app_protocol { value['app_protocol'] = field.clone() }
	if field := port.name { value['name'] = field.clone() }
	return value
}

fn compose_build_json(build &DockerComposeServiceBuild) json2.Any {
	mut value := map[string]json2.Any{}
	if field := build.context { value['context'] = field.clone() }
	if field := build.dockerfile { value['dockerfile'] = field.clone() }
	if field := build.target { value['target'] = field.clone() }
	if field := build.args { value['args'] = compose_string_map_json(&field) }
	if field := build.additional_contexts {
		value['additional_contexts'] = compose_string_map_json(&field)
	}
	return value
}

fn compose_service_json(service &DockerComposeService) json2.Any {
	mut value := map[string]json2.Any{}
	if field := service.image { value['image'] = field.clone() }
	if field := service.entrypoint { value['entrypoint'] = compose_strings_json(&field) }
	if field := service.cap_add { value['cap_add'] = compose_strings_json(&field) }
	if field := service.security_opt { value['security_opt'] = compose_strings_json(&field) }
	if field := service.labels { value['labels'] = compose_string_map_json(&field) }
	if field := service.build { value['build'] = compose_build_json(&field) }
	if field := service.privileged { value['privileged'] = field }
	if field := service.init { value['init'] = field }
	if service.volumes.len > 0 {
		mut mounts := []json2.Any{}
		for mount in service.volumes { mounts << compose_mount_json(&mount) }
		value['volumes'] = mounts.clone()
	}
	if field := service.env_file { value['env_file'] = compose_strings_json(&field) }
	if service.ports.len > 0 {
		mut ports := []json2.Any{}
		for port in service.ports { ports << compose_port_json(&port) }
		value['ports'] = ports.clone()
	}
	if field := service.network_mode { value['network_mode'] = field.clone() }
	if service.command.len > 0 { value['command'] = compose_strings_json(&service.command) }
	if field := service.environment { value['environment'] = compose_string_map_json(&field) }
	return value
}

pub fn (config &DockerComposeConfig) to_json_value() json2.Any {
	mut value := map[string]json2.Any{}
	if name := config.name { value['name'] = name.clone() }
	mut services := map[string]json2.Any{}
	for key, service in config.services { services[key] = compose_service_json(&service) }
	value['services'] = services.clone()
	mut volumes := map[string]json2.Any{}
	for key, volume in config.volumes {
		mut entry := map[string]json2.Any{}
		if name := volume.name { entry['name'] = name.clone() }
		volumes[key] = entry.clone()
	}
	value['volumes'] = volumes.clone()
	return value
}

pub fn (config &DockerComposeConfig) to_json() string {
	return json2.encode(config.to_json_value())
}
