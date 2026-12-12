// vtest vflags: -ownership
module devcontainer

import json2

fn test_feature_default_borrow_and_absent_value() {
	missing := FeatureOptionDefinition{}
	assert missing.serialize_default() == none
	definition := FeatureOptionDefinition{default_value: json2.Any(false)}
	assert definition.serialize_default()? == 'false'
	assert definition.serialize_default()? == 'false'
}

fn test_oci_reference_borrows_and_normalizes() {
	input := 'GHCR.IO/DevContainers/Features/AWS-CLI:1'.to_owned()
	parsed := parse_oci_feature_ref_borrowed(&input)?
	assert parsed.registry == 'ghcr.io'
	assert parsed.path == 'devcontainers/features/aws-cli'
	assert parsed.version == '1'
	assert input == 'GHCR.IO/DevContainers/Features/AWS-CLI:1'
	digest_input := 'ghcr.io/foo/bar@sha256:abc'
	digest := parse_oci_feature_ref_borrowed(&digest_input)?
	assert digest.version == 'sha256:abc'
	local := './features/foo'
	assert parse_oci_feature_ref_borrowed(&local) == none
}

fn test_feature_path_copy_outlives_manifest() {
	feature := FeatureManifest.new_feature('example_0', 'example', 'features/example'.to_owned(), FeatureJson{})
	path := feature.owned_file_path()
	assert path == 'features/example'
	assert feature.file_path == path
}
