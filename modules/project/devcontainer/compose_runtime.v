// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2

pub fn (mut manifest DevContainerManifest) build_runtime_override(main_service_name string,
	network_mode_service ?string, resources DockerBuildResources, mut host Host) !DockerComposeConfig {
	manifest.bind_host(mut host)
	mut labels := map[string]string{}
	mut metadata_entries := []json2.Any{}
	if entries := resources.image.config.labels.metadata {
		for entry in entries {
			metadata_entries << json2.Any(json_object(entry.clone()))
		}
	}
	for feature in manifest.features {
		entry := feature.build_metadata_entry()
		if entry.len > 0 { metadata_entries << json2.Any(entry.clone()) }
	}
	if value := manifest.parse_nonremote_vars_for_content(manifest.raw_config.clone(), mut host) {
		entry := build_devcontainer_metadata_entry(value)
		if entry.len > 0 { metadata_entries << json2.Any(json_object(entry.clone())) }
	}
	if metadata_entries.len > 0 {
		// JSON values and string-keyed maps are already serializable; their
		// encoding cannot enter serde's unsupported-value error case.
		labels['devcontainer.metadata'] = escape_compose_interpolation(json2.encode(metadata_entries))
	}
	for label in manifest.identifying_labels() {
		labels[label.key] = escape_compose_interpolation(label.value.clone())
	}
	mut config_volumes := map[string]DockerComposeVolume{}
	for mount in resources.additional_mounts {
		if kind := mount.mount_type {
			if unicode_lowercase(kind.clone()) == 'volume' {
				if source := mount.source {
					config_volumes[source] = DockerComposeVolume{ name: source.clone() }
				}
			}
		}
	}
	mut main_service := DockerComposeService{ labels: labels.clone(), volumes: resources.additional_mounts.clone() }
	if script := resources.entrypoint_script {
		main_service.entrypoint = ['/bin/sh', '-c', script.clone(), '-']
	}
	if resources.cap_add.len > 0 { main_service.cap_add = resources.cap_add.clone() }
	if resources.security_opt.len > 0 { main_service.security_opt = resources.security_opt.clone() }
	if resources.container_env.len > 0 {
		mut environment := map[string]string{}
		for name, value in resources.container_env {
			environment[name] = escape_compose_interpolation(value.clone())
		}
		main_service.environment = environment.clone()
	}
	if resources.privileged { main_service.privileged = true }
	if resources.init { main_service.init = true }
	mut services := map[string]DockerComposeService{}
	config_snapshot := manifest.config.clone()
	if forward_ports := config_snapshot.forward_ports {
		for forward in forward_ports {
			mut port := ?string(none)
			if forward.kind == .number {
				port = forward.number.str()
			} else {
				parts := forward.string_value.split(':')
				if parts.len <= 1 {
					port = forward.string_value.clone()
				} else if parts.len == 2 && parts[0] == main_service_name {
					port = parts[1].clone()
				}
			}
			if value := port {
				if service_name := network_mode_service {
					compose_append_service_port(mut services, service_name.clone(), value.clone())
				} else {
					main_service.ports << DockerComposeServicePort{ target: value.clone(), published: value.clone() }
				}
			}
		}
		for forward in forward_ports {
			if forward.kind == .number { continue }
			parts := forward.string_value.split(':')
			if parts.len == 2 && parts[0] != main_service_name {
				compose_append_service_port(mut services, parts[0].clone(), parts[1].clone())
			}
		}
	}
	// Preserve the source insertion order: the primary service replaces any
	// temporary declaration with the same name after network-port routing.
	services[main_service_name] = main_service.clone()
	return DockerComposeConfig{ services: services.clone(), volumes: config_volumes.clone() }
}

fn compose_append_service_port(mut services map[string]DockerComposeService, name string, port string) {
	saved := services[name] or { DockerComposeService{} }
	mut service := saved.clone()
	service.ports << DockerComposeServicePort{ target: port.clone(), published: port.clone() }
	services[name] = service.clone()
}

pub fn (mut manifest DevContainerManifest) write_runtime_override_file(main_service_name string,
	network_mode_service ?string, resources DockerBuildResources, mut host Host) !string {
	manifest.bind_host(mut host)
	config := manifest.build_runtime_override(main_service_name, network_mode_service, resources, mut host)!
	location := path_join(path_join(host.temp_directory.clone(), 'devcontainer-zed'), 'docker_compose_runtime.json')
	host.write_file(location.clone(), config.to_json()) or {
		host.logs << 'Error writing the runtime override file: ${err.msg()}'
		return dc_error(.filesystem, '')
	}
	return location
}
