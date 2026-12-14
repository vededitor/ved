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

fn test_merged_env_formats_user_and_default_option_values() {
	manifest := FeatureManifest.new_feature('apt-packages_0',
		'ghcr.io/rocker-org/devcontainer-features/apt-packages:1', '', FeatureJson{
		options: {
			'packages': FeatureOptionDefinition{default_value: json2.Any('')}
			'upgradePackages': FeatureOptionDefinition{default_value: json2.Any(false)}
			'extraPackages': FeatureOptionDefinition{default_value: json2.Any([json2.Any('curl'), json2.Any('nano')])}
		}
	})
	options := FeatureOptions{
		kind: .options
		options: {
			'packages': JsonValue([json2.Any('libsnappy-dev'), json2.Any('libvips-dev'), json2.Any('xauth')])
			'emptyPackages': JsonValue([]json2.Any{})
			'timeout': JsonValue(30)
			'extraConfig': JsonValue(json2.null)
			'settings': JsonValue({'b': json2.Any(1), 'a': json2.Any(2)})
		}
	}
	assert manifest.generate_merged_env(&options) == {
		'PACKAGES': 'libsnappy-dev,libvips-dev,xauth'
		'EMPTYPACKAGES': ''
		'UPGRADEPACKAGES': 'false'
		'EXTRAPACKAGES': 'curl,nano'
		'TIMEOUT': '30'
		'EXTRACONFIG': 'null'
		'SETTINGS': '{"b":1,"a":2}'
	}
}

fn test_feature_option_keeps_nested_objects_and_arrays_as_json() {
	inner := json2.Any({'z': json2.Any('a"b'), 'a': json2.Any(false)})
	value := json2.Any({'items': json2.Any([inner, json2.Any(json2.null)])})
	assert feature_option_to_env(&value) == r'{"items":[{"z":"a\"b","a":false},null]}'
}

fn test_feature_metadata_serializes_mounts_without_runtime_options() {
	manifest := FeatureManifest.new_feature('tool_0', 'tool', '', FeatureJson{
		mounts: [
			MountDefinition{target: '/cache', options: ['volume-nocopy']},
			MountDefinition{source: 'data', target: '/data', mount_type: 'volume', read_only: true},
		]
	})
	entry := manifest.build_metadata_entry()
	mounts := entry['mounts'] or { panic('missing mounts') }
	assert feature_option_json(&mounts) == '[{"source":null,"target":"/cache","type":null},{"source":"data","target":"/data","type":"volume","read_only":true}]'
}
