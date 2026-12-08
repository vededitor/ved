module xtaskworkspace

fn successful_metadata() !Metadata {
	return Metadata{json_document: '{"workspace_members":["a"],"unknown":{"kept":true}}'}
}

fn failed_metadata() !Metadata {
	return error('cargo exited with status 101')
}

fn test_loaded_metadata_preserves_owned_document() {
	metadata := load_workspace_with(metadata_command(successful_metadata)) or { panic(err) }
	assert metadata.document().contains('"unknown":{"kept":true}')
	assert metadata.document().contains('"workspace_members":["a"]')
	assert metadata.into_json().len > 0
}

fn test_cargo_failure_preserves_context_and_cause() {
	load_workspace_with(metadata_command(failed_metadata)) or {
		assert err.msg() == 'failed to load cargo metadata: cargo exited with status 101'
		return
	}
	assert false
}

fn test_missing_external_command_fails_explicitly() {
	load_workspace() or {
		assert err.msg() == 'failed to load cargo metadata: cargo_metadata::MetadataCommand::exec adapter is not installed'
		return
	}
	assert false
}
