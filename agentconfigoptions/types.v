// SPDX-License-Identifier: GPL-3.0-or-later
// crates/agent_ui/src/config_options.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module agentconfigoptions

import sync.arc

pub const picker_threshold = 5

pub enum Category {
	model
	thought_level
	mode
	speed
	other
}

pub enum ConfigKind {
	select
	boolean
	unsupported
}

pub enum OptionsKind {
	ungrouped
	grouped
	unsupported
}

pub enum ValueKind {
	value_id
	boolean
}

pub struct ConfigValue implements IClone {
pub:
	kind    ValueKind
	id      string
	boolean bool
}

pub struct SelectValue implements IClone {
pub:
	value       string
	name        string
	description ?string
}

pub struct SelectGroup implements IClone {
pub:
	name    string
	options []SelectValue
}

pub struct SelectOptions implements IClone {
pub:
	kind    OptionsKind
	options []SelectValue
	groups  []SelectGroup
}

pub struct SessionConfigOption implements IClone {
pub:
	config_id       string
	name            string
	description     ?string
	category        ?Category
	kind            ConfigKind
	options         SelectOptions
	current_value   string
	current_boolean bool
}

pub struct ConfigOptionValue implements IClone {
pub:
	value       string
	name        string
	description ?string
	group       ?string
}

pub enum EntryKind {
	separator
	option
}

pub struct PickerEntry implements IClone {
pub:
	kind   EntryKind
	title  string
	option ConfigOptionValue
}

pub struct SearchCandidate implements IClone {
pub:
	index int
	name  string
	text  string
}

pub struct SearchRequest implements IClone {
pub:
	candidates []SearchCandidate
	query      string
}

pub struct ConfigRequest implements IClone {
pub:
	session_id string
	config_id  string
	value      ConfigValue
}

pub struct DefaultRequest implements IClone {
pub:
	server_id     string
	filesystem_id string
	config_id     string
	value         ConfigValue
}

pub struct FavoriteRequest implements IClone {
pub:
	server_id     string
	filesystem_id string
	config_id     string
	value_id      string
	favorite      bool
}

// These callbacks are the missing protocol/search/settings services. They own
// their requests and return the authoritative protocol response, not a guessed
// echo. A native host can retain a request while scheduling asynchronous work.
pub struct Backend {
pub:
	session_id    string
	server_id     string
	filesystem_id string
	set_option    fn (ConfigRequest) ![]SessionConfigOption = unavailable_set
	save_default  fn (DefaultRequest) !                     = unavailable_default
	save_favorite fn (FavoriteRequest) !                    = unavailable_favorite
	search        fn (SearchRequest) ![]int                 = unavailable_search
}

fn unavailable_set(_ ConfigRequest) ![]SessionConfigOption {
	return error('AgentSessionConfigOptions.set_config_option adapter unavailable')
}

fn unavailable_default(_ DefaultRequest) ! {
	return error('AgentServer.set_default_config_option / Fs adapter unavailable')
}

fn unavailable_favorite(_ FavoriteRequest) ! {
	return error('AgentServer.toggle_favorite_config_option_value / Fs adapter unavailable')
}

fn unavailable_search(_ SearchRequest) ![]int {
	return error('model_search / fuzzy_nucleo adapter unavailable')
}

pub fn backend(value Backend) arc.Arc[Backend] { return arc.new(value) }

// Mutable GPUI/application state is supplied explicitly. watch_revision and
// settings_revision are delivered native watch/global-settings notifications;
// the view methods implement the handlers rather than claiming a native loop.
pub struct Runtime {
pub mut:
	options            []SessionConfigOption
	read_only          bool
	description_format string = 'plain'
	documentation_side string = 'right'
	favorites          map[string][]string
	workspace_alive    bool = true
	notifications      int
	errors             []string
	dismiss_events     int
	watch_revision     u64
	settings_revision  u64
	default_updates    []DefaultRequest
	favorite_updates   []FavoriteRequest
}

pub fn (runtime &Runtime) options_for_id(id &string) ?SessionConfigOption {
	for option in runtime.options { if option.config_id == *id { return option.clone() } }
	return none
}

fn (runtime &Runtime) favorites_for(id &string) []string {
	if *id in runtime.favorites { return runtime.favorites[*id].clone() }
	return []string{}
}

pub struct Binding implements IClone {
pub:
	label  string
	action string
}

pub enum UiActionKind {
	none
	toggle_picker
	toggle_boolean
	open_overflow
	open_submenu
	choose_option
	toggle_favorite
}

pub struct UiAction implements IClone {
pub:
	kind      UiActionKind
	config_id string
	value_id  string
	desired   bool
	index     int
}

// A complete owned render projection: properties retain the source styling,
// accessibility and layout decisions; actions route back through local methods.
pub struct UiNode implements IClone {
pub:
	kind               string
	id                 string
	label              string
	aria_label         string
	description        ?string
	description_format string
	tooltip            string
	bindings           []Binding
	properties         map[string]string
	children           []UiNode
	action             UiAction
	selected           bool
	checked            bool
}

pub struct DocumentationAside implements IClone {
pub:
	index  int
	text   string
	format string
	side   string
}

pub struct HoverDescription implements IClone {
pub:
	index       int
	description string
}

pub struct ConfigOptionPickerDelegate {
pub:
	owner arc.Arc[Backend]
	id    arc.Arc[string]
pub mut:
	filtered_entries     []PickerEntry
	all_options          []ConfigOptionValue
	option_description   ?string
	selection            int
	selected_description ?HoverDescription
	favorites            []string
	query                string
	pending_query_reset  bool
	settings_revision    u64
}

pub struct ConfigOptionPicker {
pub mut:
	delegate ConfigOptionPickerDelegate
pub:
	searchable     bool
	embedded       bool
	reopenable     bool = true
	show_scrollbar bool = true
	width_rems     f64  = 20.0
}

pub struct ConfigOptionSelector {
pub:
	owner               arc.Arc[Backend]
	id                  arc.Arc[string]
	is_response_control bool
pub mut:
	pickers   []ConfigOptionPicker
	menu_open bool
}

pub struct ConfigOptionsView {
pub:
	owner arc.Arc[Backend]
pub mut:
	selectors      []ConfigOptionSelector
	has_overflow   bool
	overflow_open  bool
	watch_revision u64
}
