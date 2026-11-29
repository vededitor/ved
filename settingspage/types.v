// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

pub const user = u8(1)
pub const project = u8(4)
pub const server = u8(8)

// The external SettingsContent types contain scalars, collections, optional
// objects, and data-carrying enums. This owned tree preserves their structure;
// an absent map key is Option::None, distinct from a present None enum payload.
pub enum ValueKind {
	null_value
	boolean
	integer
	unsigned
	floating
	text
	list
	object
	variant
	unimplemented
}

pub struct Value implements IClone {
pub mut:
	kind     ValueKind
	boolean  bool
	integer  i64
	unsigned u64
	number   f64
	text     string
	items    []Value
	fields   map[string]Value
	tag      string
}

pub fn sv_bool(value bool) Value { return Value{ kind: .boolean, boolean: value } }

pub fn sv_int(value i64) Value { return Value{ kind: .integer, integer: value } }

pub fn sv_uint(value u64) Value { return Value{ kind: .unsigned, unsigned: value } }

pub fn sv_float(value f64) Value { return Value{ kind: .floating, number: value } }

pub fn sv_text(value string) Value { return Value{ kind: .text, text: value } }

pub fn sv_list(value []Value) Value { return Value{ kind: .list, items: value } }

pub fn sv_object(value map[string]Value) Value { return Value{ kind: .object, fields: value } }

pub fn sv_variant(tag string, fields map[string]Value) Value {
	return Value{ kind: .variant, tag: tag, fields: fields }
}

pub fn (value &Value) variant_name() string {
	return if value.kind == .variant { value.tag.clone() } else { '' }
}

pub fn (value &Value) field(name string) ?Value {
	if item := value.fields[name] { return item.clone() }
	return none
}

pub fn (value &Value) payload() ?Value { return value.field('value') }

pub struct SettingsContent implements IClone {
pub mut:
	root Value = Value{ kind: .object }
}

pub type FieldPicker = fn (&SettingsContent, &PageContext) ?Value
pub type FieldWriter = fn (mut SettingsContent, ?Value, &PageContext)
pub type OrganizationPicker = fn (&OrganizationConfiguration) ?Value
pub type DynamicPicker = fn (&SettingsContent, &PageContext) ?int
pub type PageItemsBuilder = fn (&PageContext) []SettingsPageItem
pub type ActionHandler = fn (mut PageWindow, mut PageContext)

pub struct SettingField implements IClone {
pub mut:
	json_path             ?string
	path                  string
	fallback_paths        []string
	default_value         ?Value
	language              bool
	unimplemented         bool
	pick_fn               ?FieldPicker
	write_fn              ?FieldWriter
	organization_override ?OrganizationPicker
	value_type            string
	source_line           int
}

pub struct SettingsFieldMetadata implements IClone {
pub mut:
	placeholder                 ?string
	should_do_titlecase         ?bool
	display_confirm_button      bool
	display_clear_button        bool
	confirm_on_focus_out        bool
	treat_missing_text_as_empty bool
}

pub struct SettingItem implements IClone {
pub mut:
	title       string
	description string
	field       SettingField
	metadata    ?SettingsFieldMetadata
	files       u8
	source_line int
}

pub struct DynamicItem implements IClone {
pub mut:
	discriminant      SettingItem
	pick_discriminant DynamicPicker = empty_dynamic_picker
	fields            [][]SettingItem
	source_line       int
}

pub enum SubPageType {
	other
	language
	skill_creator
}

pub struct SubPageLink implements IClone {
pub mut:
	title          string
	page_type      SubPageType
	description    ?string
	search_aliases []string
	json_path      ?string
	in_json        bool
	files          u8
	renderer       string
	items_fn       ?PageItemsBuilder
	source_line    int
}

pub struct ActionLink implements IClone {
pub mut:
	title       string
	description ?string
	button_text string
	files       u8
	handler     ActionHandler = empty_page_action
	source_line int
}

pub enum PageItemKind {
	section_header
	setting
	dynamic
	subpage
	action
}

pub struct SettingsPageItem implements IClone {
pub mut:
	kind        PageItemKind
	header      string
	setting     SettingItem
	dynamic     DynamicItem
	subpage     SubPageLink
	action      ActionLink
	source_line int
}

pub struct SettingsPage implements IClone {
pub mut:
	title string
	items []SettingsPageItem
}

pub fn section(title string) SettingsPageItem {
	return SettingsPageItem{ kind: .section_header, header: title }
}

pub fn setting(item SettingItem) SettingsPageItem {
	return SettingsPageItem{ kind: .setting, source_line: item.source_line, setting: item }
}

pub fn dynamic(item DynamicItem) SettingsPageItem {
	return SettingsPageItem{ kind: .dynamic, source_line: item.source_line, dynamic: item }
}

pub fn subpage(item SubPageLink) SettingsPageItem {
	return SettingsPageItem{ kind: .subpage, source_line: item.source_line, subpage: item }
}

pub fn action(item ActionLink) SettingsPageItem {
	return SettingsPageItem{ kind: .action, source_line: item.source_line, action: item }
}

pub enum SystemAppearance {
	light
	dark
}

pub struct OrganizationConfiguration implements IClone {
pub mut:
	edit_prediction_feedback_enabled bool = true
	agent_thread_feedback_enabled    bool = true
	assistant_enabled                bool = true
}

@[heap]
pub struct PageWindow {
pub mut:
	id              string
	original_window ?string
	available       bool = true
	active          bool
	removed         bool
}

pub struct PageEffect implements IClone {
pub mut:
	kind      string
	window_id string
	action    string
	renderer  string
	payload   map[string]string
}

pub struct PageElement implements IClone {
pub mut:
	kind     string
	title    string
	renderer string
	items    []SettingsPageItem
}

pub struct PageContext {
pub mut:
	active_language                ?string
	language_names                 []string
	feature_flag_overrides_enabled bool
	system_appearance              SystemAppearance
	defaults                       SettingsContent
	organization                   ?OrganizationConfiguration
	windows                        map[string]&PageWindow
	window_update_errors           map[string]string
	effects                        []PageEffect
	logs                           []string
}

fn empty_dynamic_picker(_ &SettingsContent, _ &PageContext) ?int { return none }

fn empty_page_action(mut _ PageWindow, mut _ PageContext) {}

pub fn all_language_names(cx &PageContext) []string {
	return cx.language_names.filter(it != 'Zed Keybind Context').clone()
}

pub fn dispatch_page_action(name string, mut window PageWindow, mut cx PageContext) {
	cx.effects << PageEffect{ kind: 'dispatch_action', window_id: window.id.clone(), action: name }
}

pub fn activate_page_window(mut window PageWindow, mut cx PageContext) {
	window.active = true
	cx.effects << PageEffect{ kind: 'activate_window', window_id: window.id.clone() }
}

pub fn remove_page_window(mut window PageWindow, mut cx PageContext) {
	window.removed = true
	window.available = false
	cx.effects << PageEffect{ kind: 'remove_window', window_id: window.id.clone() }
}

pub fn open_audio_test_window(mut window PageWindow, mut cx PageContext) {
	cx.effects << PageEffect{ kind: 'open_audio_test_window', window_id: window.id.clone() }
}

// The local language-page closure builds its items here. Other page renderers
// are external GPUI modules and remain explicit host render requests.
pub fn (link &SubPageLink) render(mut window PageWindow, mut cx PageContext) PageElement {
	link.activate(mut cx)
	if build := link.items_fn {
		return PageElement{ kind: 'settings_page', title: link.title.clone(), items: build(&cx) }
	}
	cx.effects << PageEffect{ kind: 'render_subpage', window_id: window.id.clone(), renderer: link.renderer.clone() }
	return PageElement{ kind: 'external_page', title: link.title.clone(), renderer: link.renderer.clone() }
}

// The external SubPage lifecycle sets the language before its render callback
// and only clears it on close when that same page still owns the selection.
pub fn (link &SubPageLink) activate(mut cx PageContext) {
	if link.page_type == .language { cx.active_language = link.title.clone() }
}

pub fn (link &SubPageLink) deactivate(mut cx PageContext) {
	if link.page_type != .language { return }
	if active_language_matches(&cx, link.title) { cx.active_language = none }
}

fn active_language_matches(cx &PageContext, name string) bool {
	if language := cx.active_language { return language == name }
	return false
}
