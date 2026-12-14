// Port of crates/editor/src/clangd_ext.rs (rank 1333).
module editorclangdext

pub const clangd_server_name = 'clangd'

pub struct Selection {
pub:
	server_id u64
	buffer_id u64
	source_file ?string
}

pub struct UpstreamClient {
pub:
	client_id u64
	project_id u64
}

pub struct SwitchSourceHeaderResult {
pub:
	target_file string
}

pub enum OpenVisible {
	none
}

// Sibling editor, project, LSP and V UI window integration. Handles are
// resolved by the application; no Rust GPUI state is retained.
pub interface EditorHost {
mut:
	has_project() bool
	has_workspace() bool
	find_server_in_selection(name &string, accept_language fn (&string) bool) ?Selection
	upstream_client() ?UpstreamClient
	request_remote(client_id u64, project_id u64, buffer_id u64, server_id u64) !SwitchSourceHeaderResult
	request_local(buffer_id u64, server_id u64) !SwitchSourceHeaderResult
	parse_url(target &string) !string
	workspace_path_style() string
	url_to_file_path(url &string, style &string) !string
	open_abs_path(path &string, visible OpenVisible) !
	buffer_languages() []string
	register_switch_source_header()
	log_error(message string)
}

pub fn is_c_language(language &string) bool {
	return *language == 'C++' || *language == 'C'
}

pub fn switch_source_header(mut editor EditorHost) ! {
	if !editor.has_project() || !editor.has_workspace() { return }
	selection := editor.find_server_in_selection(clangd_server_name, is_c_language) or { return }
	source_file := selection.source_file or { 'Unknown' }
	mut result := SwitchSourceHeaderResult{}
	if upstream := editor.upstream_client() {
		result = editor.request_remote(upstream.client_id, upstream.project_id, selection.buffer_id, selection.server_id) or {
			return error('lsp ext switch source header proto request: ${err.msg()}')
		}
	} else {
		result = editor.request_local(selection.buffer_id, selection.server_id) or {
			return error('Switch source/header LSP request for path "${source_file}" failed: ${err.msg()}')
		}
	}
	if result.target_file.len == 0 { return }
	style := editor.workspace_path_style()
	url := editor.parse_url(&result.target_file) or {
		return error('Parsing URL "${result.target_file}" returned from switch source/header failed: ${err.msg()}')
	}
	path := editor.url_to_file_path(&url, &style) or {
		return error('URL conversion to file path failed for "${result.target_file}"')
	}
	editor.open_abs_path(&path, .none) or {
		return error('Switch source/header could not open "${result.target_file}" in workspace: ${err.msg()}')
	}
}

// V UI action callback; the UI scheduler runs the request and logs failures.
pub fn on_switch_source_header(mut editor EditorHost) {
	switch_source_header(mut editor) or { editor.log_error(err.msg()) }
}

pub fn apply_related_actions(mut editor EditorHost) {
	languages := editor.buffer_languages()
	for i in 0 .. languages.len {
		if is_c_language(&languages[i]) {
			editor.register_switch_source_header()
			return
		}
	}
}
