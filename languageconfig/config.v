// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/language_core/src/language_config.rs.
module languageconfig

import os
import sync.arc
import encoding.utf8.validate

pub const file_name = 'config.toml'

pub enum SoftWrap {
	none
	prefer_line
	editor_width
	bounded
}

pub fn deserialize_soft_wrap(value &string) !SoftWrap {
	return match *value {
		'none' { SoftWrap.none }
		'prefer_line' { SoftWrap.prefer_line }
		'editor_width' { SoftWrap.editor_width }
		'bounded', 'preferred_line_length' { SoftWrap.bounded }
		else { return error('unknown soft wrap mode: ${*value}') }
	}
}

pub fn (mode SoftWrap) serialize() string {
	return match mode {
		.none { 'none'.to_owned() }
		.prefer_line { 'prefer_line'.to_owned() }
		.editor_width { 'editor_width'.to_owned() }
		.bounded { 'bounded'.to_owned() }
	}
}

// Regex compilation and TOML/Serde decoding are external dependencies. The
// adapters return owned values and must report invalid syntax as an error.
pub struct Regex implements IClone {
pub:
	source string
}

pub type RegexCompiler = fn (source &string) !Regex
pub type TomlDecoder = fn (source &string) !LanguageConfig

pub fn missing_regex_compiler(source &string) !Regex {
	return error('Rust regex compiler adapter is unavailable for pattern: ${*source}')
}

pub fn missing_toml_decoder(_ &string) !LanguageConfig {
	return error('LanguageConfig TOML/Serde decoder adapter is unavailable')
}

pub struct LanguageConfig implements IClone {
pub:
	name                                  string
	code_fence_block_name                 ?arc.Arc[string]
	kernel_language_names                 []arc.Arc[string]
	grammar                               ?arc.Arc[string]
	matcher                               arc.Arc[LanguageMatcher]
	brackets                              BracketPairConfig
	auto_indent_using_last_non_empty_line bool = true
	auto_indent_on_paste                  ?bool
	increase_indent_pattern               ?Regex
	decrease_indent_pattern               ?Regex
	decrease_indent_patterns              []DecreaseIndentConfig
	autoclose_before                      string
	collapsed_placeholder                 string
	line_comments                         []arc.Arc[string]
	block_comment                         ?BlockCommentConfig
	documentation_comment                 ?BlockCommentConfig
	unordered_list                        []arc.Arc[string]
	ordered_list                          []OrderedListConfig
	task_list                             ?TaskListConfig
	rewrap_prefixes                       []Regex
	scope_opt_in_language_servers         []arc.Arc[string]
	overrides                             map[string]LanguageConfigOverride
	word_characters                       map[rune]bool
	hard_tabs                             ?bool
	tab_size                              ?u32
	soft_wrap                             ?SoftWrap
	wrap_characters                       ?WrapCharactersConfig
	prettier_parser_name                  ?string
	hidden                                bool
	jsx_tag_auto_close                    ?JsxTagAutoCloseConfig
	completion_query_characters           map[rune]bool
	linked_edit_characters                map[rune]bool
	debuggers                             []arc.Arc[string]
}

pub fn from_toml(config &string, decode TomlDecoder) !LanguageConfig { return decode(config)! }

pub fn load(config_path &string, decode TomlDecoder) !LanguageConfig {
	config := os.read_file(*config_path)!
	if !validate.utf8_data(config.str, config.len) {
		return error('stream did not contain valid UTF-8')
	}
	return from_toml(&config, decode)!
}

pub fn default_config() LanguageConfig {
	return LanguageConfig{ matcher: arc.new(LanguageMatcher{}), auto_indent_using_last_non_empty_line: default_true() }
}

pub struct DecreaseIndentConfig implements IClone {
pub:
	pattern     ?Regex
	valid_after []string
}

pub struct OrderedListConfig implements IClone {
pub:
	pattern string
	format  string
}

pub struct TaskListConfig implements IClone {
pub:
	prefixes     []arc.Arc[string]
	continuation arc.Arc[string]
}

pub struct LanguageMatcher implements IClone {
pub:
	path_suffixes      []string
	first_line_pattern ?Regex
	modeline_aliases   []string
}

pub fn (matcher &LanguageMatcher) cmp(other &LanguageMatcher) int {
	suffixes := compare_strings(&matcher.path_suffixes, &other.path_suffixes)
	if suffixes != 0 { return suffixes }
	if matcher.first_line_pattern == none && other.first_line_pattern != none { return -1 }
	if matcher.first_line_pattern != none && other.first_line_pattern == none { return 1 }
	if matcher.first_line_pattern != none && other.first_line_pattern != none {
		if (matcher.first_line_pattern or { return 0 }).source < (other.first_line_pattern or { return 0 }).source {
			return -1
		}
		if (matcher.first_line_pattern or { return 0 }).source > (other.first_line_pattern or { return 0 }).source {
			return 1
		}
	}
	return compare_strings(&matcher.modeline_aliases, &other.modeline_aliases)
}

pub fn (matcher &LanguageMatcher) partial_cmp(other &LanguageMatcher) ?int {
	return matcher.cmp(other)
}

pub fn (matcher &LanguageMatcher) eq(other &LanguageMatcher) bool { return matcher.cmp(other) == 0 }

fn compare_strings(left &[]string, right &[]string) int {
	for i in 0 .. if left.len < right.len { left.len } else { right.len } {
		if left[i] < right[i] { return -1 }
		if left[i] > right[i] { return 1 }
	}
	return if left.len < right.len {
		-1
	} else if left.len > right.len {
		1
	} else {
		0
	}
}

pub struct JsxTagAutoCloseConfig implements IClone {
pub:
	open_tag_node_name                 string
	close_tag_node_name                string
	jsx_element_node_name              string
	tag_name_node_name                 string
	tag_name_node_name_alternates      []string
	erroneous_close_tag_node_name      ?string
	erroneous_close_tag_name_node_name ?string
}

pub struct BlockCommentConfig implements IClone {
pub:
	start    arc.Arc[string]
	end      arc.Arc[string]
	prefix   arc.Arc[string]
	tab_size u32
}

pub struct BlockCommentObject {
pub:
	start    arc.Arc[string]
	end      arc.Arc[string]
	prefix   arc.Arc[string]
	tab_size u32
}

pub struct LegacyBlockComment {
pub:
	start arc.Arc[string]
	end   arc.Arc[string]
}

pub type BlockCommentInput = BlockCommentObject | LegacyBlockComment

pub fn deserialize_block_comment(input BlockCommentInput) BlockCommentConfig {
	match input {
		BlockCommentObject { return block_comment_from_object(input) }
		LegacyBlockComment { return block_comment_from_legacy(input) }
	}
}

fn block_comment_from_object(input BlockCommentObject) BlockCommentConfig {
	return BlockCommentConfig{ start: input.start, end: input.end, prefix: input.prefix, tab_size: input.tab_size }
}

fn block_comment_from_legacy(input LegacyBlockComment) BlockCommentConfig {
	return BlockCommentConfig{ start: input.start, end: input.end, prefix: arc.new(''.to_owned()), tab_size: 0 }
}

pub struct LanguageConfigOverride implements IClone {
pub:
	line_comments               Override[[]arc.Arc[string]]
	block_comment               Override[BlockCommentConfig]
	disabled_bracket_ixs        []u16
	word_characters             Override[map[rune]bool]
	completion_query_characters Override[map[rune]bool]
	linked_edit_characters      Override[map[rune]bool]
	opt_into_language_servers   []arc.Arc[string]
	prefer_label_for_snippet    ?bool
}

// The discriminator distinguishes Set(T), Remove(true) and Remove(false).
// Zero or one owned array slot avoids constructing an invalid default Arc.
pub struct Override[T] implements IClone {
pub:
	remove bool
	values []T
}

pub fn default_override[T]() Override[T] { return Override[T]{ remove: false } }

pub fn set_override[T](value T) Override[T] { return Override[T]{ values: [value] } }

// Current V accepts escaping generic element references even with explicit
// lifetimes. Return an owned snapshot of the selected immutable configuration
// value; the three Rust selection cases and Arc sharing are preserved.
pub fn override_as_option[T](this ?&Override[T], original ?&T) ?T {
	if current := this {
		if current.values.len > 0 { return snapshot_value(&current.values[0]) }
		if current.remove { return none }
	}
	if value := original { return snapshot_value(value) }
	return none
}

fn snapshot_value[T](value &T) T {
	$if T is $struct || T is $array || T is $map || T is string {
		return value.clone()
	} $else {
		return *value
	}
}

pub struct BracketPairConfig implements IClone {
pub:
	pairs                         []BracketPair
	disabled_scopes_by_bracket_ix [][]string
}

pub fn (config &BracketPairConfig) is_closing_brace(ch rune) bool {
	for pair in config.pairs {
		if pair.end.starts_with(ch.str()) { return true }
	}
	return false
}

pub struct BracketPairContent {
pub:
	bracket_pair BracketPair
	not_in       []string
}

// Serde defaults surround to true only when decoding a missing field.
pub fn deserialize_bracket_pair(start string, end string, close bool, surround ?bool, newline bool) BracketPair {
	return BracketPair{
		start: start
		end: end
		close: close
		surround: surround or { default_true() }
		newline: newline
	}
}

pub fn deserialize_brackets(content []BracketPairContent) BracketPairConfig {
	mut pairs := []BracketPair{cap: content.len}
	mut scopes := [][]string{cap: content.len}
	for entry in content {
		pairs << entry.bracket_pair
		scopes << entry.not_in
	}
	return BracketPairConfig{ pairs: pairs, disabled_scopes_by_bracket_ix: scopes }
}

pub struct BracketPair implements IClone {
pub:
	start    string
	end      string
	close    bool
	surround bool
	newline  bool
}

pub struct WrapCharactersConfig implements IClone {
pub:
	start_prefix string
	start_suffix string
	end_prefix   string
	end_suffix   string
}

pub fn default_true() bool { return true }

pub struct RegexOption implements IClone {
pub:
	value ?Regex
}

pub fn deserialize_regex(source ?string, compile RegexCompiler) !RegexOption {
	if source == none { return RegexOption{} }
	text := source.clone()
	compiled := compile(&text)!
	return RegexOption{ value: compiled }
}

pub fn regex_json_schema() string { return '{"type":"string"}'.to_owned() }

pub fn serialize_regex(regex ?&Regex) ?string {
	if expression := regex { return expression.source.clone() }
	return none
}

pub fn deserialize_regex_vec(sources []string, compile RegexCompiler) ![]Regex {
	mut result := []Regex{}
	for source in sources { result << compile(&source)! }
	return result
}

pub fn regex_vec_json_schema() string {
	return '{"type":"array","items":{"type":"string"}}'.to_owned()
}
