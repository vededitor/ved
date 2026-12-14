// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import json2

pub struct UiAction implements IClone {
pub mut:
	kind     string
	id       string
	value    string
	boolean  bool
	selected bool
	payload  map[string]string
}

// GPUI owns actual elements and callback registration. This tree preserves the
// requested layout, conditional children, and actions for a host renderer.
pub struct UiElement implements IClone {
pub mut:
	kind               string
	id                 string
	text               string
	tooltip            string
	style              map[string]string
	children           []UiElement
	actions            []UiAction
	markdown           ?&acpthread.Markdown
	image              ?acpthread.ImageView
	markdown_style     MarkdownStyle
	code_span_resolver AgentCodeSpanResolver
}

pub struct MarkdownStyle implements IClone {
pub mut:
	code_block_style        map[string]string
	code_text_style         map[string]string
	font                    string = 'agent'
	text_color              string
	font_size               f64 = 14
	strikethrough           bool
	strikethrough_thickness f64
	strikethrough_color     string
	strikethrough_opacity   f64
}

pub fn themed_markdown_style(window &Window, cx &ViewContext) MarkdownStyle {
	return MarkdownStyle{ font: 'agent', text_color: cx.ui.theme.text, font_size: cx.ui.theme.agent_font_size }
}

pub struct UiTheme implements IClone {
pub mut:
	id                string
	text              string = 'text'
	text_muted        string = 'text_muted'
	border            string = 'border'
	panel_background  string = 'panel_background'
	editor_background string = 'editor_background'
	info_background   string = 'info_background'
	agent_font_size   f64    = 14
}

pub enum NotifyWhenAgentWaiting {
	primary_screen
	all_screens
	never
}

pub enum NotificationSoundPolicy {
	always
	when_hidden
	never
}

pub struct AgentUiSettings {
pub mut:
	sidebar_side               string
	notify_when_agent_waiting  NotifyWhenAgentWaiting  = .never
	play_sound_when_agent_done NotificationSoundPolicy = .never
	audio_enabled              bool
}

pub struct WorkspaceSnapshot implements IClone {
pub mut:
	id                       string
	available                bool
	terminal_panel_available bool
	agent_panel_visible      bool
	panel_exists             bool
	visible_conversation_id  string
	project_root_names       []string
}

pub struct MultiWorkspaceSnapshot implements IClone {
pub mut:
	sidebar_open             bool
	threads_list_view_active bool
	workspace_id             string
}

pub struct DisplaySnapshot implements IClone {
pub mut:
	id string
}

pub struct Window implements IClone {
pub mut:
	id              string
	focus_handle    string
	focus_ancestors []string
	active          bool = true
	multi_workspace ?MultiWorkspaceSnapshot
}

pub fn (window &Window) is_focused(handle string) bool {
	return window.focus_handle == handle
}

pub fn (window &Window) contains_focused(handle string) bool {
	return window.focus_handle == handle || handle in window.focus_ancestors
}

pub fn (mut window Window) focus(handle string, mut cx ViewContext) {
	window.focus_handle = handle.clone()
	cx.effect(HostEffect{
		kind:    'focus_handle'
		payload: {
			'handle': handle
			'window': window.id.clone()
		}
	})
}

pub struct NotificationWindow implements IClone {
pub mut:
	id             string
	display_id     string
	owner_id       string
	icon           string
	caption        string
	title          string
	project_name   ?string
	root_thread_id string
	root_work_dirs ?[]string
	root_title     ?string
	workspace      string
}

pub struct AvailableSkill implements IClone {
pub mut:
	name            string
	description     string
	source          string
	skill_file_path string
	warning         ?string
}

pub struct UiEnvironment {
pub mut:
	settings              AgentUiSettings
	theme                 UiTheme
	workspace             WorkspaceSnapshot
	primary_display       ?DisplaySnapshot
	displays              []DisplaySnapshot
	code_span_project     &CodeSpanProject = &CodeSpanProject{}
	next_notification_id  u64
	pending_notifications map[string]NotificationWindow
}

pub struct ElicitationFormState implements IClone {
pub mut:
	schema             acpthread.AcpElicitationSchema
	v1_string_patterns map[string]string
	values             acpthread.Metadata
	generation         u64
	validating         bool
	pending_submission ?FormSubmission
	errors             map[string]string
}

pub struct FormSubmission implements IClone {
pub mut:
	generation         u64
	values             acpthread.Metadata
	schema             acpthread.AcpElicitationSchema
	v1_string_patterns map[string]string
}

pub struct FormValidationResult implements IClone {
pub mut:
	valid   bool
	content acpthread.Metadata
	errors  map[string]string
}

pub enum FormUpdateKind {
	boolean
	single_select
	multi_select
	errors
}

pub struct FormUpdate implements IClone {
pub mut:
	kind       FormUpdateKind
	field_name string
	value      string
	boolean    bool
	selected   bool
	errors     map[string]string
}

// Schema validation, editor widgets, and the background executor belong to the
// external elicitation module. Completion must be provided by that adapter;
// beginning validation never fabricates successful form content.
pub fn new_elicitation_form_state(schema acpthread.AcpElicitationSchema, patterns map[string]string) ElicitationFormState {
	return ElicitationFormState{ schema: schema, v1_string_patterns: patterns }
}

pub fn (mut form ElicitationFormState) apply(update &FormUpdate) {
	match update.kind {
		.boolean {
			form.values.values[update.field_name] = acpthread.JsonValue(json2.Any(update.boolean))
		}
		.single_select {
			form.values.values[update.field_name] = acpthread.JsonValue(json2.Any(update.value.clone()))
		}
		.multi_select {
			mut values := []json2.Any{}
			if existing := form.values.values[update.field_name] {
				if existing is []json2.Any { values = existing.clone() }
			}
			mut updated := []json2.Any{}
			mut found := false
			for value in values {
				if value.str() == update.value {
					found = true
					if !update.selected { continue }
				}
				updated << value
			}
			if update.selected && !found {
				updated << acpthread.JsonValue(json2.Any(update.value.clone()))
			}
			form.values.values[update.field_name] = acpthread.JsonValue(json2.Any(updated))
		}
		.errors {
			form.errors = update.errors.clone()
			return
		}
	}
	form.generation++
}

pub fn (mut form ElicitationFormState) begin_submission() ?FormSubmission {
	if form.validating { return none }
	form.validating = true
	form.errors.clear()
	result := FormSubmission{
		generation:         form.generation
		values:             form.values.clone()
		schema:             form.schema.clone()
		v1_string_patterns: form.v1_string_patterns.clone()
	}
	form.pending_submission = result.clone()
	return result
}

pub fn (mut form ElicitationFormState) validation_matches_current_values(generation u64) bool {
	submission := form.pending_submission or { return false }
	if submission.generation != generation { return false }
	form.validating = false
	form.pending_submission = none
	return form.generation == generation && submission.values == form.values
}

pub struct ElicitationCardHandlers implements IClone {
pub mut:
	view_id string
	actions []string
}

pub fn should_render_elicitation(elicitation &acpthread.Elicitation) bool {
	return (elicitation.status == .pending && elicitation.request.mode in [.form, .url])
		|| (elicitation.status == .accepted && elicitation.request.mode == .url)
}

pub fn render_elicitation_card(index int, elicitation &acpthread.Elicitation, agent_name string, form ?ElicitationFormState, handlers &ElicitationCardHandlers) UiElement {
	mut result := UiElement{
		kind:  'elicitation_card'
		id:    elicitation.id.clone()
		text:  elicitation.request.message.clone()
		style: {
			'index':  index.str()
			'agent':  agent_name
			'mode':   elicitation.request.mode.str()
			'status': elicitation.status.str()
		}
	}
	if state := form {
		result.style['validating'] = state.validating.str()
		result.style['form_values'] = json2.encode(state.values.values)
		result.style['form_errors'] = state.errors.str()
	}
	for action in handlers.actions {
		result.actions << UiAction{
			kind:    action.clone()
			id:      elicitation.id.clone()
			payload: {
				'view': handlers.view_id.clone()
			}
		}
	}
	return result
}
