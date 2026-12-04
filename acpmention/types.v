// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/acp_thread/src/mention.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module acpmention

pub enum MentionKind {
	file
	pasted_image
	directory
	symbol
	thread
	rule
	diagnostics
	selection
	fetch
	terminal_selection
	git_diff
	merge_conflict
	skill
}

pub enum PathStyle {
	posix
	windows
}

pub struct LineRange {
pub:
	start u32
	end   u32
}

// Rust's tagged enum is represented by a discriminator and owned payloads.
// Every constructor initializes only its active payload. Strings move into
// MentionUri; IClone is the explicit independent-copy equivalent of Clone.
pub struct MentionUri implements IClone, Drop {
pub mut:
	kind       MentionKind
	path       string
	has_path   bool
	label      string
	line_range LineRange
	column     ?u32
	thread_id  string
	// Deprecated: retained for threads from before rules became skills.
	// Preserve the opaque prompt-store JSON id verbatim for older clients.
	rule_id_json     string
	include_errors   bool = true
	include_warnings bool
	url              string
	line_count       u32
	base_ref         string
	source           string
}

// V currently needs an explicit resource owner to enforce references returned
// from accessors. This is a real destructor, not an empty marker: custom Drop
// replaces automatic field cleanup, so every independently owned string is
// released here exactly once. Scalar ranges/options have no owned storage.
fn (mut mention MentionUri) drop() {
	unsafe {
		mention.path.free()
		mention.label.free()
		mention.thread_id.free()
		mention.rule_id_json.free()
		mention.url.free()
		mention.base_ref.free()
		mention.source.free()
	}
}

// MentionLink carries the same borrow as Rust MentionLink<'a>.
pub struct MentionLink['a] {
	mention &'a MentionUri
}

pub fn (mention &'a MentionUri) as_link['a]() MentionLink['a] {
	return MentionLink['a]{ mention: mention }
}

pub fn (link &MentionLink['a]) str['a]() string {
	// Match buffer line-ending normalization so link length matches inserted text.
	name := link.mention.name().replace('\r\n', '\n').replace('\r', '\n')
	return '[@${name}](${link.mention.to_uri()})'
}

// The absolute path this mention refers to, if it refers to one. The returned
// reference borrows the mention and cannot outlive or consume its owner.
pub fn (mention &'a MentionUri) abs_path['a]() ?&'a string {
	if mention.kind in [.file, .directory, .symbol, .skill]
		|| (mention.kind == .selection && mention.has_path) {
		return &mention.path
	}
	return none
}

pub fn default_include_errors() bool {
	return true
}

// Placeholder rule id for legacy mentions: older Zed versions deserialize this
// shape as prompt_store::PromptId.
pub fn default_deprecated_rule_id() string {
	return '{"User":{"uuid":"00000000-0000-0000-0000-000000000000"}}'
}

// Missing UI/file-icons services are explicit typed callbacks. Falling back to
// the standard icon is the original behavior when FileIcons has no match.
pub struct IconHost {
pub:
	file_icon   fn (&string) ?string       = missing_icon
	folder_icon fn (bool, &string) ?string = missing_folder_icon
	icon_path   fn (IconName) string       = default_icon_path
}

pub enum IconName {
	file
	image
	folder
	code
	thread
	reader
	warning
	terminal
	tool_web
	git_branch
	git_merge_conflict
	sparkle
}

fn missing_icon(_ &string) ?string { return none }

fn missing_folder_icon(_ bool, _ &string) ?string { return none }

fn default_icon_path(icon IconName) string { return 'icons/${icon}.svg' }

// project::path_suffix is supplied by the project module at integration time.
// The default preserves the path suffix behavior for independently compiled use.
pub struct PathHost {
pub:
	path_suffix fn (&string, int) string = default_path_suffix
}

fn default_path_suffix(path &string, detail int) string {
	components := path.replace('\\', '/').split('/').filter(it.len > 0)
	start := if components.len > detail + 1 { components.len - detail - 1 } else { 0 }
	return components[start..].join('/')
}
