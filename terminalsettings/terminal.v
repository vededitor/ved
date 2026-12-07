module terminalsettings

// Translation of terminal.rs. Original production documentation is retained in
// source_comments.v. Owning option payloads, maps, vectors and strings move;
// VenvSettingsContent explicitly borrows its parent configuration.

pub enum ShellKind {
	system
	program
	with_arguments
}

pub struct Shell implements IClone {
pub mut:
	kind           ShellKind
	program        string
	args           []string
	title_override ?string
}

pub enum WorkingDirectoryKind {
	current_file_directory
	current_project_directory
	first_project_directory
	always_home
	always
}

pub struct WorkingDirectory implements IClone {
pub mut:
	kind      WorkingDirectoryKind
	directory string
}

pub enum TerminalLineHeightKind {
	comfortable
	standard
	custom
}

pub struct TerminalLineHeight {
pub:
	kind   TerminalLineHeightKind
	custom f32
}

pub fn (height TerminalLineHeight) value() f32 {
	return match height.kind {
		.comfortable { f32(1.618) }
		.standard { f32(1.3) }
		.custom {
			if height.custom > 1 { height.custom } else { f32(1) }
		}
	}
}

pub enum ShowScrollbar {
	auto
	system
	always
	never
}

pub enum CursorShapeContent {
	block
	underline
	bar
	hollow
}

pub enum TerminalBlink {
	off
	terminal_controlled
	on
}

pub enum AlternateScroll {
	on
	off
}

pub enum TerminalBell {
	system
	off
}

pub enum CondaManager {
	auto
	conda
	mamba
	micromamba
}

pub enum ActivateScript {
	default
	csh
	fish
	nushell
	power_shell
	pyenv
}

pub enum TerminalDockPosition {
	left
	bottom
	right
}

pub struct ScrollbarSettingsContent {
pub mut:
	show ?ShowScrollbar
}

pub struct TerminalToolbarContent {
pub mut:
	breadcrumbs ?bool
}

pub struct VenvSettings implements IClone {
pub mut:
	enabled         bool
	activate_script ?ActivateScript
	// The presence bits preserve None versus Some(empty) across serde and merge.
	venv_name       string
	has_venv_name   bool
	directories     []string
	has_directories bool
	conda_manager   ?CondaManager
}

pub struct VenvSettingsContent['a] {
pub:
	activate_script ActivateScript
	venv_name       &'a string
	directories     &'a []string
	conda_manager   CondaManager
}

pub fn (settings &'a VenvSettings) as_option['a]() ?VenvSettingsContent['a] {
	if !settings.enabled { return none }
	return VenvSettingsContent['a]{
		activate_script: settings.activate_script or { ActivateScript.default }
		venv_name:       &settings.venv_name
		directories:     &settings.directories
		conda_manager:   settings.conda_manager or { CondaManager.auto }
	}
}

pub enum PathHyperlinkRegexKind {
	single_line
	multi_line
}

pub struct PathHyperlinkRegex implements IClone {
pub:
	kind  PathHyperlinkRegexKind
	text  string
	lines []string
}

pub fn single_line(text string) PathHyperlinkRegex { return PathHyperlinkRegex{ text: text } }

pub fn multi_line(lines []string) PathHyperlinkRegex {
	return PathHyperlinkRegex{ kind: .multi_line, lines: lines }
}

pub fn (entry &PathHyperlinkRegex) is_rest() bool {
	return entry.kind == .single_line && entry.text == '...'
}

pub fn (entry &PathHyperlinkRegex) regex_text() string {
	return if entry.kind == .single_line { entry.text.clone() } else { entry.lines.join('\n') }
}

pub struct PathHyperlinkRegexes implements IClone {
pub mut:
	entries []PathHyperlinkRegex
}

pub fn (mut current PathHyperlinkRegexes) merge_from(other &PathHyperlinkRegexes) {
	inherited := current.entries.clone()
	mut result := []PathHyperlinkRegex{}
	mut seen_regex := map[string]bool{}
	mut seen_rest := map[string]bool{}
	for entry in other.entries {
		if entry.is_rest() {
			for inherited_entry in inherited {
				append_unique(mut result, mut seen_regex, mut seen_rest, &inherited_entry)
			}
		} else {
			append_unique(mut result, mut seen_regex, mut seen_rest, &entry)
		}
	}
	current.entries = result
}

fn append_unique(mut result []PathHyperlinkRegex, mut seen_regex map[string]bool, mut seen_rest map[string]bool, entry &PathHyperlinkRegex) {
	text := entry.regex_text()
	if entry.is_rest() {
		if text in seen_rest { return }
		seen_rest[text] = true
	} else {
		if text in seen_regex { return }
		seen_regex[text] = true
	}
	result << entry.clone()
}

// Sibling newtypes are represented by their wire-compatible scalar values.
// Font feature tags keep the original boolean-or-unsigned-integer payload.
pub type FontFeature = bool | u32

pub struct ProjectTerminalSettingsContent implements IClone {
pub mut:
	shell                     ?Shell
	working_directory         ?WorkingDirectory
	env                       ?map[string]string
	detect_venv               ?VenvSettings
	path_hyperlink_regexes    ?PathHyperlinkRegexes
	path_hyperlink_timeout_ms ?u64
}

pub struct TerminalSettingsContent implements IClone {
pub mut:
	project                  ProjectTerminalSettingsContent
	font_size                ?f32
	font_family              ?string
	font_fallbacks           ?[]string
	line_height              ?TerminalLineHeight
	font_features            ?map[string]FontFeature
	font_weight              ?f32
	cursor_shape             ?CursorShapeContent
	blinking                 ?TerminalBlink
	alternate_scroll         ?AlternateScroll
	option_as_meta           ?bool
	copy_on_select           ?bool
	keep_selection_on_copy   ?bool
	open_links_in_mouse_mode ?bool
	button                   ?bool
	dock                     ?TerminalDockPosition
	starts_open              ?bool
	flexible                 ?bool
	default_width            ?f32
	default_height           ?f32
	max_scroll_history_lines ?u64
	scroll_multiplier        ?f32
	toolbar                  ?TerminalToolbarContent
	scrollbar                ?ScrollbarSettingsContent
	minimum_contrast         ?f32
	show_count_badge         ?bool
	bell                     ?TerminalBell
}

pub fn (mut current VenvSettings) merge_from(other &VenvSettings) {
	if !current.enabled || !other.enabled {
		current = other.clone()
		return
	}
	if value := other.activate_script { current.activate_script = value }
	if other.has_venv_name {
		current.venv_name = other.venv_name.clone()
		current.has_venv_name = true
	}
	if other.has_directories {
		current.directories = other.directories.clone()
		current.has_directories = true
	}
	if value := other.conda_manager { current.conda_manager = value }
}

pub fn (mut current Shell) merge_from(other &Shell) {
	if current.kind != other.kind {
		current = other.clone()
		return
	}
	current.program = other.program.clone()
	current.args = other.args.clone()
	if title := other.title_override { current.title_override = title.clone() }
}

pub fn (mut current TerminalToolbarContent) merge_from(other &TerminalToolbarContent) {
	if value := other.breadcrumbs { current.breadcrumbs = value }
}

pub fn (mut current ScrollbarSettingsContent) merge_from(other &ScrollbarSettingsContent) {
	if value := other.show { current.show = value }
}
