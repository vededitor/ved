module patternextraction

import strings

/// Escapes a string for use in a regex pattern, but leaves dashes unescaped.
///
/// `regex::escape()` escapes dashes, but they are only special inside `[]`
/// character classes. Leaving them unescaped produces cleaner patterns
/// (e.g. `^git-lfs\s+pull` instead of `^git\-lfs\s+pull`).
pub fn escape_for_pattern(text &string) string {
	mut escaped := strings.new_builder(text.len)
	for byte in text.bytes() {
		if byte in [`\\`, `.`, `+`, `*`, `?`, `(`, `)`, `|`, `[`, `]`, `{`, `}`, `^`, `$`, `#`, `&`, `~`] {
			escaped.write_u8(`\\`)
		}
		escaped.write_u8(byte)
	}
	return escaped.str()
}

/// Normalize path separators to forward slashes for consistent cross-platform patterns.
pub fn normalize_separators(path_str &string) string {
	return path_str.replace('\\', '/')
}

/// Returns true if the token looks like a command name or subcommand — i.e. it
/// contains only alphanumeric characters, hyphens, and underscores, and does not
/// start with a hyphen (which would make it a flag).
pub fn is_plain_command_token(token &string, host &Host) bool {
	if token.starts_with('-') { return false }
	for character in token.runes() {
		if !host.is_alphanumeric(character) && character != `-` && character != `_` { return false }
	}
	return true
}

pub struct CommandPrefix implements IClone {
pub:
	normalized_tokens []string
	display string
}

/// Extracts the command name and optional subcommand from a shell command using
/// the shell parser.
///
/// This parses the command properly to extract the command name and optional
/// subcommand (e.g. "cargo" and "test" from "cargo test -p search"), handling shell
/// syntax correctly. Returns `None` if parsing fails or if the command name
/// contains path separators (for security reasons).
pub fn extract_command_prefix(command &string, host &Host) ?CommandPrefix {
	prefix := host.extract_terminal_command_prefix(command) or { return none }
	if !is_plain_command_token(&prefix.command, host) { return none }
	return CommandPrefix{normalized_tokens: prefix.tokens, display: prefix.display}
}

/// Extracts a regex pattern and display name from a terminal command.
///
/// Returns `None` for commands starting with `./`, `/`, or other path-like prefixes.
/// This is a deliberate security decision: we only allow pattern-based "always allow"
/// rules for well-known command names (like `cargo`, `npm`, `git`), not for arbitrary
/// scripts or absolute paths which could be manipulated by an attacker.
pub fn extract_terminal_permission_pattern(command &string, host &Host) ?PermissionPattern {
	pattern := extract_terminal_pattern(command, host) or { return none }
	display_name := extract_terminal_pattern_display(command, host) or { return none }
	return PermissionPattern{pattern: pattern, display_name: display_name}
}

pub fn extract_terminal_pattern(command &string, host &Host) ?string {
	prefix := extract_command_prefix(command, host) or { return none }
	tokens := prefix.normalized_tokens
	if tokens.len == 0 { return none }
	if tokens.len == 1 {
		escaped := escape_for_pattern(&tokens[0])
		return '^${escaped}\\b'
	}
	mut preceding := []string{}
	for index in 0 .. tokens.len - 1 {
		preceding << escape_for_pattern(&tokens[index])
	}
	first := preceding.join('\\s+')
	last := escape_for_pattern(&tokens[tokens.len - 1])
	return '^${first}\\s+${last}(\\s|$)'
}

pub fn extract_terminal_pattern_display(command &string, host &Host) ?string {
	prefix := extract_command_prefix(command, host) or { return none }
	return prefix.display
}

/// Extracts patterns for ALL commands in a pipeline, not just the first one.
///
/// For a command like `"cargo test 2>&1 | tail"`, this returns patterns for
/// both `cargo` and `tail`. Path-based commands (e.g. `./script.sh`) are
/// filtered out, and duplicate command names are deduplicated while preserving
/// order.
pub fn extract_all_terminal_patterns(command &string, host &Host) []PermissionPattern {
	commands := host.extract_commands(command) or { return []PermissionPattern{} }
	mut results := []PermissionPattern{}
	for cmd in commands {
		permission_pattern := extract_terminal_permission_pattern(&cmd, host) or { continue }
		mut duplicate := false
		for prior in results {
			if prior.pattern == permission_pattern.pattern && prior.display_name == permission_pattern.display_name {
				duplicate = true
				break
			}
		}
		if duplicate { continue }
		results << permission_pattern
	}
	return results
}

pub fn extract_path_pattern(path &string, host &Host) ?string {
	parent := host.path_parent(path) or { return none }
	if !parent.valid_utf8 { return none }
	parent_str := normalize_separators(&parent.text)
	if parent_str.len == 0 || parent_str == '/' { return none }
	escaped := escape_for_pattern(&parent_str)
	return '^${escaped}/'
}

pub fn extract_path_pattern_display(path &string, host &Host) ?string {
	parent := host.path_parent(path) or { return none }
	if !parent.valid_utf8 { return none }
	parent_str := normalize_separators(&parent.text)
	if parent_str.len == 0 || parent_str == '/' { return none }
	return '${parent_str}/'
}

pub fn common_parent_dir(path_a &string, path_b &string, host &Host) ?PathValue {
	parent_a := host.path_parent(path_a) or { return none }
	parent_b := host.path_parent(path_b) or { return none }
	mut common_count := 0
	limit := if parent_a.components.len < parent_b.components.len { parent_a.components.len } else { parent_b.components.len }
	for index in 0 .. limit {
		if parent_a.components[index].kind != parent_b.components[index].kind
			|| parent_a.components[index].text != parent_b.components[index].text { break }
		common_count++
	}
	if common_count == 0 { return none }
	common := parent_a.components[..common_count].clone()
	return host.collect_path_components(&common)
}

pub fn extract_copy_move_pattern(input &string, host &Host) ?string {
	separator := input.index('\n') or { return none }
	source := (*input)[..separator]
	dest := (*input)[separator + 1..]
	common := common_parent_dir(&source, &dest, host) or { return none }
	if !common.valid_utf8 { return none }
	common_str := normalize_separators(&common.text)
	if common_str.len == 0 || common_str == '/' { return none }
	escaped := escape_for_pattern(&common_str)
	return '^${escaped}/'
}

pub fn extract_copy_move_pattern_display(input &string, host &Host) ?string {
	separator := input.index('\n') or { return none }
	source := (*input)[..separator]
	dest := (*input)[separator + 1..]
	common := common_parent_dir(&source, &dest, host) or { return none }
	if !common.valid_utf8 { return none }
	common_str := normalize_separators(&common.text)
	if common_str.len == 0 || common_str == '/' { return none }
	return '${common_str}/'
}

pub fn extract_url_pattern(url &string, host &Host) ?string {
	parsed := host.parse_url(url) or { return none }
	domain := parsed.host or { return none }
	escaped := escape_for_pattern(&domain)
	return '^https?://${escaped}'
}

pub fn extract_url_pattern_display(url &string, host &Host) ?string {
	parsed := host.parse_url(url) or { return none }
	domain := parsed.host or { return none }
	return domain.clone()
}
