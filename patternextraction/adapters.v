module patternextraction

// External shell_command_parser, std::path, url::Url and Unicode boundaries.
// The production functions below do not guess shell or URL syntax. A missing
// parser returns none, so absent integration cannot create an allow rule.
pub struct TerminalCommandPrefix implements IClone {
pub:
	command string
	tokens []string
	display string
}

pub enum PathComponentKind {
	prefix
	root
	current
	parent
	normal
}

pub struct PathComponent implements IClone {
pub:
	kind PathComponentKind
	text string
}

pub struct PathValue implements IClone {
pub:
	text string
	components []PathComponent
	valid_utf8 bool = true
}

pub struct ParsedUrl implements IClone {
pub:
	host ?string
}

pub struct Host {
pub:
	extract_terminal_command_prefix fn (&string) ?TerminalCommandPrefix = missing_prefix
	extract_commands fn (&string) ?[]string = missing_commands
	path_parent fn (&string) ?PathValue = missing_parent
	collect_path_components fn (&[]PathComponent) PathValue = missing_collect
	parse_url fn (&string) ?ParsedUrl = missing_url
	is_alphanumeric fn (rune) bool = missing_alphanumeric
}

fn missing_prefix(_ &string) ?TerminalCommandPrefix { return none }
fn missing_commands(_ &string) ?[]string { return none }
fn missing_parent(_ &string) ?PathValue { return none }
fn missing_collect(_ &[]PathComponent) PathValue { panic('std::path component adapter is not installed') }
fn missing_url(_ &string) ?ParsedUrl { return none }
fn missing_alphanumeric(_ rune) bool { return false }

pub struct PermissionPattern implements IClone {
pub:
	pattern string
	display_name string
}
