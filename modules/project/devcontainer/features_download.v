// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

pub fn (manifest &DevContainerManifest) copy_local_feature(feature_ref string, destination string, mut host Host) ! {
	manifest.bind_host(mut host)
	source_path := normalize_path(path_join(manifest.config_directory, feature_ref.clone()))
	is_directory := host.is_dir(source_path.clone()) or {
		host.errors << "Local feature directory '${feature_ref}' could not be checked at ${source_path}: ${err.msg()}"
		return dc_error(.resource_fetch_failed, err.msg())
	}
	if !is_directory {
		host.errors << "Local feature directory '${feature_ref}' not found at ${source_path}"
		return dc_error(.resource_fetch_failed, source_path.clone())
	}
	items := host.read_dir_items(source_path.clone()) or {
		host.errors << 'Failed to read local feature directory ${source_path}: ${err.msg()}'
		return dc_error(.filesystem, err.msg())
	}
	for item in items {
		relative := path_relative(source_path.clone(), item.path.clone()) or {
			host.errors << 'Failed to compute relative path for ${item.path}: ${err.msg()}'
			return dc_error(.filesystem, err.msg())
		}
		destination_path := path_join(destination.clone(), relative)
		if item.is_dir {
			host.create_dir(destination_path.clone()) or {
				host.errors << 'Failed to create directory ${destination_path}: ${err.msg()}'
				return dc_error(.filesystem, err.msg())
			}
		} else {
			content := host.load_bytes(item.path.clone()) or {
				host.errors << 'Failed to read file ${item.path}: ${err.msg()}'
				return dc_error(.filesystem, err.msg())
			}
			host.write(destination_path.clone(), content) or {
				host.errors << 'Failed to write file ${destination_path}: ${err.msg()}'
				return dc_error(.filesystem, err.msg())
			}
		}
	}
}

pub fn (mut manifest DevContainerManifest) download_feature_and_dockerfile_resources(mut host Host) ! {
	manifest.bind_host(mut host)
	if manifest.config_status == .deserialized {
		host.errors << 'Dev container has not yet been parsed for variable expansion. Cannot yet download resources'
		return dc_error(.parse_failed, '')
	}
	config := manifest.dev_container()
	root_image_tag := manifest.get_base_image_from_config(mut host)!
	root_image := host.inspect_image(root_image_tag)!
	temp_base := path_join(host.temp_directory, 'devcontainer-zed')
	timestamp := if host.now_unix_ms < 0 { i64(0) } else { host.now_unix_ms }
	features_content_dir := path_join(temp_base.clone(), 'container-features-${timestamp}')
	empty_context_dir := path_join(temp_base.clone(), 'empty-folder')
	host.create_dir(features_content_dir.clone()) or {
		host.errors << 'Failed to create features content dir: ${err.msg()}'
		return dc_error(.filesystem, err.msg())
	}
	host.create_dir(empty_context_dir.clone()) or {
		host.errors << 'Failed to create empty context dir: ${err.msg()}'
		return dc_error(.filesystem, err.msg())
	}
	dockerfile_path := path_join(features_content_dir.clone(), 'Dockerfile.extended')
	image_tag := manifest.generate_features_image_tag(dockerfile_path.clone())
	build_info := FeaturesBuildInfo{
		dockerfile_path:      dockerfile_path.clone()
		features_content_dir: features_content_dir.clone()
		empty_context_dir:    empty_context_dir.clone()
		build_image:          feature_optional_string(config.image)
		image_tag:            image_tag.clone()
	}
	features := (config.features or { map[string]FeatureOptions{} }).clone()
	container_user := get_container_user_from_config(&root_image, &manifest)!
	remote_user := get_remote_user_from_config(&root_image, &manifest)!
	builtin_env_content := '_CONTAINER_USER=${container_user}\n_REMOTE_USER=${remote_user}\n'
	builtin_env_path := path_join(build_info.features_content_dir.clone(), 'devcontainer-features.builtin.env')
	host.write(builtin_env_path, builtin_env_content.bytes()) or {
		host.errors << 'Failed to write builtin env file: ${err.msg()}'
		return dc_error(.filesystem, err.msg())
	}
	ordered_features := resolve_feature_order(features, config.override_feature_install_order)
	for index, ordered in ordered_features {
		feature_ref := ordered.reference.clone()
		options := ordered.options.clone()
		if options.kind == .boolean && !options.bool_value {
			host.logs << "Feature '${feature_ref}' is disabled (set to false), skipping"
			continue
		}
		feature_id := extract_feature_id(feature_ref.clone())
		consecutive_id := '${feature_id}_${index}'
		feature_dir := path_join(build_info.features_content_dir.clone(), consecutive_id.clone())
		host.create_dir(feature_dir.clone()) or {
			host.errors << 'Failed to create feature directory for ${feature_ref}: ${err.msg()}'
			return dc_error(.filesystem, err.msg())
		}
		if is_local_feature_ref(feature_ref.clone()) {
			manifest.copy_local_feature(feature_ref.clone(), feature_dir.clone(), mut host)!
		} else {
			oci_ref := parse_oci_feature_ref(feature_ref.clone()) or {
				host.errors << "Feature '${feature_ref}' is not a supported OCI feature reference"
				return dc_error(.parse_failed, feature_ref.clone())
			}
			token := host.get_oci_token(oci_ref.registry.clone(), oci_ref.path.clone()) or {
				host.errors << "Failed to get OCI token for feature '${feature_ref}': ${err.msg()}"
				return dc_error(.resource_fetch_failed, err.msg())
			}
			oci_manifest := host.get_oci_manifest(oci_ref.registry.clone(), oci_ref.path.clone(), token.clone(), oci_ref.version.clone()) or {
				host.errors << "Failed to fetch OCI manifest for feature '${feature_ref}': ${err.msg()}"
				return dc_error(.resource_fetch_failed, err.msg())
			}
			if oci_manifest.layers.len == 0 {
				host.errors << "OCI manifest for feature '${feature_ref}' contains no layers"
				return dc_error(.resource_fetch_failed, feature_ref.clone())
			}
			host.download_oci_tarball(token, oci_ref.registry.clone(), oci_ref.path.clone(), oci_manifest.layers[0].digest.clone(),
				'application/vnd.devcontainers.layer.v1+tar', feature_dir.clone())!
		}
		feature_json_path := path_join(feature_dir.clone(), 'devcontainer-feature.json')
		if !(host.is_file(feature_json_path.clone()) or {
			return dc_error(.resource_fetch_failed, err.msg())
		}) {
			host.errors << 'No devcontainer-feature.json found in ${feature_json_path}, no defaults to apply'
			return dc_error(.resource_fetch_failed, feature_json_path.clone())
		}
		contents := host.load(feature_json_path) or {
			host.errors << 'error reading devcontainer-feature.json: ${err.msg()}'
			return dc_error(.filesystem, err.msg())
		}
		contents_parsed := manifest.parse_nonremote_vars_for_content(contents, mut host)!
		feature_json := host.parse_feature_json(contents_parsed) or {
			host.errors << 'Failed to parse devcontainer-feature.json: ${err.msg()}'
			return dc_error(.resource_fetch_failed, err.msg())
		}
		feature_manifest := FeatureManifest.new_feature(consecutive_id, feature_ref.clone(), feature_dir.clone(), feature_json)
		host.logs << "Prepared feature content for '${feature_ref}'"
		env_content := feature_manifest.write_feature_env(&options, mut host)!
		wrapper_content := generate_install_wrapper(feature_ref.clone(), feature_id, env_content, mut host)!
		host.write(path_join(feature_manifest.file_path.clone(), 'devcontainer-features-install.sh'), wrapper_content.bytes()) or {
			host.errors << 'Failed to write install wrapper for ${feature_ref}: ${err.msg()}'
			return dc_error(.filesystem, err.msg())
		}
		manifest.features << feature_manifest.clone()
	}
	// Phase 3 uses the inflated feature manifests, after all content is prepared.
	is_compose := config.build_type().kind == .docker_compose
	use_buildkit := manifest.supports_buildkit || !is_compose
	mut dockerfile_base_content := ?string(none)
	if location := manifest.dockerfile_location(mut host) {
		if content := host.load(location.clone()) {
			dockerfile_base_content = content.clone()
		} else {
			host.errors << err.msg()
		}
	}
	mut build_target := ?string(none)
	if is_compose {
		compose := manifest.docker_compose_manifest(mut host)!
		_, service := find_primary_service(&compose, &manifest)!
		if build := service.build { build_target = feature_optional_string(build.target) }
	} else if build := config.build {
		build_target = feature_optional_string(build.target)
	}
	mut dockerfile_content := ''
	if content := dockerfile_base_content {
		dockerfile_content = dockerfile_inject_alias(content, 'dev_container_auto_added_stage_label', build_target)
	}
	extended_content := manifest.generate_dockerfile_extended(container_user, remote_user, dockerfile_content, use_buildkit)
	host.write(build_info.dockerfile_path.clone(), extended_content.bytes()) or {
		host.errors << 'Failed to write Dockerfile.extended: ${err.msg()}'
		return dc_error(.filesystem, err.msg())
	}
	host.logs << 'Features build resources written to ${build_info.features_content_dir}'
	manifest.root_image = root_image.clone()
	manifest.features_build_info = build_info.clone()
}

fn feature_optional_string(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}
