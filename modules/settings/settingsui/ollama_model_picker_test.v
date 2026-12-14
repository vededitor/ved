// vtest vflags: -ownership
module settingsui

import modules.settings.settingspage
import modules.llm.providers.ollamaclient

fn ollama_item() settingspage.SettingItem {
	return settingspage.SettingItem{
		title: 'Model'
		description: 'Model for edit predictions'
		field: settingspage.SettingField{path: 'edit_predictions.ollama.model',
			json_path: 'edit_predictions.ollama.model', value_type: 'settings::OllamaModelName'}
	}
}

fn test_ollama_search_preserves_order_and_ids() {
	models := ['other', 'QWEN:1', 'qwen:2', 'MÖDEL']
	query := 'WeN'
	rows := matches_for_query(&models, &query)
	assert rows.len == 2 && rows[0].candidate_id == 1 && rows[1].candidate_id == 2
	assert rows[0].score == 0 && rows[0].positions.len == 0
	unicode := 'mö'
	assert matches_for_query(&models, &unicode)[0].text == 'MÖDEL'
}

fn test_ollama_popover_fetch_filter_and_write() ! {
	mut cx := Host{}
	mut window := SettingsWindow{id: cx.local_object(.window)}
	file := SettingsUiFile{kind: .user}
	cx.settings.files = [file.clone()]
	item := ollama_item()
	closed := render_control(&window, &item, &file, .ollama, mut cx)
	assert closed.id == 'ollama-model-picker' && closed.children.len == 1
	assert closed.children[0].text == 'Select a model…'
	assert closed.children[0].label == item.title && closed.children[0].description == item.description
	assert window.ollama_picker.len == 0
	window.dispatch_binding(closed.children[0].callbacks[0].clone(), UiEvent{}, mut cx)
	task := window.ollama_picker[0].task
	assert window.ollama_picker[0].api_url == 'http://localhost:11434'
	loading := render_control(&window, &item, &file, .ollama, mut cx)
	assert loading.children[1].properties['empty'] == 'Loading models…'
	window.dispatch_binding(loading.children[1].callbacks[0].clone(), UiEvent{text: 'Qw'}, mut cx)
	cx.deliver(NativeReply{request_id: task, strings: ['codegemma'.to_owned(), 'qwen:7b'.to_owned()]})
	window.complete_ollama_models(task, mut cx)
	open := render_control(&window, &item, &file, .ollama, mut cx)
	assert open.children[1].children.len == 1
	row := &open.children[1].children[0]
	assert row.selected && row.children[0].text == 'qwen:7b'
	window.dispatch_binding(row.callbacks[0].clone(), UiEvent{}, mut cx)
	assert window.ollama_picker.len == 0 && cx.update_queue.user_updates.len == 1
	for _, pending in cx.update_queue.user_updates {
		assert pending.entry.update.field.path == item.field.path
		mut content := settingspage.SettingsContent{}
		content.write('edit_predictions.ollama.api_url', settingspage.sv_text('http://custom'.to_owned()))
		content.write(item.field.path.clone(), settingspage.sv_text('old'.to_owned()))
		mut update := pending.entry.update.clone()
		update.apply(mut content, &cx)!
		assert (content.read(item.field.path.clone()) or { panic('model') }).text == 'qwen:7b'
		assert (content.read('edit_predictions.ollama.api_url') or { panic('URL') }).text == 'http://custom'
		assert (pending.entry.update.value or { panic('missing model') }).text == 'qwen:7b'
	}
}

fn test_ollama_current_model_and_failed_reload() {
	mut cx := Host{}
	mut window := SettingsWindow{id: cx.local_object(.window)}
	file := SettingsUiFile{kind: .user}
	item := ollama_item()
	mut content := settingspage.SettingsContent{}
	content.write(item.field.path.clone(), settingspage.sv_text('current'.to_owned()))
	content.write('edit_predictions.ollama.api_url', settingspage.sv_text('http://custom'.to_owned()))
	cx.settings.files = [file.clone()]
	cx.settings.contents[file.key()] = content
	closed := render_ollama_model_picker(&window, &item, &file, mut cx)
	assert closed.children[0].text == 'current'
	trigger := &closed.children[0].callbacks[1]
	window.dispatch_binding(trigger.clone(), UiEvent{}, mut cx)
	assert window.ollama_picker[0].api_url == 'http://custom'
	task := window.ollama_picker[0].task
	cx.deliver(NativeReply{request_id: task, strings: ['qwen'.to_owned()]})
	window.complete_ollama_models(task, mut cx)
	assert window.ollama_picker[0].models == ['current', 'qwen']
	window.ollama_picker[0].set_selected_index(99, mut cx)
	assert window.ollama_picker[0].selected_index() == 1
	window.ollama_picker[0].update_matches('missing'.to_owned(), mut cx)
	confirmed := window.ollama_picker[0].confirm(mut cx)
	assert !confirmed
	assert window.ollama_picker[0].no_matches_text().starts_with('No models')
	window.dismissed(mut cx)
	window.dispatch_binding(trigger.clone(), UiEvent{}, mut cx)
	assert window.ollama_picker[0].query == ''
	next := window.ollama_picker[0].task
	cx.deliver(NativeReply{request_id: next, error: 'offline'})
	window.complete_ollama_models(next, mut cx)
	assert cx.logs.last().contains('http://custom: offline')
	assert window.ollama_picker[0].models == ['current']
	assert !window.ollama_picker[0].loading
}

struct TagsBody {
mut:
	done bool
}

fn (mut body TagsBody) read_chunk() !ollamaclient.BodyChunk {
	if body.done { return ollamaclient.BodyChunk{eof: true} }
	body.done = true
	mut entries := []string{}
	for name in ['qwen:7b','unknown','codegemma'] {
		entries << '{"name":"${name}","modified_at":"now","size":7,"digest":"hash","details":{"format":"gguf","family":"x","parameter_size":"1B","quantization_level":"Q4"}}'
	}
	return ollamaclient.BodyChunk{bytes: ('{"models":[' + entries.join(',') + ']}').bytes()}
}

struct TagsClient {}

fn (_ TagsClient) send(request ollamaclient.HttpRequest) !ollamaclient.HttpResponse {
	assert request.method == 'GET' && request.uri == 'http://custom/api/tags'
	return ollamaclient.HttpResponse{status: 200, body: ollamaclient.new_body(TagsBody{})}
}

fn test_ollama_worker_filters_and_sorts() {
	client := TagsClient{}
	reply := fetch_ollama_models(&NativeRequest{id: 5, text: 'http://custom'}, &client)
	assert reply.request_id == 5 && reply.error == none
	assert reply.strings == ['codegemma', 'qwen:7b']
}

fn test_ollama_reopening_ignores_stale_results() {
	mut cx := Host{}
	mut window := SettingsWindow{id: cx.local_object(.window)}
	file := SettingsUiFile{kind: .user}
	item := ollama_item()
	closed := render_ollama_model_picker(&window, &item, &file, mut cx)
	trigger := &closed.children[0].callbacks[0]
	window.dispatch_binding(trigger.clone(), UiEvent{}, mut cx)
	first := window.ollama_picker[0].task
	window.dismissed(mut cx)
	window.dispatch_binding(trigger.clone(), UiEvent{}, mut cx)
	cx.deliver(NativeReply{request_id: first, strings: ['stale']})
	window.complete_ollama_models(first, mut cx)
	assert window.ollama_picker[0].loading && window.ollama_picker[0].match_count() == 0
	assert cx.requests.any(it.operation == .cancel_task && it.other_id == first)
}

fn test_ollama_dispatch_through_window_bindings() {
	mut cx := Host{}
	id := cx.local_object(.window)
	window := SettingsWindow{id: id}
	cx.windows[id] = window.clone()
	file := SettingsUiFile{kind: .user}
	item := ollama_item()
	closed := render_control(&window, &item, &file, .ollama, mut cx)
	dispatch_ui(closed.children[0].callbacks[0].id, UiEvent{}, mut cx)
	opened := cx.windows[id].clone()
	assert opened.ollama_picker.len == 1
	menu := render_control(&opened, &item, &file, .ollama, mut cx)
	dispatch_ui(menu.children[1].callbacks[0].id, UiEvent{text: 'code'.to_owned()}, mut cx)
	assert cx.windows[id].ollama_picker[0].query == 'code'
	dispatch_ui(menu.children[1].callbacks[2].id, UiEvent{}, mut cx)
	assert cx.windows[id].ollama_picker.len == 0
}
