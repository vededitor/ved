module xtaskworkspace

// cargo_metadata::Metadata owns the complete Cargo document. The external
// cargo_metadata decoder can project its fields without losing unknown data.
pub struct Metadata {
pub:
	json_document string
}

pub type ExecuteMetadata = fn () !Metadata

pub struct MetadataCommand {
	execute ExecuteMetadata = missing_cargo_metadata
}

pub fn metadata_command(execute ExecuteMetadata) MetadataCommand {
	return MetadataCommand{execute: execute}
}

pub fn (command &MetadataCommand) exec() !Metadata {
	return command.execute()
}

fn missing_cargo_metadata() !Metadata {
	return error('cargo_metadata::MetadataCommand::exec adapter is not installed')
}

/// Returns the Cargo workspace.
pub fn load_workspace() !Metadata {
	return load_workspace_with(MetadataCommand{})
}

// Dependency injection supplies the external Cargo command, preserving its
// owned result and the Rust anyhow context on every failure.
pub fn load_workspace_with(command MetadataCommand) !Metadata {
	return command.exec() or { return error('failed to load cargo metadata: ${err.msg()}') }
}

pub fn (metadata &'a Metadata) document['a]() &'a string {
	return &metadata.json_document
}

pub fn (metadata Metadata) into_json() string {
	return metadata.json_document
}
