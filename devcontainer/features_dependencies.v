// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2

// Small value-only dependencies from features.rs. IO remains in Host; these
// helpers retain the exact feature metadata/environment construction locally.
pub fn FeatureManifest.new_feature(consecutive_id string, user_feature_id string, file_path string, feature_json FeatureJson) FeatureManifest {
	return FeatureManifest{ consecutive_id: consecutive_id, user_feature_id: user_feature_id, file_path: file_path, feature_json: feature_json }
}

fn feature_option_to_env(value &json2.Any) string {
	if value is string { return value.clone() }
	if value is []json2.Any {
		mut entries := []string{}
		for entry in value { entries << feature_option_to_env(&entry) }
		return entries.join(',')
	}
	return feature_option_json(value)
}

// Feature option objects retain insertion order in the environment. json2
// sorts map keys, so encode the members in order and delegate scalar escaping.
fn feature_option_json(value &json2.Any) string {
	match value {
		map[string]json2.Any {
			mut entries := []string{cap: value.len}
			for key, child in value {
				entries << json2.encode(key) + ':' + feature_option_json(&child)
			}
			return '{' + entries.join(',') + '}'
		}
		[]json2.Any {
			mut entries := []string{cap: value.len}
			for child in value { entries << feature_option_json(&child) }
			return '[' + entries.join(',') + ']'
		}
		else { return value.json_str() }
	}
}

// The optional default is read through a borrow and the environment string
// owns its storage independently of the option definition.
fn (definition &FeatureOptionDefinition) serialize_default() ?string {
	if value := definition.default_value {
		return feature_option_to_env(&value)
	}
	return none
}

pub fn (feature &FeatureManifest) owned_file_path() string {
	return feature.file_path.clone()
}

pub fn (feature &FeatureManifest) container_env() map[string]string {
	if env := feature.feature_json.container_env { return env.clone() }
	return map[string]string{}
}

pub fn (feature &FeatureManifest) generate_dockerfile_env() string {
	env := feature.container_env()
	mut keys := env.keys()
	keys.sort()
	mut result := ''
	for key in keys { result += 'ENV ${key}=${env[key]}\n' }
	return result
}

// Merges user options from devcontainer.json with default options defined in this feature manifest
pub fn (feature &FeatureManifest) generate_merged_env(options &FeatureOptions) map[string]string {
	mut result := map[string]string{}
	for key, definition in feature.feature_json.options {
		if value := definition.serialize_default() {
			result[safe_id_upper(key)] = value
		}
	}
	match options.kind {
		.boolean {}
		.string_value { result['VERSION'] = options.string_value.clone() }
		.options {
			for key, value in options.options {
				result[safe_id_upper(key)] = feature_option_to_env(&value)
			}
		}
	}
	return result
}

pub fn (feature &FeatureManifest) write_feature_env(options &FeatureOptions, mut host Host) !string {
	env := feature.generate_merged_env(options)
	mut keys := env.keys()
	keys.sort()
	mut content := ''
	for key in keys { content += '${key}=${env[key]}\n' }
	host.write(path_join(feature.file_path, 'devcontainer-features.env'), content.bytes()) or {
		host.errors << 'error writing devcontainer feature environment: ${err.msg()}'
		return dc_error(.filesystem, err.msg())
	}
	return content
}

pub fn (feature &FeatureManifest) mounts() []MountDefinition {
	if mounts := feature.feature_json.mounts { return mounts.clone() }
	return []MountDefinition{}
}

pub fn (feature &FeatureManifest) is_init() bool { return feature.feature_json.init or { false } }

pub fn (feature &FeatureManifest) is_privileged() bool {
	return feature.feature_json.privileged or { false }
}

pub fn (feature &FeatureManifest) entrypoint() ?string {
	if entrypoint := feature.feature_json.entrypoint { return entrypoint.clone() }
	return none
}

pub fn (feature &FeatureManifest) cap_add() []string {
	if caps := feature.feature_json.cap_add { return caps.clone() }
	return []string{}
}

pub fn (feature &FeatureManifest) security_opt() []string {
	if options := feature.feature_json.security_opt { return options.clone() }
	return []string{}
}

fn feature_json_strings(values []string) []json2.Any {
	mut result := []json2.Any{}
	for value in values { result << json2.Any(value.clone()) }
	return result
}

fn feature_mount_json(mount &MountDefinition) json2.Any {
	mut result := map[string]json2.Any{}
	result['source'] = if source := mount.source {
		json2.Any(source.clone())
	} else {
		json2.Any(json2.null)
	}
	result['target'] = json2.Any(mount.target.clone())
	result['type'] = if kind := mount.mount_type {
		json2.Any(kind.clone())
	} else {
		json2.Any(json2.null)
	}
	if mount.read_only { result['read_only'] = json2.Any(true) }
	return json2.Any(result.clone())
}

fn feature_insert_optional_json(mut entry map[string]json2.Any, key string, value ?json2.Any) {
	if item := value {
		if item !is json2.Null { entry[key] = clone_json_value(&item) }
	}
}

pub fn (feature &FeatureManifest) build_metadata_entry() map[string]json2.Any {
	mut entry := map[string]json2.Any{}
	entry['id'] = json2.Any(feature.user_feature_id.clone())
	if feature.is_init() { entry['init'] = json2.Any(true) }
	if feature.is_privileged() { entry['privileged'] = json2.Any(true) }
	caps := feature.cap_add()
	if caps.len > 0 { entry['capAdd'] = json2.Any(feature_json_strings(caps)) }
	options := feature.security_opt()
	if options.len > 0 { entry['securityOpt'] = json2.Any(feature_json_strings(options)) }
	if value := feature.entrypoint() { entry['entrypoint'] = json2.Any(value.clone()) }
	mounts := feature.mounts()
	if mounts.len > 0 {
		mut values := []json2.Any{}
		for mount in mounts { values << feature_mount_json(&mount) }
		entry['mounts'] = json2.Any(values.clone())
	}
	feature_insert_optional_json(mut entry, 'customizations', feature.feature_json.customizations)
	feature_insert_optional_json(mut entry, 'onCreateCommand', feature.feature_json.on_create_command)
	feature_insert_optional_json(mut entry, 'updateContentCommand', feature.feature_json.update_content_command)
	feature_insert_optional_json(mut entry, 'postCreateCommand', feature.feature_json.post_create_command)
	feature_insert_optional_json(mut entry, 'postStartCommand', feature.feature_json.post_start_command)
	feature_insert_optional_json(mut entry, 'postAttachCommand', feature.feature_json.post_attach_command)
	return entry
}
