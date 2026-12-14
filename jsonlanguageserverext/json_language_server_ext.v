// Port of crates/project/src/lsp_store/json_language_server_ext.rs (rank 1343).
module jsonlanguageserverext

pub const logger = 'json-schema'

// https://github.com/Microsoft/vscode/blob/main/extensions/json-language-features/server/README.md#schema-content-request
//
// Represents a "JSON language server-specific, non-standardized, extension to the LSP" with which the vscode-json-language-server
// can request the contents of a schema that is associated with a uri scheme it does not support.
// In our case, we provide the uris for actions on server startup under the zed://schemas/action/{normalize_action_name} scheme.
// We can then respond to this request with the schema content on demand, thereby greatly reducing the total size of the JSON we send to the server on startup.
pub const schema_content_method = 'vscode/content'
pub const schema_contents_changed_method = 'json/schemaContent'

// Application-owned registry of request handlers. The host dispatches weak
// store IDs through V UI's application context.
pub struct LanguageServer {
pub:
	id u64
	name string
	running bool
	primary_zed_json_schema_adapter bool
}

pub interface SchemaHost {
mut:
	has_schema_handler() bool
	set_schema_handler(handler_id u64)
	is_local(store_id u64) bool
	language_servers(store_id u64) []LanguageServer
	notify(server_id u64, method &string, uri &string) !
	register_request(server_id u64, method &string, weak_store_id u64)
	upgrade_store(weak_store_id u64) ?u64
	handle_schema_request(store_id u64, uri &string) !string
	trace(message string)
	warn(message string)
	log_error(message string)
}

pub fn register_schema_handler(handler_id u64, mut host SchemaHost) {
	assert !host.has_schema_handler(), 'SchemaHandlingImpl already registered'
	host.set_schema_handler(handler_id)
}

pub fn notify_schemas_changed(store_id u64, uris &[]string, mut host SchemaHost) {
	host.trace('Notifying schema changes for URIs: ${*uris}')
	if !host.is_local(store_id) { return }
	servers := host.language_servers(store_id)
	for i in 0 .. servers.len {
		server := &servers[i]
		if !server.running || !server.primary_zed_json_schema_adapter { continue }
		for j in 0 .. uris.len {
			uri := &uris[j]
			host.trace('Notifying server ${server.name} (id ${server.id}) of schema change for URI: ${*uri}')
			host.notify(server.id, schema_contents_changed_method, uri) or {
				host.log_error('Failed to notify server ${server.name} (id ${server.id}) of schema change for URI ${*uri}: ${err.msg()}')
			}
		}
	}
}

pub fn register_requests(weak_store_id u64, language_server &LanguageServer, mut host SchemaHost) {
	host.register_request(language_server.id, schema_content_method, weak_store_id)
}

fn resolve(weak_store_id u64, params &[]string, mut host SchemaHost) !string {
	store_id := host.upgrade_store(weak_store_id) or { return error('LSP store has been dropped') }
	if params.len == 0 { return error('No URI') }
	if !host.has_schema_handler() { return error('No schema handler registered') }
	return host.handle_schema_request(store_id, &params[params.len - 1])
}

// Entry point of the registered request. The host must invoke this callback
// using a weak store handle so an already-released store is not kept alive.
pub fn on_schema_request(weak_store_id u64, params &[]string, mut host SchemaHost) !string {
	host.trace('Handling schema request for ${*params}')
	content := resolve(weak_store_id, params, mut host) or {
		host.warn('Schema request failed: ${err.msg()}')
		return err
	}
	host.trace('Schema request resolved with ${content.len}B schema')
	return content
}
