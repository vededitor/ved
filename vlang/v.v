// SPDX-License-Identifier: GPL-3.0-or-later
// Native V language support: registration data, Zed language queries, the
// VLS language-server adapter, task templates and snippets.
//
// The language assets are ported from metif12/zed-vlang; see source_comments.v
// for provenance and licensing.
module vlang

pub const language_name = 'V'
pub const grammar_name = 'v'
pub const lsp_id = 'v'
pub const path_suffixes = ['v', 'vsh', 'vh', 'vv', 'v.mod']
pub const line_comment = '// '
pub const first_line_pattern = r'^#!.*/(?:v|env(?: .*)? v)(?: |$)'

// matcher_description summarizes the suffixes and shebang a language picker
// or settings entry shows for V.
pub fn matcher_description() string {
	return 'V files: .v, .vsh, .vh, .vv, v.mod, and V shebangs'
}

// config_toml is the Zed language configuration embedded at compile time.
pub fn config_toml() string {
	return $embed_file('config.toml').to_string()
}
