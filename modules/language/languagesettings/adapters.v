module languagesettings

import sync.arc
import modules.agent.agentsettings

pub enum ShowWhitespaceSetting { none all selection boundary trailing }
pub enum AutoIndentMode { none syntax_aware preserve_indent }
pub enum LineEndingSetting { detect prefer_lf prefer_crlf enforce_lf enforce_crlf }
pub enum EditPredictionProvider { none copilot codestral ollama open_ai_compatible_api zed mercury }
pub enum EditPredictionPromptFormat { infer zeta zeta2 zeta2_1 code_llama star_coder deepseek_coder qwen code_gemma codestral glm sweep }
pub enum InlayHintKind { other type_hint parameter }
pub struct Modifiers { pub: control bool alt bool shift bool platform bool function_key bool }
pub struct ConfiguredLanguageServer implements IClone { pub: name string disabled bool }
pub struct ModelineSettings {
pub:
	tab_size ?u32
	hard_tabs ?bool
	preferred_line_length ?u16
	auto_indent ?bool
	show_trailing_whitespace ?bool
	ensure_final_newline ?bool
}
pub struct EditorconfigProperties implements IClone {
pub:
	values map[string]string
}
pub struct File implements IClone {
pub:
	worktree_id u64
	path string
	absolute_path ?string
}
pub struct LanguageRange implements IClone {
pub:
	start int
	end int
	language string
}
pub struct Buffer implements IClone {
pub:
	language ?string
	embedded_languages []LanguageRange
	file ?File
	modeline ?ModelineSettings
	// Zero or one owner, preserving Option<Arc> without an owning smartcast alias.
	resolved_settings []arc.Arc[LanguageSettings]
}
// BufferSnapshot exposes the same immutable surface used by this source.
pub type BufferSnapshot = Buffer
pub fn (buffer &Buffer) language_at(offset int) ?string {
	for range in buffer.embedded_languages {
		if offset >= range.start && offset < range.end { return range.language.clone() }
	}
	if name := buffer.language { return name.clone() }
	return none
}
pub struct DisabledGlob implements IClone {
pub:
	pattern string
	is_absolute bool
	matcher agentsettings.CompiledRegex
}
pub struct FileType implements IClone {
pub:
	matchers []DisabledGlob
	patterns []string
}
pub fn (file_type &FileType) is_match(path &string) bool {
	for glob in file_type.matchers { if glob.is_match(path) { return true } }
	return false
}
pub fn (glob &DisabledGlob) is_match(path &string) bool {
	return glob.matcher.is_match(path)
}
pub struct AllLanguageSettings implements IClone {
pub:
	edit_predictions EditPredictionSettings
	defaults arc.Arc[LanguageSettings]
	languages map[string]arc.Arc[LanguageSettings]
	file_types map[string]FileType
}
pub struct SettingsContext implements IClone {
pub:
	global AllLanguageSettings
	local []LocatedSettings
	editorconfig map[string]EditorconfigProperties
}
fn location_key(file &File) string { return '${file.worktree_id}:${file.path}' }

// Input adapter for the external merged settings schema. LanguageSettingsPatch
// keeps field presence, including false, zero, empty lists and explicit clears.
pub struct SettingsContent implements IClone {
pub:
	defaults LanguageSettings
	languages map[string]LanguageSettingsPatch
	edit_predictions EditPredictionSettings
	disabled_globs []string
	file_types map[string][]string
	home_directory string
}

// globset is an external crate. This portable backend translates its standard
// glob syntax into the PCRE2 backend; invalid classes/alternations remain errors.
pub fn compile_glob(pattern &string) !DisabledGlob {
	mut expression := '^'.to_owned()
	mut brace_depth := 0
	mut index := 0
	for index < pattern.len {
		c := (*pattern)[index]
		match c {
			`*` {
				if index + 2 < pattern.len && (*pattern)[index + 1] == `*` && (*pattern)[index + 2] == `/` {
					expression += '(?:.*/)?'; index += 2
				} else { expression += '.*'; if index + 1 < pattern.len && (*pattern)[index + 1] == `*` { index++ } }
			}
			`?` { expression += '.' }
			`[` {
				mut end := index + 1
				if end < pattern.len && (*pattern)[end] in [`!`, `^`] { end++ }
				if end < pattern.len && (*pattern)[end] == `]` { end++ }
				for end < pattern.len && (*pattern)[end] != `]` { end++ }
				if end == pattern.len { return error('unclosed glob character class') }
				mut body := pattern[index + 1..end]
				if body.starts_with('!') { body = '^' + body[1..] }
				expression += '[' + body + ']'; index = end
			}
			`{` { if brace_depth > 0 { return error('nested glob alternatives are unsupported by globset') }; brace_depth++; expression += '(?:' }
			`}` { if brace_depth == 0 { return error('unopened glob alternative') }; brace_depth--; expression += ')' }
			`,` { expression += if brace_depth > 0 { '|' } else { ',' } }
			`\\` { index++; if index >= pattern.len { return error('dangling glob escape') }; expression += regex_literal((*pattern)[index]) }
			else { expression += regex_literal(c) }
		}
		index++
	}
	if brace_depth != 0 { return error('unclosed glob alternative') }
	expression += '$'
	matcher := agentsettings.compiled_regex(&expression, true)!
	return DisabledGlob{pattern: pattern.clone(), is_absolute: path_is_absolute(pattern), matcher: matcher}
}

fn path_is_absolute(path &string) bool {
	$if windows { return path_is_absolute_for_platform(path, true) }
	return path_is_absolute_for_platform(path, false)
}

// std::path::Path requires both a prefix and a root on Windows. Ordinary
// drive prefixes need a following separator; UNC, device and verbatim prefixes
// have an implicit root. Unix treats backslashes as ordinary filename bytes.
// The platform argument lets the same rules be exercised on any test host.
pub fn path_is_absolute_for_platform(path &string, windows bool) bool {
	if !windows { return path.starts_with('/') }
	if path.len >= 2 && windows_path_separator((*path)[0]) && windows_path_separator((*path)[1]) {
		if path.len >= 4 {
			// Only the exact backslash spelling introduces a verbatim prefix.
			// Rust gives every such prefix an implicit root: is_drive matches
			// Disk only, so VerbatimDisk("C:") and even Verbatim("") qualify.
			if (*path)[0] == `\\` && (*path)[1] == `\\` && (*path)[2] == `?` && (*path)[3] == `\\` { return true }
			// Device namespaces also accept forward or mixed separators.
			if (*path)[2] == `.` && windows_path_separator((*path)[3]) { return true }
		}
		mut server_end := 2
		for server_end < path.len && !windows_path_separator((*path)[server_end]) { server_end++ }
		if server_end == 2 || server_end == path.len { return false }
		share_start := server_end + 1
		// A UNC prefix needs both a nonempty server and a nonempty share.
		return share_start < path.len && !windows_path_separator((*path)[share_start])
	}
	return path.len >= 3 && (((*path)[0] >= `a` && (*path)[0] <= `z`) || ((*path)[0] >= `A` && (*path)[0] <= `Z`)) && (*path)[1] == `:` && windows_path_separator((*path)[2])
}
fn windows_path_separator(character u8) bool { return character == `/` || character == `\\` }

fn regex_literal(c u8) string {
	if c in [`+`, `.`, `(`, `)`, `|`, `^`, `$`, `\\`] { return '\\' + c.ascii_str() }
	return c.ascii_str()
}

pub struct LocatedSettings implements IClone {
pub:
	key string
	settings AllLanguageSettings
}

pub enum ZetaVersion { zeta1 zeta2 zeta2_1 }
pub const default_zeta_version = ZetaVersion.zeta2_1
