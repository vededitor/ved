module toolpermissionssetup

import sync.arc

@[noinit]
pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut owner Resource) drop() { owner.release(owner.id) }

pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] {
	return arc.new(Resource{ id: id, release: release })
}

pub enum ToolPermissionMode {
	allow
	deny
	confirm
}

pub struct Decision implements IClone {
pub:
	mode   ToolPermissionMode
	reason string
}

pub struct ShellKind {
pub:
	name string
}

pub struct ToolInfo {
pub:
	id                string
	name              string
	description       string
	regex_explanation string
}

pub struct CompiledRule implements Drop {
pub mut:
	pattern string
	regex   arc.Arc[Resource]
}

@[markused]
pub fn (mut rule CompiledRule) drop() {
	rule.regex.drop()
	rule.pattern = ''.to_owned()
}

pub struct InvalidPatternView implements IClone {
pub:
	pattern   string
	rule_type string
	error     string
}

pub struct ToolRules implements Drop {
pub mut:
	default_mode     ?ToolPermissionMode
	always_allow     []CompiledRule
	always_deny      []CompiledRule
	always_confirm   []CompiledRule
	invalid_patterns []InvalidPatternView
}

@[markused]
pub fn (mut rules ToolRules) drop() {
	rules.always_allow = []CompiledRule{}
	rules.always_deny = []CompiledRule{}
	rules.always_confirm = []CompiledRule{}
	rules.invalid_patterns = []InvalidPatternView{}
}

pub struct Permissions implements Drop {
pub mut:
	default_mode ToolPermissionMode = .confirm
	tools        map[string]ToolRules
}

@[markused]
pub fn (mut permissions Permissions) drop() { permissions.tools = map[string]ToolRules{} }

pub struct ToolRulesView {
pub:
	default_mode     ToolPermissionMode
	always_allow     []string
	always_deny      []string
	always_confirm   []string
	invalid_patterns []InvalidPatternView
}

pub struct MatchedPattern implements IClone {
pub:
	pattern       string
	rule_type     ToolPermissionMode
	is_overridden bool
}

pub struct Highlight {
pub:
	start      int
	end        int
	background string
}

pub struct StyledText {
pub:
	text       string
	highlights []Highlight
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct SettingsWindow implements Drop {
pub mut:
	identity               arc.Arc[Resource]
	regex_validation_error []string
}

@[markused]
pub fn (mut window SettingsWindow) drop() {
	window.identity.drop()
	window.regex_validation_error = []string{}
}

pub fn (window &'a SettingsWindow) identity['a]() &'a arc.Arc[Resource] { return &window.identity }

pub struct RuleContent implements IClone {
pub mut:
	pattern        string
	case_sensitive ?bool
}

pub struct RuleList implements IClone {
pub mut:
	present bool
	entries []RuleContent
}

pub struct ToolRulesContent implements IClone {
pub mut:
	default_mode   ?ToolPermissionMode
	always_allow   RuleList
	always_deny    RuleList
	always_confirm RuleList
}

pub struct SettingsContent {
pub mut:
	agent_present       bool
	permissions_present bool
	default_mode        ?ToolPermissionMode
	tools               map[string]ToolRulesContent
}

pub enum WriteKind {
	save
	update
	delete
	global_default
	tool_default
}

// A native settings callback owns its filesystem and captured input until invoked or cancelled.
pub struct SettingsWrite implements Drop {
pub mut:
	fs          arc.Arc[Resource]
	kind        WriteKind
	tool_name   string
	rule_type   ToolPermissionMode
	old_pattern string
	pattern     []string
}

@[markused]
pub fn (mut write SettingsWrite) drop() {
	write.fs.drop()
	write.tool_name = ''.to_owned()
	write.old_pattern = ''.to_owned()
	write.pattern = []string{}
}

// The missing GPUI renderer consumes this tree, including owned callback inputs.
pub struct Element implements Drop {
pub mut:
	kind           string
	id             string
	text           string
	attrs          []string
	children       []Element
	highlights     []Highlight
	owners         []arc.Arc[Resource]
	windows        []arc.Weak[Resource]
	action         string
	confirm_action string
	tool_id        string
	pattern        string
	mode           ToolPermissionMode
	scroll_step    f32
}

@[markused]
pub fn (mut element Element) drop() {
	element.children = []Element{}
	element.owners = []arc.Arc[Resource]{}
	element.windows = []arc.Weak[Resource]{}
	element.kind = ''.to_owned()
	element.id = ''.to_owned()
	element.text = ''.to_owned()
	element.attrs = []string{}
	element.highlights = []Highlight{}
	element.action = ''.to_owned()
	element.confirm_action = ''.to_owned()
	element.tool_id = ''.to_owned()
	element.pattern = ''.to_owned()
}

pub type RenderToolFn = fn (window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element

// Required native dependency contracts; no parser, regex or permission-engine success defaults.
pub interface Host {
mut:
	permissions() arc.Arc[Permissions]
	regex_matches(regex &Resource, input &string) bool
	extract_commands(input &string) ?[]string
	system_shell() ShellKind
	permission_from_input(tool_id &string, inputs []string, permissions &Permissions, shell ShellKind) Decision
	compile_regex(pattern &string) !arc.Arc[Resource]
	fs() arc.Arc[Resource]
	schedule_settings_write(write SettingsWrite)
	buffer_font_family() string
	keyed_editor(id string, placeholder string, font_family string, font_size f32) arc.Arc[Resource]
	editor_text(editor &Resource) string
	observe_editor(editor &Resource, observer &Resource) arc.Arc[Resource]
	detach_subscription(subscription arc.Arc[Resource])
	focus_next()
	focus_previous()
	scroll_offset(scroll &Resource) Point
	set_scroll_offset(scroll &Resource, point Point)
	push_subpage(window &Resource, title string, parent string, path ?string, scroll bool, render RenderToolFn)
	notify(window_id u64)
	log_error(message string)
}
