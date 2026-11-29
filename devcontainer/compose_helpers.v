// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import encoding.utf8

pub fn find_primary_service(resources &DockerComposeResources, manifest &DevContainerManifest) !(string, DockerComposeService) {
	name := manifest.config.service or { return dc_error(.parse_failed, '') }
	service := resources.config.services[name] or { return dc_error(.parse_failed, '') }
	return name.clone(), service.clone()
}

// An explicitly empty runServices still selects the primary service. Absent
// runServices lets Compose select every service. Repeated additional names are
// intentionally preserved, matching the source's filter rather than a set.
pub fn compose_service_list(main_service_name string, run_services ?[]string) ?[]string {
	requested := run_services or { return none }
	mut services := [main_service_name.clone()]
	for service in requested { if service != main_service_name { services << service.clone() } }
	return services
}

pub fn resolve_compose_dockerfile(compose_file string, context ?string, dockerfile string) ?string {
	if path_is_absolute(dockerfile) { return dockerfile.clone() }
	compose_directory := path_parent(compose_file) or { return none }
	mut context_directory := compose_directory.clone()
	if value := context {
		context_directory = if path_is_absolute(value) {
			value.clone()
		} else {
			normalize_path(path_join(compose_directory, value))
		}
	}
	return path_join(context_directory, dockerfile)
}

pub fn escape_regex_chars(input string) string {
	mut output := ''
	for character in input.runes() {
		if character in [rune(`.`), `*`, `+`, `?`, `^`, `$`, `{`, `}`, `(`, `)`, `|`, `[`, `]`,
			`\\`] {
			output += '\\'
		}
		output += character.str()
	}
	return output
}

pub fn sanitize_compose_project_name(input string) string {
	mut output := ''
	for lower in unicode_lowercase(input).runes() {
		if (lower >= `a` && lower <= `z`) || (lower >= `0` && lower <= `9`) || lower in [
			rune(`-`),
			`_`,
		] {
			output += lower.str()
		}
	}
	return output
}

pub fn derive_project_name(local_environment &map[string]string, workspace_dotenv_contents ?string,
	compose_config_name ?string, compose_name_explicitly_declared bool, first_compose_file ?string,
	workspace_root string, workspace_fallback string) string {
	if name := local_environment['COMPOSE_PROJECT_NAME'] {
		if name.len > 0 { return sanitize_compose_project_name(name.clone()) }
	}
	if contents := workspace_dotenv_contents {
		if name := parse_dotenv_compose_project_name(contents) {
			if name.len > 0 { return sanitize_compose_project_name(name) }
		}
	}
	if name := compose_config_name {
		if name.len > 0 && compose_name_explicitly_declared {
			return sanitize_compose_project_name(name)
		}
	}
	mut compose_directory := ?string(none)
	if file := first_compose_file { compose_directory = path_parent(file) }
	canonical_directory := normalize_path(path_join(workspace_root, '.devcontainer'))
	mut raw := '${workspace_fallback}_devcontainer'
	if directory := compose_directory {
		if directory != canonical_directory {
			raw = path_file_name(directory) or { workspace_fallback.clone() }
		}
	}
	return sanitize_compose_project_name(raw)
}

pub fn is_missing_file_error(failure IError) bool {
	if failure is HostIoError { return failure.kind in [.not_found, .is_a_directory] }
	return false
}

fn compose_trim_start(text string) string {
	mut offset := 0
	for character in text.runes() {
		if !utf8.is_space(character) { break }
		offset += character.str().len
	}
	return text[offset..].clone()
}

fn compose_trim(text string) string {
	trimmed := compose_trim_start(text)
	mut end := trimmed.len
	for character in trimmed.runes().reverse() {
		if !utf8.is_space(character) { break }
		end -= character.str().len
	}
	return trimmed[..end].clone()
}

pub fn parse_dotenv_compose_project_name(contents string) ?string {
	// Rust str::lines splits LF/CRLF, while V split_into_lines also splits a
	// bare CR. Splitting LF here keeps bare CR inside a dotenv value intact.
	for line in contents.split('\n') {
		trimmed := compose_trim_start(line)
		if trimmed.starts_with('#') { continue }
		if trimmed.starts_with('COMPOSE_PROJECT_NAME=') {
			return compose_trim(trimmed['COMPOSE_PROJECT_NAME='.len..].clone())
		}
	}
	return none
}

// The YAML library is external. Its adapter parses all supported YAML styles
// and returns keys only from a mapping in the first document; errors or a
// non-mapping first document mean no explicit name, as in the Rust match.
pub fn compose_fragment_declares_name(contents string, mut host Host) bool {
	keys := host.yaml_root_mapping_keys(contents) or { return false }
	return 'name' in keys
}
