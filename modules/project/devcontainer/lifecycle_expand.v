// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import log

// Byte offsets are supplied by the external Regex adapter for the exact Rust
// pattern (?:^|\s)(\w+)=. Its Unicode word classification must not be replaced
// with ASCII identifier matching. full_start includes the leading whitespace.
pub struct AssignmentMatch implements IClone {
pub mut:
	full_start int
	full_end   int
	key        string
}

pub struct HostAssignments implements IClone {
pub:
	values []AssignmentMatch
}

pub fn (mut host Host) regex_assignment_matches(text string) ![]AssignmentMatch {
	value := host.perform(HostRequest{
		operation:  'regex.dockerfile_args'
		text:       text.clone()
		parameters: {
			'pattern': r'(?:^|\s)(\w+)='
		}
	})!
	if value is HostAssignments { return value.values.clone() }
	return missing_reply('regex.dockerfile_args')
}

pub fn (mut manifest DevContainerManifest) expanded_dockerfile_content(mut host Host) !string {
	manifest.bind_host(mut host)
	dockerfile_path := manifest.dockerfile_location(mut host) or {
		log.error('Tried to expand dockerfile for an image-type config')
		return dc_error(.parse_failed, '')
	}
	config := manifest.dev_container()
	// Compose build arguments live on its primary service, rather than on
	// the devcontainer's build configuration.
	mut build_arguments := map[string]string{}
	if config.build_type().kind == .docker_compose {
		compose := manifest.docker_compose_manifest(mut host)!
		_, service := find_primary_service(&compose, &manifest)!
		if build := service.build {
			if values := build.args { build_arguments = values.clone() }
		}
	} else if build := config.build {
		if values := build.args { build_arguments = values.clone() }
	}
	contents := host.load_file(dockerfile_path) or {
		log.error('Failed to load Dockerfile: ${err}')
		return dc_error(.filesystem, '')
	}
	mut parsed_lines := []string{}
	mut inline_arguments := []Label{}
	for line in dockerfile_lines(contents) {
		mut parsed_line := line.clone()
		// Devcontainer/Compose overrides are applied first and therefore win.
		for key, value in build_arguments {
			parsed_line = expand_dockerfile_var(parsed_line, key.clone(), value.clone())
		}
		for argument in inline_arguments {
			parsed_line = expand_dockerfile_var(parsed_line, argument.key.clone(), argument.value.clone())
		}
		if parsed_line.starts_with('ARG ') {
			trimmed := dockerfile_trim(parsed_line[4..].clone())
			matches := host.regex_assignment_matches(trimmed.clone())!
			for index, capture in matches {
				value_end := if index + 1 < matches.len {
					matches[index + 1].full_start
				} else {
					trimmed.len
				}
				if capture.full_start < 0 || capture.full_end < capture.full_start || value_end < capture.full_end || value_end > trimmed.len {
					return dc_error(.parse_failed, 'Regex adapter returned invalid Dockerfile argument offsets')
				}
				raw_value := dockerfile_trim(trimmed[capture.full_end..value_end].clone())
				value := if raw_value.len > 1 && raw_value.starts_with('"') && raw_value.ends_with('"') {
					raw_value[1..raw_value.len - 1].clone()
				} else {
					raw_value.clone()
				}
				inline_arguments << Label{ key: capture.key.clone(), value: value.clone() }
			}
		}
		parsed_lines << parsed_line.clone()
	}
	return parsed_lines.join('\n')
}

pub fn (manifest &DevContainerManifest) calculate_context_dir(build ContainerBuild) string {
	if context := build.context {
		if path_is_absolute(context.clone()) { return context.clone() }
		return path_join(manifest.config_directory.clone(), context.clone())
	}
	return manifest.config_directory.clone()
}
