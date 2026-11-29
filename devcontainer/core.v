// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2
import encoding.utf8

pub const default_remote_project_dir = '/workspaces'

pub struct Label implements IClone {
pub mut:
	key   string
	value string
}

// A manifest retains its own service identities just as the Rust Arc fields do.
// Rebind before every operational entry point so one Host can serve multiple
// manifests sequentially without routing an older manifest to newer services.
fn (manifest &DevContainerManifest) bind_host(mut host Host) {
	host.fs_id = manifest.fs_id
	host.http_client_id = manifest.http_client_id
	host.docker_client_id = manifest.docker_client_id
	host.command_runner_id = manifest.command_runner_id
}

pub fn DevContainerManifest.new_manifest(context DevContainerContext, environment map[string]string, docker_client_id u64, command_runner_id u64, local_config DevContainerConfig, local_project_path string, mut host Host) !DevContainerManifest {
	$if !ownership ? {
		$compile_error('Build devcontainer with V -ownership')
	}
	host.fs_id = context.fs_id
	host.http_client_id = context.http_client_id
	host.docker_client_id = docker_client_id
	host.command_runner_id = command_runner_id
	config_path := path_join(local_project_path.clone(), local_config.config_path.clone())
	host.logs << 'parsing devcontainer json found in ${config_path}'
	contents := host.load(config_path.clone()) or {
		host.errors << 'Unable to read devcontainer contents: ${err}'
		return dc_error(.parse_failed, '')
	}
	config := host.deserialize_devcontainer_json(contents.clone())!
	directory := path_parent(config_path.clone()) or {
		host.errors << 'Dev container file should be in a directory'
		return dc_error(.not_in_valid_project, '')
	}
	file_name := path_file_name(config_path.clone()) or {
		host.errors << 'Dev container file has no file name, or is invalid unicode'
		return dc_error(.parse_failed, '')
	}
	if !utf8.validate_str(file_name) {
		host.errors << 'Dev container file has no file name, or is invalid unicode'
		return dc_error(.parse_failed, '')
	}
	return DevContainerManifest{ http_client_id: context.http_client_id, fs_id: context.fs_id, docker_client_id: docker_client_id, command_runner_id: command_runner_id, raw_config: contents.clone(), config: config.clone(), config_status: .deserialized, local_project_directory: local_project_path.clone(), local_environment: environment.clone(), config_directory: directory.clone(), file_name: file_name.clone(), platform: host.platform.clone(), docker_cli: host.docker_cli.clone(), supports_buildkit: host.supports_compose_buildkit }
}

pub fn (manifest &DevContainerManifest) devcontainer_id() string {
	mut labels := manifest.identifying_labels()
	labels.sort_with_compare(fn (a &Label, b &Label) int { return compare_strings(a.key, b.key) })
	mut values := []string{}
	for label in labels {
		values << label.key.clone()
		values << label.value.clone()
	}
	return '${rust_hash_strings(values):016x}'
}

pub fn (manifest &DevContainerManifest) identifying_labels() []Label {
	return [
		Label{ key: 'devcontainer.local_folder', value: normalize_label_path(manifest.local_project_directory.clone(), manifest.platform == 'windows') },
		Label{ key: 'devcontainer.config_file', value: normalize_label_path(manifest.config_file(), manifest.platform == 'windows') },
	]
}

pub fn (manifest &DevContainerManifest) parse_nonremote_vars_for_content(content string, mut host Host) !JsonValue {
	manifest.bind_host(mut host)
	mut value := host.deserialize_devcontainer_json_to_value(content)!
	manifest.substitute_nonremote_vars_in_value(mut value)!
	return value
}

pub fn (manifest &DevContainerManifest) substitute_nonremote_vars_in_value(mut value JsonValue) ! {
	value = manifest.substituted_json_value(&value)!
}

fn (manifest &DevContainerManifest) substituted_json_value(value &JsonValue) !JsonValue {
	match value {
		string {
			// Preserve Rust's sequential replacement order; introduced placeholders
			// are seen only by the replacement passes that follow them.
			local_base := manifest.local_workspace_base_name()!
			text := value.replace('\${devcontainerId}', manifest.devcontainer_id()).replace('\${containerWorkspaceFolderBasename}', manifest.remote_workspace_base_name() or { '' }).replace('\${localWorkspaceFolderBasename}', local_base).replace('\${containerWorkspaceFolder}', (manifest.remote_workspace_folder() or { '' }).replace('\\', '/')).replace('\${localWorkspaceFolder}', manifest.local_workspace_folder().replace('\\', '/'))
			return JsonValue(DevContainerManifest.replace_environment_variables(text, 'localEnv', manifest.local_environment))
		}
		[]json2.Any {
			mut result := []json2.Any{}
			for child in value { result << manifest.substituted_json_value(&child)! }
			return JsonValue(result)
		}
		map[string]json2.Any {
			mut result := map[string]json2.Any{}
			for key, child in value { result[key] = manifest.substituted_json_value(&child)! }
			return JsonValue(result)
		}
		else { return value.clone() }
	}
}

pub fn (mut manifest DevContainerManifest) parse_nonremote_vars(mut host Host) ! {
	manifest.bind_host(mut host)
	value := manifest.parse_nonremote_vars_for_content(manifest.raw_config.clone(), mut host)!
	manifest.config = host.deserialize_devcontainer_json_from_value(value)!
	manifest.config_status = .variable_parsed
}

pub fn (manifest &DevContainerManifest) runtime_remote_env(container_env map[string]string) !map[string]string {
	mut merged := container_env.clone()
	merged.delete('HOME')
	if values := manifest.config.remote_env {
		for key, value in values {
			merged[key] = DevContainerManifest.replace_environment_variables(value.clone(), 'containerEnv', container_env.clone())
		}
	}
	return merged
}

pub fn DevContainerManifest.replace_environment_variables(input string, environment_source string, environment map[string]string) string {
	mut original := input.clone()
	mut replaced := ''
	prefix := '\${' + environment_source + ':'
	for {
		start := original.index(prefix) or { break }
		name_start := start + prefix.len
		suffix := original[name_start..].index('}') or { break }
		end := name_start + suffix
		colon := original[name_start..end].index(':') or { -1 }
		name_end := if colon >= 0 { name_start + colon } else { end }
		default_start := if colon >= 0 { name_end + 1 } else { end }
		name := original[name_start..name_end].clone()
		if name.len == 0 {
			replaced += original[..end + 1]
			original = original[end + 1..].clone()
			continue
		}
		replaced += original[..start]
		if replacement := environment[name] {
			replaced += replacement
		} else {
			replaced += original[default_start..end]
		}
		original = original[end + 1..].clone()
	}
	return replaced + original
}

pub fn (manifest &DevContainerManifest) config_file() string {
	return path_join(manifest.config_directory.clone(), manifest.file_name.clone())
}

pub fn (manifest &DevContainerManifest) dev_container() DevContainer {
	return manifest.config.clone()
}

pub fn (manifest &DevContainerManifest) local_workspace_folder() string {
	return manifest.local_project_directory.clone()
}

pub fn (manifest &DevContainerManifest) local_workspace_base_name() !string {
	return path_file_name(manifest.local_project_directory.clone()) or { return dc_error(.parse_failed, '') }
}

pub fn (manifest &DevContainerManifest) remote_workspace_folder() !string {
	// Rust Option::or evaluates the default eagerly, even for Some(folder).
	local_base := manifest.local_workspace_base_name()!
	if folder := manifest.config.workspace_folder { return folder.clone() }
	return default_remote_project_dir + '/' + local_base
}

pub fn (manifest &DevContainerManifest) remote_workspace_base_name() !string {
	folder := manifest.remote_workspace_folder()!
	return path_file_name(folder) or { return dc_error(.parse_failed, '') }
}

pub fn (manifest &DevContainerManifest) remote_workspace_mount() !MountDefinition {
	if mount := manifest.config.workspace_mount { return mount.clone() }
	name := manifest.local_workspace_base_name()!
	return MountDefinition{ source: manifest.local_workspace_folder(), target: default_remote_project_dir + '/' + name }
}

pub fn (manifest &DevContainerManifest) extension_ids() []string {
	if value := manifest.config.customizations { return value.zed.extensions.clone() }
	return []string{}
}

pub fn (image &DockerInspect) is_running() bool {
	if state := image.state { return state.running }
	return false
}

pub fn (mut manifest DevContainerManifest) dockerfile_location(mut host Host) ?string {
	manifest.bind_host(mut host)
	build_type := manifest.config.build_type()
	match build_type.kind {
		.dockerfile {
			return path_join(manifest.config_directory.clone(), build_type.build.dockerfile.clone())
		}
		.docker_compose {
			resources := manifest.docker_compose_manifest(mut host) or { return none }
			_, service := find_primary_service(&resources, &manifest) or { return none }
			if build := service.build {
				if dockerfile := build.dockerfile {
					if resources.files.len > 0 {
						return resolve_compose_dockerfile(resources.files[0].clone(), build.context, dockerfile)
					}
				}
			}
			return none
		}
		else { return none }
	}
}

pub fn (manifest &DevContainerManifest) generate_features_image_tag(dockerfile_build_path string) string {
	name := if source := manifest.config.name { safe_id_lower(source.clone()) } else { 'zed-dc' }
	mut prefix := name.clone()
	if name.len >= 6 && (name.len == 6 || name[6] & 0xc0 != 0x80) { prefix = name[..6].clone() }
	mut runes := prefix.runes()
	for runes.len > 0 && !is_unicode_alphanumeric(runes[0]) { runes.delete(0) }
	for runes.len > 0 && !is_unicode_alphanumeric(runes.last()) { runes.delete_last() }
	return '${runes.string()}-${rust_hash_strings([dockerfile_build_path]):x}-features'
}

pub fn (mut manifest DevContainerManifest) get_base_image_from_config(mut host Host) !string {
	manifest.bind_host(mut host)
	kind := manifest.config.build_type()
	match kind.kind {
		.image { return kind.image.clone() }
		.dockerfile {
			contents := manifest.expanded_dockerfile_content(mut host)!
			return image_from_dockerfile(contents, kind.build.target) or {
				host.errors << 'Unable to find base image in Dockerfile'
				return dc_error(.parse_failed, '')
			}
		}
		.docker_compose {
			resources := manifest.docker_compose_manifest(mut host)!
			_, service := find_primary_service(&resources, &manifest)!
			if build := service.build {
				if build.dockerfile != none {
					contents := manifest.expanded_dockerfile_content(mut host)!
					return image_from_dockerfile(contents, build.target) or {
						host.errors << 'Unable to find base image in Dockerfile'
						return dc_error(.parse_failed, '')
					}
				}
			}
			if image := service.image { return image.clone() }
			host.errors << 'No valid base image found in docker-compose configuration'
			return dc_error(.parse_failed, '')
		}
		.none {
			host.errors << 'Not a valid devcontainer config for build'
			return dc_error(.not_in_valid_project, '')
		}
	}
}

pub fn (mut manifest DevContainerManifest) run_dev_container(resources DevContainerBuildResources, mut host Host) !DevContainerUp {
	manifest.bind_host(mut host)
	if manifest.config_status != .variable_parsed {
		host.errors << 'Variables have not been parsed; cannot proceed with running the dev container'
		return dc_error(.parse_failed, '')
	}
	running := if resources.kind == .docker_compose {
		manifest.run_docker_compose(resources.compose, mut host)!
	} else {
		manifest.run_docker_image(resources.docker, mut host)!
	}
	user := get_remote_user_from_config(&running, &manifest)!
	folder := manifest.remote_workspace_folder()!
	environment := manifest.runtime_remote_env(running.config.env_as_map()!)!
	mut started := ?string(none)
	if state := running.state {
		if time := state.started_at { started = time.clone() }
	}
	return DevContainerUp{ container_id: running.id.clone(), remote_user: user, remote_workspace_folder: folder, extension_ids: manifest.extension_ids(), remote_env: environment, started_at: started }
}
