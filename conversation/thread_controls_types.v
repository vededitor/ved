// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

pub enum ResponseSpeed {
	standard
	fast
	ultrafast
}

pub enum ThreadModelResolution {
	ready
	unresolved
	unset
}

pub struct ThinkingEffortLevel implements IClone {
pub mut:
	value      string
	name       string
	is_default bool
}

pub struct LanguageModelSnapshot implements IClone {
pub mut:
	id                           string
	provider_id                  string
	name                         string
	supports_fast                bool
	supports_ultrafast           bool
	supports_thinking            bool
	split_token_display          bool
	disabling_thinking_default   bool
	disabling_thinking_by_effort map[string]bool
	effort_levels                []ThinkingEffortLevel
	max_output_tokens            ?u64
	refusal_fallback_model_id    ?string
}

pub fn (model &LanguageModelSnapshot) supports_speed(speed ResponseSpeed) bool {
	return match speed {
		.standard { true }
		.fast { model.supports_fast }
		.ultrafast { model.supports_ultrafast }
	}
}

pub fn (model &LanguageModelSnapshot) allows_disabling_thinking(effort ?string) bool {
	if level := effort {
		return model.disabling_thinking_by_effort[level] or { model.disabling_thinking_default }
	}
	return model.disabling_thinking_default
}

pub struct FastModeConfirmation implements IClone {
pub mut:
	title   string
	message string
}

pub struct PendingFastModeConfirmation implements IClone {
pub mut:
	provider_id  string
	model_id     string
	confirmation FastModeConfirmation
}

pub struct LanguageModelProviderSnapshot implements IClone {
pub mut:
	id                           string
	name                         string
	authenticated                bool
	missing_credentials_message  string
	authentication_error_message string
	fast_mode_confirmation       ?FastModeConfirmation
}

pub struct NativeThreadControls implements IClone {
pub mut:
	model                    ?LanguageModelSnapshot
	resolution               ThreadModelResolution = .unset
	selected_model_id        string
	selected_provider_id     string
	speed                    ?ResponseSpeed
	thinking_effort          ?string
	thinking_enabled         bool
	thread_only              bool
	can_reset_to_defaults    bool
	input_token_capacity     ?u64
	project_rule_entry_ids   []string
	model_selector_available bool
}

pub struct ThreadChangedBuffer implements IClone {
pub mut:
	id            string
	path          ?string
	absolute_path string
	root_path     string
	windows_paths bool
	icon          string
	lines_added   int
	lines_removed int
}

pub enum SkillLoadingIssueKind {
	load_failed
	description_too_long
	catalog_budget_exceeded
}

pub struct SkillLoadingIssue implements IClone {
pub mut:
	kind    SkillLoadingIssueKind
	path    string
	message string
}

pub enum SandboxNetworkKind {
	blocked
	restricted
	unrestricted
}

pub struct SandboxNetworkPolicy implements IClone {
pub mut:
	kind            SandboxNetworkKind
	allowed_domains []string
}

pub struct SandboxPolicySnapshot implements IClone {
pub mut:
	filesystem_unrestricted bool
	writable_paths          []string
	network                 SandboxNetworkPolicy
}

pub struct ThreadSandboxSnapshot implements IClone {
pub mut:
	unsandboxed bool
	policy      SandboxPolicySnapshot
}

pub struct VerifiedSandboxStatus implements IClone {
pub mut:
	settings_sandbox        ThreadSandboxSnapshot
	thread_sandbox          ThreadSandboxSnapshot
	baseline_writable_paths []string
}

pub struct SandboxStatusRefresh implements IClone {
pub mut:
	key        string
	ready      ?VerifiedSandboxStatus
	request_id u64
}

pub struct WritableEntryDisplay implements IClone {
pub mut:
	path         string
	isolated_tmp bool
}

pub struct SandboxFsDisplay implements IClone {
pub mut:
	unrestricted bool
	entries      []WritableEntryDisplay
}

pub struct SandboxPolicyDisplay implements IClone {
pub mut:
	fs      SandboxFsDisplay
	network SandboxNetworkPolicy
}

pub struct ThreadControlContinuation implements IClone {
pub mut:
	id             u64
	kind           string
	model_id       string
	selected_model ?LanguageModelSnapshot
	session_id     string
	completed      bool
	error          ?string
}

pub struct ThreadControlsState implements IClone {
pub mut:
	viewport_first                 ?int
	viewport_last                  ?int
	compaction_expanded            map[int]bool
	sandbox_status                 ?VerifiedSandboxStatus
	sandbox_status_key             ?string
	pending_sandbox_status_key     ?string
	pending_sandbox_request        u64
	pending_actions                map[u64]ThreadControlContinuation
	permission_dropdown_open       bool
	add_context_menu_open          bool
	thinking_effort_menu_open      bool
	fast_mode_menu_open            bool
	config_options_read_only       bool
	config_actions_handled         map[string]bool
	config_response_controls       []UiElement
	skill_loading_issues           []SkillLoadingIssue
	dismissed_skill_loading_issues []SkillLoadingIssue
}

// Language registry, sandbox verification, repository diffs and native model
// settings belong to other modules. These are the host's owned read snapshots.
pub struct ThreadControlsContext {
pub mut:
	native_threads                  map[string]NativeThreadControls
	providers                       []LanguageModelProviderSnapshot
	available_models                []LanguageModelSnapshot
	changed_buffers                 map[string][]ThreadChangedBuffer
	sandbox_refresh                 map[string]SandboxStatusRefresh
	fast_mode_warning_dismissed     map[string]bool
	max_content_width               ?int
	opaque_window                   bool = true
	has_editor_selection            bool
	has_terminal_selection          bool
	global_agents_md_loaded         bool
	project_entry_paths             map[string]string
	platform                        string = 'linux'
	upgrade_url                     string
	supports_additional_directories map[string]bool
	visible_worktree_counts         map[string]int
}

fn ctrl_action(kind string, payload map[string]string) UiAction {
	return UiAction{ kind: 'thread_control.' + kind, payload: payload }
}

fn ctrl_label(text string) UiElement { return UiElement{ kind: 'label', text: text } }

fn ctrl_button(id string, label string, action string, payload map[string]string) UiElement {
	return UiElement{
		kind:    'button'
		id:      id
		text:    label
		actions: [ctrl_action(action, payload)]
		style:   {
			'label_size': 'small'
		}
	}
}

fn ctrl_disabled(button UiElement, disabled bool) UiElement {
	mut result := button.clone()
	result.style['disabled'] = disabled.str()
	return result
}

fn ctrl_callout(title string, description string, severity string, children []UiElement) UiElement {
	return UiElement{
		kind:     'callout'
		text:     title
		tooltip:  description
		children: children
		style:    {
			'severity': severity
			'icon':     if severity == 'error' {
				'x_circle'
			} else if severity == 'info' {
				'info'
			} else {
				'warning'
			}
		}
	}
}

fn ctrl_with_border(element UiElement, border string) UiElement {
	mut result := element.clone()
	result.style['border_position'] = border
	return result
}

fn ctrl_divider() UiElement {
	return UiElement{
		kind:  'divider'
		style: {
			'direction': 'horizontal'
			'color':     'border'
		}
	}
}

fn ctrl_native(view &ThreadView, cx &ViewContext) ?NativeThreadControls {
	view.as_native_thread(cx) or { return none }
	if native := cx.thread_controls.native_threads[view.session_id] { return native.clone() }
	return none
}

// External agent_ui::humanize_token_count adapter preserves integer rounding.
fn ctrl_humanize_tokens(tokens u64) string {
	if tokens < 1000 { return tokens.str() }
	if tokens < 10000 {
		thousands := tokens / 1000
		hundreds := (tokens % 1000 + 50) / 100
		if hundreds == 0 { return '${thousands}k' }
		if hundreds == 10 { return '${thousands + 1}k' }
		return '${thousands}.${hundreds}k'
	}
	if tokens < 1000000 { return '${(tokens + 500) / 1000}k' }
	if tokens < 10000000 {
		millions := tokens / 1000000
		hundred_thousands := (tokens % 1000000 + 50000) / 100000
		if hundred_thousands == 0 { return '${millions}M' }
		if hundred_thousands == 10 { return '${millions + 1}M' }
		return '${millions}.${hundred_thousands}M'
	}
	return '${(tokens + 500000) / 1000000}M'
}

fn ctrl_bound_style(cx &ViewContext) map[string]string {
	mut style := {
		'width':       'full'
		'min_width':   '0'
		'flex_shrink': '1'
		'flex_grow':   '0'
	}
	if max_width := cx.thread_controls.max_content_width { style['flex_basis'] = max_width.str() }
	return style
}
