// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2

pub fn expand_dockerfile_var(input string, key string, value string) string {
	line := input.replace('\${' + key + '}', value)
	pattern := '\$' + key
	mut result := ''
	mut remaining := line.clone()
	for {
		index := remaining.index(pattern) or { break }
		result += remaining[..index]
		after := remaining[index + pattern.len..].clone()
		characters := after.runes()
		if characters.len > 0 && (is_unicode_alphanumeric(characters[0]) || characters[0] == `_`) {
			result += '\$'
			remaining = remaining[index + 1..].clone()
		} else {
			result += value
			remaining = after.clone()
		}
	}
	return result + remaining
}

pub fn extract_feature_id(feature_ref string) string {
	mut without_version := feature_ref.clone()
	at := feature_ref.last_index('@') or { -1 }
	if at >= 0 {
		without_version = feature_ref[..at].clone()
	} else {
		slash := feature_ref.last_index('/') or { -1 }
		colon := feature_ref.last_index(':') or { -1 }
		if slash >= 0 && colon > slash { without_version = feature_ref[..colon].clone() }
	}
	index := without_version.last_index('/') or { -1 }
	return without_version[index + 1..].clone()
}

pub fn is_local_feature_ref(feature_ref string) bool {
	return feature_ref.starts_with('./') || feature_ref.starts_with('../')
}

pub fn get_ent_passwd_shell_command(user string) string {
	shell := user.replace('\\', '\\\\').replace("'", "\\'")
	pattern := escape_regex_chars(user.clone()).replace("'", "\\'")
	return " (command -v getent >/dev/null 2>&1 && getent passwd '${shell}' || grep -E '^${pattern}|^[^:]*:[^:]*:${pattern}:' /etc/passwd || true)"
}

pub fn push_unique_string(mut values []string, value string) {
	if value !in values { values << value.clone() }
}

pub fn append_mount_with_target_override(mut mounts []MountDefinition, mount MountDefinition) {
	mut retained := []MountDefinition{}
	for item in mounts { if item.target != mount.target { retained << item.clone() } }
	retained << mount.clone()
	mounts = retained.clone()
}

pub fn mount_definition_from_metadata(value &JsonValue, mut host Host) ?MountDefinition {
	if value is string {
		return MountDefinition.parse(value.clone()) or {
			host.warnings << 'Skipping image metadata mount: ${err}'
			return none
		}
	}
	if object := json_map(value) {
		mut source := ?string(none)
		for key in ['source', 'src'] {
			if raw := object[key] {
				source = json_string_value(&raw)
				break
			}
		}
		mut target := ?string(none)
		for key in ['target', 'dst', 'destination'] {
			if raw := object[key] {
				target = json_string_value(&raw)
				break
			}
		}
		actual_target := target or { return none }
		mut kind := ?string(none)
		if raw := object['type'] { kind = json_string_value(&raw) }
		return MountDefinition{ source: source, target: actual_target.clone(), mount_type: kind }
	}
	return none
}

pub fn escape_compose_interpolation(value string) string { return value.replace('\$', '\$\$') }

pub fn shell_single_quote(value string) string { return "'" + value.replace("'", "'\\''") + "'" }

pub fn command_to_shell_string(command &Command) string {
	mut parts := [command.program.clone()]
	parts << command.arguments.clone()
	return parts.join(' ')
}

pub fn build_devcontainer_metadata_entry(value &JsonValue) map[string]JsonValue {
	properties := ['onCreateCommand', 'updateContentCommand', 'postCreateCommand', 'postStartCommand',
		'postAttachCommand', 'waitFor', 'customizations', 'mounts', 'containerEnv', 'containerUser',
		'init', 'privileged', 'capAdd', 'securityOpt', 'remoteUser', 'userEnvProbe', 'remoteEnv',
		'overrideCommand', 'portsAttributes', 'otherPortsAttributes', 'forwardPorts', 'shutdownAction',
		'updateRemoteUserUID', 'hostRequirements']
	mut result := map[string]JsonValue{}
	if object := json_map(value) {
		for key, entry in object {
			if key in properties && entry !is json2.Null { result[key] = entry.clone() }
		}
	}
	return result
}

pub fn MountDefinition.parse(value string) !MountDefinition {
	mut mount := MountDefinition{}
	mut target := ?string(none)
	mut quoted := false
	mut start := 0
	mut fields := []string{}
	for index, byte in value {
		if byte == `"` { quoted = !quoted }
		if byte == `,` && !quoted {
			fields << value[start..index].clone()
			start = index + 1
		}
	}
	fields << value[start..].clone()
	for original in fields {
		part := dockerfile_trim(original.clone())
		if part.len == 0 { continue }
		field := if part.len >= 2 && part.starts_with('"') && part.ends_with('"') {
			part[1..part.len - 1].replace('""', '"')
		} else {
			part.clone()
		}
		index := field.index('=') or { -1 }
		key := if index >= 0 {
			dockerfile_trim(field[..index].clone()).to_lower()
		} else {
			field.to_lower()
		}
		field_value := if index >= 0 { dockerfile_trim(field[index + 1..].clone()) } else { '' }
		match key {
			'source', 'src' {
				if index >= 0 {
					mount.source = field_value.clone()
				} else {
					mount.options << part.clone()
				}
			}
			'target', 'dst', 'destination' {
				if index >= 0 {
					target = field_value.clone()
				} else {
					mount.options << part.clone()
				}
			}
			'type' {
				if index >= 0 {
					mount.mount_type = field_value.clone()
				} else {
					mount.options << part.clone()
				}
			}
			'readonly', 'ro' {
				mount.read_only = !(index >= 0 && field_value in ['0', 'f', 'F', 'false', 'False',
					'FALSE'])
			}
			else { mount.options << part.clone() }
		}
	}
	if quoted { return error('mount string has an unbalanced quote: ${value}') }
	mount.target = target or { return error("mount string missing 'target': ${value}") }
	return mount
}

pub fn (mount &MountDefinition) to_string() string {
	mut kind := 'volume'
	if value := mount.mount_type {
		kind = value.clone()
	} else if source := mount.source {
		if source.starts_with('/') || source.starts_with('\\\\') || (source.len >= 3 && source[1] == `:` && source[2] in [
			`\\`,
			`/`,
		]) {
			kind = 'bind'
		}
	}
	mut result := 'type=' + kind
	if source := mount.source { result += ',' + quoted_mount_field('source=' + source) }
	result += ',' + quoted_mount_field('target=' + mount.target)
	if mount.read_only { result += ',readonly' }
	mut has_consistency := false
	for option in mount.options {
		result += ',' + option
		trimmed := option.trim('"')
		if index := trimmed.index('=') {
			if dockerfile_trim(trimmed[..index].clone()).to_lower() == 'consistency' {
				has_consistency = true
			}
		}
	}
	if !has_consistency { result += ',consistency=cached' }
	return result
}

fn quoted_mount_field(field string) string {
	if field.contains_any(',"\n\r') { return '"' + field.replace('"', '""') + '"' }
	return field.clone()
}
