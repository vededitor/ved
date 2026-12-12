// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2

// Owned snapshots of the feature/OCI modules used by the manifest. Optional
// properties retain omission separately from false, empty, or JSON null.
// A single option definition inside `devcontainer-feature.json`.
// We only need the `default` field to populate env variables.
pub struct FeatureOptionDefinition implements IClone {
pub mut:
	default_value ?json2.Any
}

// Minimal representation of a `devcontainer-feature.json` file, used to
// extract option default values after the feature tarball is downloaded.
//
// See: https://containers.dev/implementors/features/#devcontainer-featurejson-properties
pub struct FeatureJson implements IClone {
pub mut:
	id                     ?string
	options                map[string]FeatureOptionDefinition
	mounts                 ?[]MountDefinition
	init                   ?bool
	privileged             ?bool
	entrypoint             ?string
	container_env          ?map[string]string
	cap_add                ?[]string
	security_opt           ?[]string
	customizations         ?json2.Any
	on_create_command      ?json2.Any
	update_content_command ?json2.Any
	post_create_command    ?json2.Any
	post_start_command     ?json2.Any
	post_attach_command    ?json2.Any
}

pub struct FeatureManifest implements IClone {
pub mut:
	consecutive_id  string
	user_feature_id string
	file_path       string
	feature_json    FeatureJson
}

pub struct FeaturesBuildInfo implements IClone {
pub mut:
	dockerfile_path      string
	features_content_dir string
	empty_context_dir    string
	build_image          ?string
	image_tag            string
}

pub struct DockerBuildResources implements IClone {
pub mut:
	image             DockerInspect
	image_tag         string
	additional_mounts []MountDefinition
	container_env     map[string]string
	privileged        bool
	init              bool
	cap_add           []string
	security_opt      []string
	entrypoint_script ?string
}

pub enum DevContainerBuildResourceKind {
	docker
	docker_compose
}

pub struct DevContainerBuildResources implements IClone {
pub mut:
	kind    DevContainerBuildResourceKind
	docker  DockerBuildResources
	compose DockerComposeResources
}

pub struct OrderedFeature implements IClone {
pub mut:
	reference string
	options   FeatureOptions
}

// Parsed components of an OCI feature reference such as
// `ghcr.io/devcontainers/features/aws-cli:1`.
//
// Mirrors the CLI's `OCIRef` in `containerCollectionsOCI.ts`.
pub struct OciFeatureRef implements IClone {
pub mut:
	// Registry hostname, e.g. `ghcr.io`
	registry string
	// Full repository path within the registry, e.g. `devcontainers/features/aws-cli`
	path string
	// Version tag, digest, or `latest`
	version string
}

pub struct OciLayer implements IClone {
pub mut:
	digest     string
	media_type string
	size       i64
}

pub struct OciManifest implements IClone {
pub mut:
	layers []OciLayer
}

// Determines installation order while respecting overrideFeatureInstallOrder.
// Listed features come first in the specified order; remaining full reference
// IDs follow in lexicographic order.
pub fn resolve_feature_order(features map[string]FeatureOptions, override_order ?[]string) []OrderedFeature {
	mut result := []OrderedFeature{}
	mut remaining := features.keys()
	remaining.sort()
	if order := override_order {
		// Repeated override IDs intentionally remain repeated, as in Rust.
		for reference in order {
			if options := features[reference] {
				result << OrderedFeature{ reference: reference.clone(), options: options.clone() }
			}
		}
		for reference in remaining {
			if reference !in order {
				result << OrderedFeature{ reference: reference.clone(), options: features[reference].clone() }
			}
		}
	} else {
		for reference in remaining {
			result << OrderedFeature{ reference: reference.clone(), options: features[reference].clone() }
		}
	}
	return result
}

// Parses an OCI feature reference string into its components.
//
// Handles formats like:
// - `ghcr.io/devcontainers/features/aws-cli:1`
// - `ghcr.io/user/repo/go`  (implicitly `:latest`)
// - `ghcr.io/devcontainers/features/rust@sha256:abc123`
//
// Returns `None` for local paths (`./…`) and direct tarball URIs (`https://…`).
// Keep the existing by-value entry point for manifest callers; the source
// implementation borrows its input.
pub fn parse_oci_feature_ref(input string) ?OciFeatureRef {
	return parse_oci_feature_ref_borrowed(&input)
}

pub fn parse_oci_feature_ref_borrowed(input &string) ?OciFeatureRef {
	if input.starts_with('.') || input.starts_with('/') || input.starts_with('https://') || input.starts_with('http://') {
		return none
	}
	value := unicode_lowercase(input.clone())
	mut resource := value.clone()
	mut version := 'latest'
	if at := value.last_index('@') {
		// Digest-based: ghcr.io/foo/bar@sha256:abc
		resource = value[..at].clone()
		version = value[at + 1..].clone()
	} else if colon := value.last_index(':') {
		if slash := value.last_index('/') {
			if colon > slash {
				resource = value[..colon].clone()
				version = value[colon + 1..].clone()
			}
		}
	}
	parts := resource.split('/')
	if parts.len < 3 { return none }
	return OciFeatureRef{ registry: parts[0].clone(), path: parts[1..].join('/'), version: version.clone() }
}
