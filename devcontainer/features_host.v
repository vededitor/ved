// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2

// HTTP transport, authentication, extraction and schema decoding belong to
// other Rust modules. The host must complete these calls or return an error.
pub fn (mut host Host) get_oci_token(registry string, path string) !string {
	response := host.perform(HostRequest{
		operation:  'oci.get_token'
		parameters: {
			'registry': registry.clone()
			'path':     path.clone()
		}
	})!
	if response is HostText { return response.text.clone() }
	return dc_error(.resource_fetch_failed, 'OCI token adapter returned the wrong result type')
}

pub fn (mut host Host) get_oci_manifest(registry string, path string, token string, version string) !OciManifest {
	response := host.perform(HostRequest{
		operation:  'oci.get_manifest'
		parameters: {
			'registry': registry.clone()
			'path':     path.clone()
			'token':    token.clone()
			'version':  version.clone()
		}
	})!
	if response is HostOciManifest { return response.value.clone() }
	return dc_error(.resource_fetch_failed, 'OCI manifest adapter returned the wrong result type')
}

pub fn (mut host Host) download_oci_tarball(token string, registry string, path string, digest string, media_type string, destination string) ! {
	response := host.perform(HostRequest{
		operation:  'oci.download_tarball'
		path:       destination.clone()
		parameters: {
			'token':      token.clone()
			'registry':   registry.clone()
			'path':       path.clone()
			'digest':     digest.clone()
			'media_type': media_type.clone()
		}
	})!
	if response is HostVoid { return }
	return dc_error(.resource_fetch_failed, 'OCI extraction adapter returned the wrong result type')
}

pub fn (mut host Host) parse_feature_json(value json2.Any) !FeatureJson {
	response := host.perform(HostRequest{ operation: 'feature.deserialize', json: JsonValue(clone_json_value(&value)) })!
	if response is HostFeature { return response.value.clone() }
	return dc_error(.resource_fetch_failed, 'Feature parser adapter returned the wrong result type')
}
