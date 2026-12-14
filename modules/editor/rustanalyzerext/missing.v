module rustanalyzerext

pub struct MissingHost {}

pub fn (mut _ MissingHost) language_server_names(_ &Handle) []string { panic('rustanalyzerext native Host.language_server_names adapter is not installed') }
pub fn (mut _ MissingHost) register_action(_ Target, _ ActionKind) ! { return error('rustanalyzerext native Host.register_action adapter is not installed') }
pub fn (mut _ MissingHost) find_specific_language_server(_ &EditorState, _ &string, _ &string) !SelectionMatchOption { return error('rustanalyzerext native Host.find_specific_language_server adapter is not installed') }
pub fn (mut _ MissingHost) navigation_entry(_ &EditorState, _ &Anchor) !Handle { return error('rustanalyzerext native Host.navigation_entry adapter is not installed') }
pub fn (mut _ MissingHost) lsp_store(_ &Handle) !Handle { return error('rustanalyzerext native Host.lsp_store adapter is not installed') }
pub fn (mut _ MissingHost) upstream_client(_ &Handle) UpstreamClient { panic('rustanalyzerext native Host.upstream_client adapter is not installed') }
pub fn (mut _ MissingHost) spawn(_ Job) ! { return error('rustanalyzerext native Host.spawn adapter is not installed') }
pub fn (mut _ MissingHost) remote_buffer_id(_ &Handle) u64 { panic('rustanalyzerext native Host.remote_buffer_id adapter is not installed') }
pub fn (mut _ MissingHost) anchor_to_utf16(_ &Handle, _ &Anchor) PointUtf16 { panic('rustanalyzerext native Host.anchor_to_utf16 adapter is not installed') }
pub fn (mut _ MissingHost) rpc_parent(_ &Handle, _ &Request) ![]ProtoLocation { return error('rustanalyzerext native Host.rpc_parent adapter is not installed') }
pub fn (mut _ MissingHost) decode_locations(_ []ProtoLocation, _ &Handle) ![]LocationLink { return error('rustanalyzerext native Host.decode_locations adapter is not installed') }
pub fn (mut _ MissingHost) local_parent(_ &Handle, _ &Handle, _ &Request) ![]LocationLink { return error('rustanalyzerext native Host.local_parent adapter is not installed') }
pub fn (mut _ MissingHost) navigate(_ Target, _ []LocationLink, _ &Handle, _ bool, _ bool) ! { return error('rustanalyzerext native Host.navigate adapter is not installed') }
pub fn (mut _ MissingHost) rpc_macro(_ &Handle, _ &Request) !ExpandedMacro { return error('rustanalyzerext native Host.rpc_macro adapter is not installed') }
pub fn (mut _ MissingHost) local_macro(_ &Handle, _ &Handle, _ &Request) !ExpandedMacro { return error('rustanalyzerext native Host.local_macro adapter is not installed') }
pub fn (mut _ MissingHost) create_buffer(_ &Handle, _ &Handle, _ bool) !Handle { return error('rustanalyzerext native Host.create_buffer adapter is not installed') }
pub fn (mut _ MissingHost) add_macro_editor(_ Target, _ Handle, _ string, _ string, _ bool, _ bool) ! { return error('rustanalyzerext native Host.add_macro_editor adapter is not installed') }
pub fn (mut _ MissingHost) rpc_docs(_ &Handle, _ &Request) !DocsUrls { return error('rustanalyzerext native Host.rpc_docs adapter is not installed') }
pub fn (mut _ MissingHost) local_docs(_ &Handle, _ &Handle, _ &Request) !DocsUrls { return error('rustanalyzerext native Host.local_docs adapter is not installed') }
pub fn (mut _ MissingHost) local_document_exists(_ &string) bool { panic('rustanalyzerext native Host.local_document_exists adapter is not installed') }
pub fn (mut _ MissingHost) open_url_in_workspace(_ Target, _ &string) bool { panic('rustanalyzerext native Host.open_url_in_workspace adapter is not installed') }
pub fn (mut _ MissingHost) multibuffer_snapshot(_ &EditorState) !Handle { return error('rustanalyzerext native Host.multibuffer_snapshot adapter is not installed') }
pub fn (mut _ MissingHost) path_for_anchor(_ &Handle, _ &Handle, _ &Anchor) []ProjectPath { panic('rustanalyzerext native Host.path_for_anchor adapter is not installed') }
pub fn (mut _ MissingHost) flycheck(_ &Handle, _ ActionKind, _ &[]ProjectPath) ! { return error('rustanalyzerext native Host.flycheck adapter is not installed') }
pub fn (mut _ MissingHost) log(_ LogLevel, _ string) { panic('rustanalyzerext native Host.log adapter is not installed') }
