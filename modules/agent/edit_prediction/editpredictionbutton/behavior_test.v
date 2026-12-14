// vtest vflags: -ownership
module editpredictionbutton

import math
import sync.arc

#include "@VMODROOT/modules/agent/edit_prediction/editpredictionbutton/fixture.h"

fn C.epb_reset()
fn C.epb_release()
fn C.epb_release_count() int
fn C.epb_operation()
fn C.epb_operation_count() int
fn C.epb_poll() int
fn C.epb_select()
fn C.epb_select_count() int

fn release_fixture(id &string) {
	assert id.len > 0
	C.epb_release()
}

fn observe_fixture(request &ObserveRequest) !Lease {
	return Lease{ id: '${request.source}:${request.target}', release: release_fixture }
}

fn perform_fixture(operation &Operation) ! {
	C.epb_operation()
	if operation.kind == .select_range {
		assert operation.target == 44
		assert operation.text == 'newest-autoscroll'
		C.epb_select()
	}
}

fn start_fixture(project_id u64) !CopilotStart {
	assert project_id == 1
	return CopilotStart{ id: 20 }
}

fn open_fixture(workspace_id u64) !Lease {
	assert workspace_id == 9
	return Lease{ id: 'settings-job', release: release_fixture }
}

fn poll_fixture(job &string) !DocumentPoll {
	assert *job == 'settings-job'
	if C.epb_poll() == 0 { return DocumentPoll{} }
	return DocumentPoll{ pending: false, document: Document{ id: 44, text: '{"edit_predictions":{}}' } }
}

fn edits_fixture(text &string) ![]TextEdit {
	assert *text == '{"edit_predictions":{}}'
	return [TextEdit{ range: ByteRange{ start: 0, end: text.len }, text: '{"edit_predictions":{"disabled_globs":["..."]}}' }]
}

fn edit_fixture(document &Document, edits &[]TextEdit) !Document {
	assert edits.len == 1
	return Document{ id: document.id, text: edits[0].text.clone() }
}

fn fixture_host() arc.Arc[Backend] {
	return backend(Backend{ name: 'fixture'.repeat(2), perform: perform_fixture, observe: observe_fixture, start_copilot: start_fixture, open_settings: open_fixture, poll_settings: poll_fixture, initialize_globs_edits: edits_fixture, edit_document: edit_fixture })
}

fn item_named(menu &Menu, title string) MenuItem {
	for item in menu.items { if item.title == title { return item.clone() } }
	panic('missing menu item ${title}')
}

fn has_item(menu &Menu, title string) bool {
	for item in menu.items { if item.title == title { return true } }
	return false
}

fn test_provider_render_availability_and_indicators() {
	host := fixture_host()
	owner := project(Project{ id: 1 })
	mut runtime := Runtime{ settings: Settings{ provider: .copilot }, store: Store{ exists: true, copilot_status: .authorized }, user: User{ signed_in: true } }
	mut button := new_button(host.clone(), &owner, mut runtime)
	assert button.render(&runtime).icon == 'CopilotDisabled'
	button.update_enabled(&EditorSnapshot{ id: 3, focus_id: 4, file: File{ name: 'x.rs', enabled: true } }, mut runtime)
	assert button.render(&runtime).icon == 'Copilot'
	runtime.settings.disable_ai = true
	assert button.render(&runtime).hidden
	runtime.settings.disable_ai = false
	runtime.settings.provider = .codestral
	assert button.render(&runtime).indicator == .error
	runtime.store = Store{ codestral_key: true }
	button.editor_enabled = false
	assert button.render(&runtime).indicator == .ignored
	runtime.settings.provider = .ollama
	runtime.settings.ollama_model = '\u3000'
	assert button.render(&runtime).tooltip_meta.starts_with('Ollama model not configured')
	runtime.settings.ollama_model = ' model '
	assert button.render(&runtime).tooltip_meta == 'Powered by Ollama ( model )'
	runtime.settings.provider = .open_ai_compatible_api
	assert button.render(&runtime).tooltip == ''
	runtime.settings.provider = .none
	assert button.render(&runtime).hidden
}

fn test_zed_mercury_precedence_and_animation() {
	owner := project(Project{ id: 1 })
	mut runtime := Runtime{ settings: Settings{ provider: .zed }, user: User{ signed_in: true } }
	mut button := new_button(fixture_host(), &owner, mut runtime)
	button.update_enabled(&EditorSnapshot{ delegate: Delegate{ usage: Usage{ amount: 10, limit: u64(10) }, refreshing: true } }, mut runtime)
	rendered := button.render(&runtime)
	assert rendered.indicator == .error
	assert rendered.animation != none
	runtime.user = User{ signed_in: false, no_active_subscription: true, excluded_from_plan: true }
	assert button.render(&runtime).tooltip_meta == 'Sign In Or Configure a Provider'
	button.editor_enabled = false
	assert button.render(&runtime).tooltip_meta == 'Disabled For This File'
	runtime.upsell_modal = true
	assert button.render(&runtime).tooltip_meta == 'Configure a Provider'
	runtime.upsell_modal = false
	button.editor_enabled = true
	runtime.user = User{ signed_in: true }
	runtime.settings.provider = .mercury
	runtime.store = Store{ exists: true, mercury_payment_required: true }
	assert button.render(&runtime).tooltip_meta == 'Missing API key for Mercury'
	assert button.render(&runtime).open_telemetry == ?string('unknown')
	runtime.store = Store{ exists: true, mercury_key: true, mercury_payment_required: true }
	assert button.render(&runtime).tooltip_meta == 'Mercury free tier limit reached'
	runtime.popover_deployed = true
	assert button.render(&runtime).tooltip == ''
}

fn test_provider_menu_language_privacy_and_snapshot_stability() {
	owner := project(Project{ id: 1 })
	mut runtime := Runtime{ settings: Settings{ provider: .zed, ollama_model: '', open_ai_configured: true, languages: {
		'Rust': false
	} }, store: Store{ copilot_authenticated: true, codestral_key: true, mercury_key: true }, user: User{ signed_in: false } }
	mut button := new_button(fixture_host(), &owner, mut runtime)
	button.update_enabled(&EditorSnapshot{ focus_id: 4, language: Language{ name: 'Rust', show_predictions: false }, file: File{ name: '.secret', enabled: false }, delegate: Delegate{ id: 8, data: DataCollection{ supported: true, enabled: true, can_toggle: true } } }, mut runtime)
	mut menu := button.empty_menu()
	button.build_language_settings_menu(mut menu, &runtime)
	button.add_provider_switching_section(mut menu, .zed, &runtime)
	assert item_named(&menu, 'This Buffer').disabled
	assert item_named(&menu, 'Training Data Collection').checked == ?bool(true)
	assert has_item(&menu, 'No data captured.')
	assert has_item(&menu, 'This file is excluded.')
	assert item_named(&menu, 'Zed AI').checked == ?bool(false)
	assert get_available_providers(&runtime) == [Provider.zed, .copilot, .codestral, .ollama,
		.open_ai_compatible_api, .mercury]
	button.set_active_pane_item(none, mut runtime)
	assert button.editor_enabled == none
	assert button.editor_focus_handle == ?u64(4)
	assert item_named(&menu, 'Rust').title == 'Rust'
	again := button.render(&runtime)
	assert !again.hidden
}

fn test_account_menus_experiments_and_usage_priority() {
	owner := project(Project{ id: 1 })
	mut runtime := Runtime{ settings: Settings{ provider: .zed }, user: User{ signed_in: true, no_active_subscription: true, excluded_from_plan: true }, store: Store{ exists: true, staff: true, experiments: [
		'a',
		'b',
	], preferred_experiment: 'a', active_experiment: 'b' } }
	mut button := new_button(fixture_host(), &owner, mut runtime)
	button.update_enabled(&EditorSnapshot{ delegate: Delegate{ usage: Usage{ amount: 20, limit: u64(10) } } }, mut runtime)
	unavailable_menu := button.build_edit_prediction_context_menu(.zed, mut runtime)
	assert has_item(&unavailable_menu, 'This organization has no active subscription')
	assert !has_item(&unavailable_menu, 'Usage')
	experiment := item_named(&unavailable_menu, 'Experiment')
	assert experiment.children.len == 3
	assert experiment.children[1].checked == ?bool(true)
	assert experiment.children[2].checked == ?bool(true)
	runtime.user = User{ signed_in: true }
	usage_menu := button.build_edit_prediction_context_menu(.zed, mut runtime)
	assert item_named(&usage_menu, '20 / 10').usage_percent == ?f32(200)
	assert has_item(&usage_menu, 'Subscribe to increase your limit')
	runtime.user = User{}
	signin_menu := button.build_edit_prediction_context_menu(.zed, mut runtime)
	assert has_item(&signin_menu, 'Sign In')
	assert !has_item(&signin_menu, 'All Files')
	assert has_item(&signin_menu, 'Providers')
}

fn test_settings_actions_and_unavailable_services() {
	owner := project(Project{ id: 1 })
	mut runtime := Runtime{ settings: Settings{ provider: .copilot } }
	button := new_button(fixture_host(), &owner, mut runtime)
	menu := button.build_copilot_context_menu(&runtime)
	item := item_named(&menu, 'Copilot: Next Edit Suggestions')
	tasks := menu.activate(&item.action, mut runtime) or { panic(err) }
	assert tasks.len == 0
	assert runtime.settings.copilot_next_edits == ?bool(false)
	host := fixture_host()
	before := C.epb_operation_count()
	toggle_edit_prediction_mode(&host, .eager, mut runtime)
	assert C.epb_operation_count() == before
	toggle_edit_prediction_mode(&host, .subtle, mut runtime)
	assert runtime.settings.mode == .subtle
	name := 'Rust'
	toggle_show_edit_predictions_for_language(&host, &name, mut runtime)
	assert !runtime.settings.languages['Rust']
	missing := backend(Backend{})
	set_completion_provider(&missing, .zed, mut runtime)
	assert runtime.settings.provider == .copilot
	assert runtime.errors.len > 0
	mut settings := Settings{}
	initialize_disabled_globs_setting(mut settings)
	globs := settings.disabled_globs or { panic('missing') }
	assert globs == ['...']
	mut configured := Settings{ disabled_globs: []string{} }
	initialize_disabled_globs_setting(mut configured)
	assert (configured.disabled_globs or { panic('missing') }).len == 0
	hide_setting(mut configured)
	assert !configured.button
}

fn test_json_ranges_unicode_whitespace_and_urls() {
	for content in ['"**/[ab]/**", "..."', '"escaped\\\"]", "..."', '\n  "é[ab]", "..."\n',
		'/* ] and " */ "..."', '\u3000"..."\u3000', ''] {
		text := '// "disabled_globs": []\n{"languages":{"Rust":{"disabled_globs":[]}},"edit_predictions":{"disabled_globs":[' + content + ']}}'
		range := disabled_globs_content_range(&text) or { panic('missing range') }
		assert text[range.start..range.end] == rust_trim(&content)
	}
	wrong := '{"edit_predictions":{"disabled_globs":true}}'
	assert disabled_globs_content_range(&wrong) == none
	assert copilot_settings_url('https://example.test///') == 'https://example.test/settings/copilot'
	assert copilot_settings_url(none) == 'https://github.com/settings/copilot'
	hidden := '.env'
	trailing := 'name.'
	assert file_extension(&hidden) == none
	assert file_extension(&trailing) == ?string('')
}

fn task_scope(host &arc.Arc[Backend], mut runtime Runtime) {
	mut task := open_disabled_globs_setting_in_editor(host.clone(), 9) or { panic(err) }
	assert !task.poll(mut runtime) or { panic(err) }
	assert task.poll(mut runtime) or { panic(err) }
	assert task.poll(mut runtime) or { panic(err) }
}

fn retained_menu(host &arc.Arc[Backend], owner &arc.Arc[Project], mut runtime Runtime) Menu {
	mut button := new_button(host.clone(), owner, mut runtime)
	button.set_active_pane_item(EditorSnapshot{ id: 2 }, mut runtime)
	button.set_active_pane_item(none, mut runtime)
	assert C.epb_release_count() == 1
	return button.build_codestral_context_menu(runtime)
}

fn test_native_jobs_subscription_release_and_retained_menu_owners() {
	C.epb_reset()
	host := fixture_host()
	owner := project(Project{ id: 1 })
	mut runtime := Runtime{}
	menu := retained_menu(&host, &owner, mut runtime)
	assert C.epb_release_count() == 7
	assert host.strong_count() == 2
	assert item_named(&menu, 'All Files').checked == ?bool(true)
	task_scope(&host, mut runtime)
	assert host.strong_count() == 2
	assert C.epb_release_count() == 8
	assert C.epb_select_count() == 1
}

fn test_tab_animation_symmetry_and_weak_project_expiry() {
	animation := render_zeta_tab_animation(0.3)
	assert animation.left.len == 5 && animation.right.len == 5
	for i in 0 .. 5 {
		assert math.abs(animation.left[i] - animation.right[4 - i]) < 0.00001
		assert animation.left[i] >= 0.1 && animation.left[i] <= 0.6
	}
	mut runtime := Runtime{ settings: Settings{ provider: .copilot }, store: Store{ exists: true, copilot_status: .authorized } }
	button := expired_project_button(mut runtime)
	assert button.render(&runtime).hidden
	assert button.menu(.copilot, mut runtime) == none
}

fn expired_project_button(mut runtime Runtime) EditPredictionButton {
	owner := project(Project{ id: 1 })
	return new_button(fixture_host(), &owner, mut runtime)
}
