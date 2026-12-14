// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/settings_ui/src/components/ollama_model_picker.rs.
module settingsui

import encoding.utf8
import modules.llm.providers.ollamaclient
import modules.agent.edit_prediction.predictionfim
import modules.settings.settingspage

const default_ollama_api_url = 'http://localhost:11434'

pub struct ModelMatch implements Owned, IClone {
pub:
	candidate_id int
	text string
	positions []int
	score f64
}

fn matches_for_query(models &[]string, query &string) []ModelMatch {
	lower := utf8.to_lower(query.clone())
	mut matches := []ModelMatch{}
	for index, model in models {
		if query.len == 0 || utf8.to_lower(model.clone()).contains(lower) {
			matches << ModelMatch{candidate_id: index, text: model.clone()}
		}
	}
	return matches
}

// Run on the host's HTTP worker. Only models with a supported fill-in-the-middle
// prompt format are offered for edit predictions.
pub fn fetch_ollama_models(request &NativeRequest, client &ollamaclient.HttpClient) NativeReply {
	headers := []ollamaclient.Header{}
	listings := ollamaclient.get_models(client, &request.text, none, &headers) or {
		return NativeReply{request_id: request.id, error: err.msg()}
	}
	mut names := []string{}
	for listing in listings {
		if predictionfim.infer_prompt_format(&listing.name) != none {
			names << listing.name.clone()
		}
	}
	names.sort()
	return NativeReply{request_id: request.id, strings: names}
}

pub struct OllamaModelPickerDelegate implements IClone {
pub mut:
	models []string
	filtered []ModelMatch
	selected int
	query string
	current string
	api_url string
	loading bool
	task u64
	session u64
	owner WeakEntity
	field settingspage.SettingField
	file SettingsUiFile
}

fn new_ollama_picker(binding &UiBinding, mut cx Host) OllamaModelPickerDelegate {
	current := if value := binding.value { field_text(value) } else { '' }
	mut models := []string{}
	if current != '' { models << current.clone() }
	empty := ''
	filtered := matches_for_query(&models, &empty)
	session := cx.alloc_id()
	mut task := u64(0)
	if binding.text != '' {
		task = cx.request(NativeRequest{operation: .fetch_ollama_models, text: binding.text.clone(),
			owner: binding.owner, object_id: session, callback: 'complete_ollama_models'})
	}
	return OllamaModelPickerDelegate{models: models, filtered: filtered, current: current,
		api_url: binding.text.clone(), loading: task != 0, task: task, session: session,
		owner: binding.owner, field: binding.field.clone(), file: binding.file.clone()}
}

pub fn (mut window SettingsWindow) complete_ollama_models(id u64, mut cx Host) {
	reply := (cx.replies[id] or { return }).clone()
	if !reply.complete { return }
	cx.finish(id, false)
	if window.ollama_picker.len == 0 || !cx.alive(window.weak()) { return }
	mut picker := &window.ollama_picker[0]
	if !picker.loading || picker.task != id { return }
	picker.loading = false
	picker.task = 0
	if message := reply.error {
		cx.log_error('Failed to fetch Ollama models from ${picker.api_url}: ${message}')
	} else {
		picker.models = reply.strings.clone()
		if picker.current != '' && picker.current !in picker.models {
			picker.models.prepend(picker.current.clone())
		}
	}
	picker.filtered = matches_for_query(&picker.models, &picker.query)
	picker.selected = max(0, picker.models.index(picker.current))
	cx.notify(window.id)
}

pub fn (picker &OllamaModelPickerDelegate) name() string { return 'ollama model picker' }
pub fn (picker &OllamaModelPickerDelegate) match_count() int { return picker.filtered.len }
pub fn (picker &OllamaModelPickerDelegate) selected_index() int { return picker.selected }

pub fn (mut picker OllamaModelPickerDelegate) set_selected_index(index int, mut cx Host) {
	picker.selected = max(0, min(index, picker.filtered.len - 1))
	cx.notify(picker.owner.id)
}

pub fn (picker &OllamaModelPickerDelegate) placeholder_text() string { return 'Search models…' }

pub fn (picker &OllamaModelPickerDelegate) no_matches_text() string {
	return if picker.loading { 'Loading models…' } else { 'No models found. Check your Ollama server URL.' }
}

pub fn (mut picker OllamaModelPickerDelegate) update_matches(query string, mut cx Host) {
	picker.filtered = matches_for_query(&picker.models, &query)
	picker.query = query
	picker.selected = 0
	cx.notify(picker.owner.id)
}

fn (picker &OllamaModelPickerDelegate) confirm(mut cx Host) bool {
	if picker.selected < 0 || picker.selected >= picker.filtered.len { return false }
	model := picker.filtered[picker.selected].text.clone()
	update_settings_file(picker.file.clone(), picker.field.json_path, SettingUpdate{
		field: picker.field.clone(), value: settingspage.sv_text(model)
	}, picker.owner.id, mut cx) or { cx.log_error(err.msg()) }
	return true
}

fn (mut window SettingsWindow) dismissed(mut cx Host) {
	if window.ollama_picker.len == 0 { return }
	picker := window.ollama_picker.pop()
	if picker.loading { cx.finish(picker.task, true) }
	// Each opening creates a new delegate with an empty query.
	cx.notify(window.id)
}

fn (mut window SettingsWindow) dispatch_ollama(binding &UiBinding, event &UiEvent, mut cx Host) {
	if binding.kind == .open_ollama {
		window.dismissed(mut cx)
		window.ollama_picker << new_ollama_picker(binding, mut cx)
		cx.notify(window.id)
		return
	}
	if window.ollama_picker.len == 0 || window.ollama_picker[0].session != binding.focus { return }
	match binding.kind {
		.query_ollama { window.ollama_picker[0].update_matches(event.text or { '' }, mut cx) }
		.dismiss_ollama { window.dismissed(mut cx) }
		.confirm_ollama {
			if binding.index >= 0 {
				if binding.index >= window.ollama_picker[0].match_count() { return }
				window.ollama_picker[0].set_selected_index(binding.index, mut cx)
			}
			if window.ollama_picker[0].confirm(mut cx) { window.dismissed(mut cx) }
		}
		else {}
	}
}

pub fn (picker &OllamaModelPickerDelegate) render_match(index int, selected bool) ?UiElement {
	if index < 0 || index >= picker.filtered.len { return none }
	mut row := element('ListItem', index.str(), '')
	row.prop('inset', 'true')
	row.prop('spacing', 'Sparse')
	row.selected = selected
	row.add(element('Label', '', picker.filtered[index].text.clone()))
	return row
}

fn (picker &OllamaModelPickerDelegate) render_menu(mut cx Host) UiElement {
	mut menu := element('Picker', picker.name(), '')
	menu.prop('uniform_list', 'true')
	menu.prop('scrollbar', 'true')
	menu.prop('initial_width_px', '210')
	menu.prop('max_height_rems', '18')
	menu.prop('popover', 'true')
	menu.prop('placeholder', picker.placeholder_text())
	menu.prop('query', picker.query.clone())
	if picker.match_count() == 0 { menu.prop('empty', picker.no_matches_text()) }
	menu.bind(UiBinding{kind: .query_ollama, event: .change, owner: picker.owner, focus: picker.session}, mut cx)
	menu.bind(UiBinding{kind: .confirm_ollama, event: .confirm, index: -1, owner: picker.owner, focus: picker.session}, mut cx)
	menu.bind(UiBinding{kind: .dismiss_ollama, event: .collapse, owner: picker.owner, focus: picker.session}, mut cx)
	for i in 0 .. picker.match_count() {
		mut row := picker.render_match(i, i == picker.selected_index()) or { continue }
		row.bind(UiBinding{kind: .confirm_ollama, index: i, owner: picker.owner, focus: picker.session}, mut cx)
		menu.add(row)
	}
	return menu
}

pub fn render_ollama_model_picker(window &SettingsWindow, item &settingspage.SettingItem, file &SettingsUiFile, mut cx Host) UiElement {
	resolved := cx.settings.resolve(&item.field, file, false, &cx)
	current := if value := resolved.value { field_text(value) } else { '' }
	url_field := settingspage.SettingField{path: 'edit_predictions.ollama.api_url'}
	url := cx.settings.resolve(&url_field, file, false, &cx)
	api := if value := url.value { field_text(value) } else { '' }
	label := if current == '' { 'Select a model…' } else { current.clone() }
	mut trigger := render_picker_trigger_button('ollama_model_picker_trigger', label)
	trigger.label = item.title.clone()
	trigger.description = item.description.clone()
	for event in [UiEventKind.click, .expand] {
		trigger.bind(UiBinding{kind: .open_ollama, event: event, owner: window.weak(),
			field: item.field.clone(), file: file.clone(), value: settingspage.sv_text(current.clone()),
			text: if api == '' { default_ollama_api_url } else { api.clone() }}, mut cx)
	}
	mut popover := element('PopoverMenu', 'ollama-model-picker', '')
	popover.prop('anchor', 'TopLeft')
	popover.prop('offset_y', '2')
	if window.ollama_picker.len > 0 && window.ollama_picker[0].field.path == item.field.path
		&& window.ollama_picker[0].file.key() == file.key() {
		picker := &window.ollama_picker[0]
		trigger.bind(UiBinding{kind: .dismiss_ollama, event: .collapse, owner: window.weak(), focus: picker.session}, mut cx)
		popover.add(trigger)
		popover.add(picker.render_menu(mut cx))
	} else {
		popover.add(trigger)
	}
	return popover
}
