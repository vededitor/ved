// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

pub const features_container_temp_dest_folder = '/tmp/dev-container-features'

// The literal fragments below are translated directly from the source's format
// strings. Concatenation never reinterprets placeholders inside caller values.
pub fn (feature &FeatureManifest) generate_dockerfile_feature_layer(use_buildkit bool, dest string) string {
	id := feature.consecutive_id.clone()
	if use_buildkit {
		return '\nRUN --mount=type=bind,from=dev_containers_feature_content_source,source=./' +
			id +
			',target=/tmp/build-features-src/' +
			id +
			' \\\ncp -ar /tmp/build-features-src/' +
			id +
			' ' +
			dest +
			' \\\n&& chmod -R 0755 ' +
			dest +
			'/' +
			id +
			' \\\n&& cd ' +
			dest +
			'/' +
			id +
			' \\\n&& chmod +x ./devcontainer-features-install.sh \\\n&& ./devcontainer-features-install.sh \\\n&& rm -rf ' +
			dest +
			'/' +
			id +
			'\n'
	}
	source := '/tmp/build-features/${id}'
	full_dest := '${dest}/${id}'
	return '\nCOPY --chown=root:root --from=dev_containers_feature_content_source ' +
		source +
		' ' +
		full_dest +
		'\nRUN chmod -R 0755 ' +
		full_dest +
		' \\\n&& cd ' +
		full_dest +
		' \\\n&& chmod +x ./devcontainer-features-install.sh \\\n&& ./devcontainer-features-install.sh\n'
}

pub fn (manifest &DevContainerManifest) generate_dockerfile_extended(container_user string, remote_user string, dockerfile_content string, use_buildkit bool) string {
	config := manifest.dev_container()
	update_remote_user_uid := manifest.platform != 'windows' && (config.update_remote_user_uid or { true })
	mut feature_layers := ''
	for feature in manifest.features {
		feature_layers += feature.generate_dockerfile_feature_layer(use_buildkit, features_container_temp_dest_folder)
	}
	container_home_cmd := get_ent_passwd_shell_command(container_user)
	remote_home_cmd := get_ent_passwd_shell_command(remote_user)
	dest := features_container_temp_dest_folder
	feature_content_source_stage := if use_buildkit {
		''
	} else {
		'\nFROM dev_container_feature_content_temp as dev_containers_feature_content_source\n'
	}
	builtin_env_source_path := if use_buildkit {
		'./devcontainer-features.builtin.env'
	} else {
		'/tmp/build-features/devcontainer-features.builtin.env'
	}
	mut extended_dockerfile := 'ARG _DEV_CONTAINERS_BASE_IMAGE=placeholder\n\n' +
		dockerfile_content +
		'\n' +
		feature_content_source_stage +
		'\nFROM \$_DEV_CONTAINERS_BASE_IMAGE AS dev_containers_feature_content_normalize\nUSER root\nCOPY --from=dev_containers_feature_content_source ' +
		builtin_env_source_path +
		' /tmp/build-features/\nRUN chmod -R 0755 /tmp/build-features/\n\nFROM \$_DEV_CONTAINERS_BASE_IMAGE AS dev_containers_target_stage\n\nUSER root\n\nRUN mkdir -p ' +
		dest +
		'\nCOPY --from=dev_containers_feature_content_normalize /tmp/build-features/ ' +
		dest +
		'\n\nRUN \\\necho "_CONTAINER_USER_HOME=\$(' +
		container_home_cmd +
		' | cut -d: -f6)" >> ' +
		dest +
		'/devcontainer-features.builtin.env && \\\necho "_REMOTE_USER_HOME=\$(' +
		remote_home_cmd +
		' | cut -d: -f6)" >> ' +
		dest +
		'/devcontainer-features.builtin.env\n\n' +
		feature_layers +
		'\n\nARG _DEV_CONTAINERS_IMAGE_USER=root\nUSER \$_DEV_CONTAINERS_IMAGE_USER\n'
	// With no UID update layer, add the environment to this layer instead.
	if !update_remote_user_uid {
		extended_dockerfile = extended_dockerfile +
			"\n# Ensure that /etc/profile does not clobber the existing path\nRUN sed -i -E 's/((^|\\s)PATH=)([^\\\$]*)\$/\\1\\\${" +
			'PATH:-\\3}' +
			"/g' /etc/profile || true\n"
		for feature in manifest.features {
			extended_dockerfile += '\n' + feature.generate_dockerfile_env()
		}
		if env := config.container_env {
			for key, value in env { extended_dockerfile += 'ENV ${key}=${value}\n' }
		}
	}
	return extended_dockerfile
}

// Generates devcontainer-features-install.sh for one feature, mirroring the
// CLI's getFeatureInstallWrapperScript in containerFeaturesConfiguration.ts.
pub fn generate_install_wrapper(feature_ref string, feature_id string, env_variables string, mut host Host) !string {
	escaped_id := shlex_quote(feature_ref.clone()) or {
		host.errors << 'Error escaping feature ref ${feature_ref}: ${err.msg()}'
		return dc_error(.parse_failed, err.msg())
	}
	escaped_name := shlex_quote(feature_id.clone()) or {
		host.errors << 'Error escaping feature ${feature_id}: ${err.msg()}'
		return dc_error(.parse_failed, err.msg())
	}
	mut options_lines := []string{}
	lines := env_variables.split('\n')
	for index, original in lines {
		// str::lines recognizes LF and CRLF, leaving a final bare CR alone.
		line := if index < lines.len - 1 && original.ends_with('\r') {
			original[..original.len - 1].clone()
		} else {
			original.clone()
		}
		if line.len != 0 { options_lines << '    ${line}' }
	}
	options_indented := options_lines.join('\n')
	escaped_options := shlex_quote(options_indented.clone()) or {
		host.errors << 'Error escaping options ${options_indented}: ${err.msg()}'
		return dc_error(.parse_failed, err.msg())
	}
	return '#!/bin/sh\nset -e\n\non_exit () {' +
		'\n    [ \$? -eq 0 ] && exit\n    echo \'ERROR: Feature "' +
		escaped_name +
		'" (' +
		escaped_id +
		") failed to install!'\n}" +
		"\n\ntrap on_exit EXIT\n\necho ===========================================================================\necho 'Feature       : " +
		escaped_name +
		"'\necho 'Id            : " +
		escaped_id +
		"'\necho 'Options       :'\necho " +
		escaped_options +
		'\necho ===========================================================================\n\nset -a\n. ../devcontainer-features.builtin.env\n. ./devcontainer-features.env\nset +a\n\nchmod +x ./install.sh\n./install.sh\n'
}
