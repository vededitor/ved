// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2

pub fn (manifest &DevContainerManifest) build_merged_resources(base_image DockerInspect, image_tag string, mut host Host) !DockerBuildResources {
	manifest.bind_host(mut host)
	if manifest.config_status == .deserialized {
		host.errors << 'Dev container has not yet been parsed for variable expansion. Cannot yet merge resources'
		return dc_error(.parse_failed, '')
	}
	dev_container := manifest.dev_container()
	mut mounts := []MountDefinition{}
	mut cap_add := []string{}
	mut security_opt := []string{}
	mut privileged := false
	mut init := false
	source_metadata := (base_image.config.labels.metadata or { []map[string]JsonValue{} }).clone()
	mut metadata_entries := []map[string]JsonValue{}
	// Every metadata value is expanded before any recognized property is read.
	for entry in source_metadata {
		mut expanded := map[string]JsonValue{}
		for key, original in entry {
			mut value := original.clone()
			manifest.substitute_nonremote_vars_in_value(mut value)!
			expanded[key] = value.clone()
		}
		metadata_entries << expanded.clone()
	}
	for entry in metadata_entries {
		if value := entry['mounts'] {
			if value is []json2.Any {
				for item in value {
					mount_value := JsonValue(clone_json_value(&item))
					if mount := mount_definition_from_metadata(&mount_value, mut host) {
						append_mount_with_target_override(mut mounts, mount)
					}
				}
			}
		}
		if value := entry['privileged'] {
			if value is bool {
				if value { privileged = true }
			}
		}
		if value := entry['init'] {
			if value is bool {
				if value { init = true }
			}
		}
		if value := entry['capAdd'] {
			if value is []json2.Any {
				for item in value { if item is string { push_unique_string(mut cap_add, item) } }
			}
		}
		if value := entry['securityOpt'] {
			if value is []json2.Any {
				for item in value {
					if item is string { push_unique_string(mut security_opt, item) }
				}
			}
		}
	}
	for feature in manifest.features {
		for mount in feature.mounts() { append_mount_with_target_override(mut mounts, mount) }
		if feature.is_privileged() { privileged = true }
		if feature.is_init() { init = true }
		for cap in feature.cap_add() { push_unique_string(mut cap_add, cap) }
		for option in feature.security_opt() { push_unique_string(mut security_opt, option) }
	}
	for mount in dev_container.mounts or { []MountDefinition{} } {
		append_mount_with_target_override(mut mounts, mount)
	}
	privileged = privileged || (dev_container.privileged or { false })
	init = init || (dev_container.init or { false })
	for cap in dev_container.cap_add or { []string{} } { push_unique_string(mut cap_add, cap) }
	for option in dev_container.security_opt or { []string{} } {
		push_unique_string(mut security_opt, option)
	}
	mut entrypoint_script := ?string(none)
	if dev_container.override_command_enabled() {
		mut lines := ['echo Container started', 'trap "exit 0" 15']
		for feature in manifest.features {
			if entrypoint := feature.entrypoint() { lines << entrypoint.clone() }
		}
		lines << 'exec "\$@"'
		lines << 'while sleep 1 & wait \$!; do :; done'
		entrypoint_script = lines.join('\n').trim_space()
	}
	mut container_env := map[string]string{}
	for entry in metadata_entries {
		if value := entry['containerEnv'] {
			if value is map[string]json2.Any {
				for key, item in value { if item is string { container_env[key] = item.clone() } }
			}
		}
	}
	if config_env := dev_container.container_env {
		for key, value in config_env { container_env[key] = value.clone() }
	}
	return DockerBuildResources{
		image:             base_image.clone()
		image_tag:         image_tag.clone()
		additional_mounts: mounts.clone()
		container_env:     container_env.clone()
		privileged:        privileged
		init:              init
		cap_add:           cap_add.clone()
		security_opt:      security_opt.clone()
		entrypoint_script: entrypoint_script
	}
}

pub fn (mut manifest DevContainerManifest) build_resources(mut host Host) !DevContainerBuildResources {
	manifest.bind_host(mut host)
	if manifest.config_status == .deserialized {
		host.errors << 'Dev container has not yet been parsed for variable expansion. Cannot yet build resources'
		return dc_error(.parse_failed, '')
	}
	dev_container := manifest.dev_container()
	build_type := dev_container.build_type()
	match build_type.kind {
		.image {
			built := manifest.build_docker_image(mut host)!
			has_features := if features := dev_container.features {
				features.len > 0
			} else {
				false
			}
			features_tag := if info := manifest.features_build_info {
				info.image_tag.clone()
			} else {
				build_type.image.clone()
			}
			uid_base_image := if has_features {
				features_tag.clone()
			} else {
				build_type.image.clone()
			}
			will_update_remote_user_uid := manifest.should_update_remote_user_uid(&built)!
			updated := manifest.update_remote_user_uid(built, uid_base_image, mut host)!
			image_tag := if has_features || will_update_remote_user_uid {
				features_tag.clone()
			} else {
				build_type.image.clone()
			}
			resources := manifest.build_merged_resources(updated, image_tag, mut host)!
			return DevContainerBuildResources{ kind: .docker, docker: resources.clone() }
		}
		.dockerfile {
			built := manifest.build_docker_image(mut host)!
			info := manifest.features_build_info or {
				host.errors << "Can't attempt to build update UID dockerfile before initial docker build"
				return dc_error(.parse_failed, '')
			}
			updated := manifest.update_remote_user_uid(built, info.image_tag, mut host)!
			resources := manifest.build_merged_resources(updated, info.image_tag, mut host)!
			return DevContainerBuildResources{ kind: .docker, docker: resources.clone() }
		}
		.docker_compose {
			host.logs << 'Using docker compose. Building extended compose files'
			resources := manifest.build_and_extend_compose_files(mut host)!
			return DevContainerBuildResources{ kind: .docker_compose, compose: resources.clone() }
		}
		.none { return dc_error(.parse_failed, '') }
	}
}
