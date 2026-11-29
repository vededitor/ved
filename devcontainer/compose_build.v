// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

pub fn (mut manifest DevContainerManifest) docker_compose_manifest(mut host Host) !DockerComposeResources {
	manifest.bind_host(mut host)
	if manifest.config_status != .variable_parsed {
		host.logs << 'Dev container has not yet been parsed for variable expansion. Cannot yet get docker compose files'
		return dc_error(.parse_failed, '')
	}
	config_snapshot := manifest.config.clone()
	files := config_snapshot.docker_compose_file or { return dc_error(.parse_failed, '') }
	mut resolved := []string{}
	for file in files {
		resolved << normalize_path(path_join(manifest.config_directory.clone(), file.clone()))
	}
	result := host.get_docker_compose_config(resolved.clone())!
	config := result.value or {
		host.logs << 'Output could not deserialize into DockerComposeConfig'
		return dc_error(.parse_failed, '')
	}
	return DockerComposeResources{ files: resolved.clone(), config: config.clone() }
}

pub fn (mut manifest DevContainerManifest) build_and_extend_compose_files(mut host Host) !DockerComposeResources {
	manifest.bind_host(mut host)
	if manifest.config_status != .variable_parsed {
		host.logs << 'Dev container has not yet been parsed for variable expansion. Cannot yet build from compose files'
		return dc_error(.parse_failed, '')
	}
	config := manifest.config.clone()
	info := compose_features_build_info(&manifest) or {
		host.logs << 'Cannot build and extend compose files: features build info is not yet constructed'
		return dc_error(.parse_failed, '')
	}
	mut resources := manifest.docker_compose_manifest(mut host)!
	supports_buildkit := manifest.supports_buildkit
	service_name, service := find_primary_service(&resources, &manifest)!
	mut built_image := DockerInspect{}
	mut built_tag := ''
	// The source tests Option::map(...).is_some(), so presence of a build
	// object selects this branch even when its dockerfile property is absent.
	if build := service.build {
		if !supports_buildkit { manifest.build_feature_content_image(mut host)! }
		context := build.context or { info.empty_context_dir.clone() }
		override := compose_feature_build_override(service_name.clone(), &info, context,
			'dev_container_auto_added_stage_label', supports_buildkit)
		manifest.write_compose_build_override(mut resources, override, mut host)!
		project := manifest.project_name(mut host)!
		services := compose_service_list(service_name.clone(), config.run_services)
		host.docker_compose_build(resources.files.clone(), project, services)!
		built_image = host.inspect(info.image_tag.clone())!
		built_tag = info.image_tag.clone()
	} else if image := service.image {
		mut has_features := false
		if features := config.features { has_features = features.len > 0 }
		if !has_features {
			built_image = host.inspect(image.clone())!
			built_tag = image.clone()
		} else {
			if !supports_buildkit { manifest.build_feature_content_image(mut host)! }
			override := compose_feature_build_override(service_name.clone(), &info, info.empty_context_dir.clone(), image.clone(), supports_buildkit)
			manifest.write_compose_build_override(mut resources, override, mut host)!
			project := manifest.project_name(mut host)!
			services := compose_service_list(service_name.clone(), config.run_services)
			host.docker_compose_build(resources.files.clone(), project, services)!
			built_image = host.inspect(info.image_tag.clone())!
			built_tag = info.image_tag.clone()
		}
	} else {
		host.logs << 'Docker compose must have either image or dockerfile defined'
		return dc_error(.parse_failed, '')
	}
	updated_image := manifest.update_remote_user_uid(built_image, built_tag.clone(), mut host)!
	merged := manifest.build_merged_resources(updated_image, built_tag, mut host)!
	mut network_service := ?string(none)
	if mode := service.network_mode {
		if mode.starts_with('service:') { network_service = mode['service:'.len..].clone() }
	}
	runtime_file := manifest.write_runtime_override_file(service_name, network_service, merged, mut host)!
	resources.files << runtime_file.clone()
	return resources
}

fn compose_features_build_info(manifest &DevContainerManifest) ?FeaturesBuildInfo {
	if info := manifest.features_build_info { return info.clone() }
	return none
}

fn compose_feature_build_override(service_name string, info &FeaturesBuildInfo, context string,
	base_image string, supports_buildkit bool) DockerComposeConfig {
	mut args := {
		'_DEV_CONTAINERS_BASE_IMAGE': base_image.clone()
		'_DEV_CONTAINERS_IMAGE_USER': 'root'
	}
	mut additional_contexts := ?map[string]string(none)
	if supports_buildkit {
		args['BUILDKIT_INLINE_CACHE'] = '1'
		additional_contexts = {
			'dev_containers_feature_content_source': info.features_content_dir.clone()
		}
	}
	service := DockerComposeService{
		image: info.image_tag.clone()
		build: DockerComposeServiceBuild{
			context:             context.clone()
			dockerfile:          info.dockerfile_path.clone()
			target:              'dev_containers_target_stage'
			args:                args.clone()
			additional_contexts: additional_contexts
		}
	}
	return DockerComposeConfig{
		services: {
			service_name.clone(): service.clone()
		}
	}
}

fn (mut manifest DevContainerManifest) write_compose_build_override(mut resources DockerComposeResources,
	config DockerComposeConfig, mut host Host) ! {
	manifest.bind_host(mut host)
	location := path_join(path_join(host.temp_directory.clone(), 'devcontainer-zed'), 'docker_compose_build.json')
	host.write_file(location.clone(), config.to_json()) or {
		host.logs << 'Error writing the runtime override file: ${err.msg()}'
		return dc_error(.filesystem, '')
	}
	resources.files << location.clone()
}
