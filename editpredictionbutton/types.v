// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed edit_prediction_button.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module editpredictionbutton

import sync.arc

pub enum Provider {
	none
	zed
	copilot
	codestral
	ollama
	open_ai_compatible_api
	mercury
}

pub enum Mode {
	eager
	subtle
}

pub enum CopilotStatus {
	unavailable
	error
	authorized
	starting
	signed_out
}

pub enum Color {
	none
	default_color
	muted
	error
	ignored
	accent
	success
	warning
}

pub enum ItemKind {
	entry
	separator
	header
	custom
	submenu
}

pub enum ActionKind {
	none
	configure_providers
	sign_in_copilot
	disable_copilot
	set_provider
	toggle_buffer
	toggle_language
	toggle_all
	set_mode
	toggle_data
	configure_excluded
	view_privacy
	predict_at_cursor
	rate_predictions
	copilot_next_edits
	open_url
	sign_out_copilot
	sign_in_zed
	learn_more
	upgrade_excluded
	account
	subscribe_limit
	upgrade_age
	experiment
	onboarding
	copilot_error
	reinstall_copilot
}

pub struct Project implements IClone {
pub:
	id      u64
	via_ssh bool
}

pub fn project(value Project) arc.Arc[Project] { return arc.new(value) }

pub struct File implements IClone {
pub:
	name    string
	enabled bool = true
}

pub struct Language implements IClone {
pub:
	name             string
	show_predictions bool = true
}

pub struct Icons implements IClone {
pub:
	base     string = 'ZedPredict'
	disabled string = 'ZedPredictDisabled'
}

pub struct Usage implements Copy {
pub:
	amount u64
	limit  ?u64
}

pub fn (usage Usage) over_limit() bool {
	if limit := usage.limit { return usage.amount >= limit }
	return false
}

pub struct DataCollection implements Copy {
pub:
	supported           bool
	enabled             bool
	project_open_source bool
	can_toggle          bool
}

pub struct Delegate implements IClone {
pub:
	id         u64
	icons      Icons
	usage      ?Usage
	data       DataCollection
	refreshing bool
}

pub struct EditorSnapshot implements IClone {
pub:
	id               u64
	focus_id         u64
	file             ?File
	language         ?Language
	show_predictions bool = true
	delegate         ?Delegate
}

pub struct User implements Copy {
pub:
	signed_in                 bool
	organization_disables_zed bool
	no_active_subscription    bool
	excluded_from_plan        bool
	off_for_plan              bool
	account_too_young         bool
	overdue_invoices          bool
}

pub struct Settings implements IClone {
pub mut:
	disable_ai         bool
	button             bool     = true
	provider           Provider = .copilot
	mode               Mode     = .eager
	globally_enabled   bool     = true
	languages          map[string]bool
	copilot_next_edits ?bool
	enterprise_uri     ?string
	ollama_model       ?string
	open_ai_configured bool
	disabled_globs     ?[]string
}

pub struct Store implements IClone {
pub:
	exists                   bool
	copilot_status           CopilotStatus
	copilot_error            string
	copilot_authenticated    bool
	codestral_key            bool
	mercury_key              bool
	mercury_payment_required bool
	staff                    bool
	copilot_auth_available   bool
	experiments              []string
	preferred_experiment     ?string
	active_experiment        ?string
}

pub struct Runtime implements IClone {
pub mut:
	settings              Settings
	user                  User
	store                 Store
	upsell_modal          bool
	rate_predictions_flag bool
	workspace_available   bool = true
	workspace_id          u64
	popover_deployed      bool
	line_height           f32    = 16
	alt_key               string = 'Alt'
	account_url           string = 'https://zed.dev/account'
	upgrade_url           string = 'https://zed.dev/upgrade'
	prediction_docs_url   string = 'https://zed.dev/docs/ai/edit-prediction'
	notifications         int
	errors                []string
}

// A captured UI action owns its strings; its menu retains the service owner.
pub struct Action implements IClone {
pub:
	kind        ActionKind
	provider    Provider
	language    string
	value       string
	enabled     bool
	mode        Mode
	focus_id    u64
	delegate_id u64
}

pub struct MenuItem implements IClone {
pub:
	kind                 ItemKind = .entry
	title                string
	checked              ?bool
	disabled             bool
	icon                 string
	color                Color
	documentation        string
	documentation_status string
	documentation_icon   string
	documentation_color  Color
	action               Action
	children             []MenuItem
	usage_percent        ?f32
	usage_max            f32 = 100
	compact              bool
	context              u64
}

pub struct Menu implements Owned, IClone, Drop {
pub:
	backend arc.Arc[Backend]
	project arc.Weak[Project]
pub mut:
	items   []MenuItem
	context u64
}

pub fn (item &MenuItem) label() string { return item.title.clone() }

pub struct ButtonRender implements IClone {
pub:
	hidden           bool
	id               string
	icon             string
	aria_label       string
	tooltip          string
	tooltip_meta     string
	tooltip_action   bool
	square           bool
	small_icon       bool
	tab_index        int
	anchor           string
	indicator        Color
	indicator_border string
	animation        ?Animation
	menu_provider    Provider
	open_telemetry   ?string
	action           Action
}

pub struct Animation implements Copy {
pub:
	duration_seconds f32
	min_alpha        f32
	max_alpha        f32
	repeat           bool
}

pub struct TabAnimation implements IClone {
pub:
	left             []f32
	right            []f32
	icon             string
	duration_seconds f32 = 3
	pattern_width    f32 = 1
	pattern_spacing  f32 = 8
}

pub struct Operation implements IClone {
pub:
	kind     OperationKind
	provider Provider
	target   u64
	text     string
	values   map[string]string
	enabled  bool
	mode     Mode
	settings Settings
	range    ByteRange
}

pub enum OperationKind {
	notify
	telemetry
	start_copilot
	load_credentials
	dispatch_action
	open_url
	sign_in_copilot
	sign_out_copilot
	sign_in_zed
	reinstall_copilot
	toast
	toggle_data
	write_settings
	refresh_experiments
	set_experiment
	edit_document
	select_range
}

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub struct TextEdit implements IClone {
pub:
	range ByteRange
	text  string
}

pub struct Document implements IClone {
pub:
	id   u64
	text string
}

pub struct ObserveRequest implements IClone {
pub:
	source string
	target u64
}

pub struct Lease implements Owned, Drop {
pub:
	id      string
	release fn (id &string) = unavailable_release
}

pub fn (mut lease Lease) drop() {
	if lease.id.len > 0 { (lease.release)(&lease.id) }
	unsafe { lease.id.free() }
}

fn unavailable_release(id &string) {
	panic('editpredictionbutton: missing release adapter for ${*id}')
}

pub struct Backend implements IClone {
pub:
	name                   string                                               = 'unconnected edit-prediction services'
	perform                fn (operation &Operation) !                          = unavailable_operation
	observe                fn (request &ObserveRequest) !Lease                  = unavailable_observe
	open_settings          fn (workspace_id u64) !Lease                         = unavailable_open
	poll_settings          fn (job &string) !DocumentPoll                       = unavailable_poll
	initialize_globs_edits fn (text &string) ![]TextEdit                        = unavailable_edits
	edit_document          fn (document &Document, edits &[]TextEdit) !Document = unavailable_edit
	start_copilot          fn (project_id u64) !CopilotStart                    = unavailable_copilot
}

pub fn backend(value Backend) arc.Arc[Backend] { return arc.new(value) }

fn unavailable_operation(operation &Operation) ! {
	return error('editpredictionbutton: ${operation.kind} adapter unavailable')
}

fn unavailable_observe(request &ObserveRequest) !Lease {
	return error('editpredictionbutton: observe ${request.source} adapter unavailable')
}

fn unavailable_open(_ u64) !Lease {
	return error('editpredictionbutton: open settings editor adapter unavailable')
}

fn unavailable_poll(_ &string) !DocumentPoll {
	return error('editpredictionbutton: await settings editor adapter unavailable')
}

fn unavailable_edits(_ &string) ![]TextEdit {
	return error('editpredictionbutton: SettingsStore edits adapter unavailable')
}

fn unavailable_edit(_ &Document, _ &[]TextEdit) !Document {
	return error('editpredictionbutton: Editor.edit adapter unavailable')
}

fn unavailable_copilot(_ u64) !CopilotStart {
	return error('editpredictionbutton: start Copilot adapter unavailable')
}

pub struct SelectionContext implements IClone {
pub:
	language ?Language
	file     ?File
	delegate ?Delegate
}

pub struct EditPredictionButton implements Owned {
pub:
	backend arc.Arc[Backend]
	project arc.Weak[Project]
pub mut:
	subscriptions           []Lease
	editor_subscription     []Lease
	editor_id               ?u64
	editor_enabled          ?bool
	editor_show_predictions bool = true
	editor_focus_handle     ?u64
	selection               SelectionContext
}

fn perform(host &arc.Arc[Backend], operation Operation, mut runtime Runtime) {
	host.get().perform(&operation) or { runtime.errors << err.msg() }
}

fn telemetry(host &arc.Arc[Backend], name string, values map[string]string, mut runtime Runtime) {
	perform(host, Operation{ kind: .telemetry, text: name, values: values }, mut runtime)
}

fn notify(host &arc.Arc[Backend], mut runtime Runtime) {
	runtime.notifications++
	perform(host, Operation{ kind: .notify }, mut runtime)
}

pub struct DocumentPoll implements IClone {
pub:
	pending  bool = true
	document Document
}

pub struct CopilotStart implements Copy {
pub:
	id ?u64
}

pub fn (button &'a EditPredictionButton) service_name['a]() &'a string {
	return &button.backend.get().name
}

pub fn (mut menu Menu) drop() {
	menu.backend.drop()
	menu.project.drop()
	unsafe { menu.items.free() }
}
