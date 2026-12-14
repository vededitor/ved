module openpathprompt

import sync.arc
import modules.foundation.utilpaths

pub fn (delegate &OpenPathDelegate) get_entry(index int) ?CandidateInfo {
	state := &delegate.directory_state
	if index < 0 || state.kind == .none { return none }
	mut i := index
	if state.kind == .create && state.user_input.len > 0 && (!state.user_input[0].exists || !state.user_input[0].is_dir) {
		if i == 0 { return CandidateInfo{ path: state.user_input[0].file.clone(), is_dir: false } }
		i--
	}
	if i >= delegate.string_matches.len { return none }
	id := delegate.string_matches[i].candidate_id
	entries := state.entries.get()
	for j in 0 .. entries.entries.len {
		if entries.entries[j].path.id == id { return entries.entries[j].clone() }
	}
	return none
}

pub fn (delegate &OpenPathDelegate) resolve_path(path &string) string {
	return resolve_relative_path(path, &delegate.relative_to, delegate.path_style)
}

pub fn (delegate &OpenPathDelegate) current_dir() string {
	return if delegate.path_style == .unix { './' } else { '.\\' }
}

pub fn name() string { return 'open path prompt' }

pub fn (delegate &OpenPathDelegate) match_count() int {
	state := &delegate.directory_state
	extra := state.kind == .create && state.user_input.len > 0 && (!state.user_input[0].exists || !state.user_input[0].is_dir)
	return delegate.string_matches.len + int(extra)
}

pub fn (delegate &OpenPathDelegate) selected_index() int { return delegate.selected }

pub fn (mut delegate OpenPathDelegate) set_selected_index(index int, picker_id u64, mut host Host) {
	delegate.selected = index
	host.notify(picker_id)
}

pub fn (delegate &OpenPathDelegate) select_child() ?string {
	candidate := delegate.get_entry(delegate.selected) or { return none }
	if candidate.path.string.len == 0 || !candidate.is_dir { return none }
	if delegate.directory_state.kind == .none { return none }
	return '${delegate.directory_state.parent_path}${candidate.path.string}${utilpaths.separator(delegate.path_style)}'
}

pub fn (delegate &OpenPathDelegate) select_parent() ?string {
	if delegate.directory_state.kind == .none || delegate.directory_state.parent_path == delegate.prompt_root {
		return none
	}
	return parent_directory_query(&delegate.directory_state.parent_path, &delegate.relative_to, delegate.path_style)
}

pub fn (delegate &OpenPathDelegate) confirm_completion(query string) ?string {
	candidate := delegate.get_entry(delegate.selected) or { return none }
	if candidate.path.string.len == 0 || candidate.path.string == delegate.current_dir() {
		return none
	}
	if delegate.directory_state.kind == .none { return query }
	return '${delegate.directory_state.parent_path}${candidate.path.string}${if candidate.is_dir {
		utilpaths.separator(delegate.path_style)
	} else {
		''
	}}'
}

struct PromptResults {
mut:
	values []PromptResult
}

fn call_confirmation(callback Confirmation, result []PromptResult, mut host Host) {
	mut values := PromptResults{ values: result }
	match callback.kind {
		.paths {
			if values.values.len == 0 {
				host.send_paths(callback.owner.get(), PathSelection{}) or {}
			} else {
				value := values.values.pop()
				host.send_paths(callback.owner.get(), PathSelection{ has_result: true, paths: value.paths }) or {}
			}
		}
		.result { host.send_result(callback.owner.get(), take_results(mut values)) or {} }
		.custom { host.invoke_confirmation(callback.owner.get(), take_results(mut values)) }
	}
}

pub fn (mut delegate OpenPathDelegate) confirm(secondary bool, picker &arc.Arc[Resource], mut host Host) {
	candidate := delegate.get_entry(delegate.selected) or { return }
	open_new := match delegate.mode {
		.select_path { false }
		.current_window { secondary }
		.new_window { !secondary }
	}
	match delegate.directory_state.kind {
		.none { return }
		.list {
			parent := delegate.resolve_path(&delegate.directory_state.parent_path)
			confirmed := if delegate.directory_state.parent_path == delegate.prompt_root && candidate.path.string.len == 0 {
				utilpaths.path(delegate.prompt_root.clone(), delegate.path_style)
			} else {
				normalized_join(host.resolve_tilde(delegate.lister.owner.get(), &parent), &candidate.path.string, delegate.path_style)
			}
			if delegate.on_confirm.len > 0 {
				call_confirmation(delegate.on_confirm.pop(), [PromptResult{ paths: [confirmed], open_in_new_window: open_new }], mut host)
			}
		}
		.create {
			if delegate.directory_state.user_input.len == 0 || delegate.directory_state.user_input[0].is_dir {
				return
			}
			input := &delegate.directory_state.user_input[0]
			resolution := delegate.resolve_path(&delegate.directory_state.parent_path)
			prompted := if delegate.directory_state.parent_path == delegate.prompt_root && input.file.string.len == 0 {
				utilpaths.path(delegate.prompt_root.clone(), delegate.path_style)
			} else {
				parent := host.resolve_tilde(delegate.lister.owner.get(), &resolution)
				utilpaths.path(parent + input.file.string, delegate.path_style)
			}
			if input.exists {
				delegate.dismiss = false
				message := '${host.debug_path(&prompted)} already exists. Do you want to replace it?'
				operation := host.begin_replace_prompt('critical', message, 'A file or folder with the same name already exists. Replacing it will overwrite its current contents.', [
					'Replace',
					'Cancel',
				])
				host.watch_operation(operation.get(), picker.downgrade())
				delegate.replace_prompt = [ReplaceTask{ picker: picker.downgrade(), operation: operation, paths: [prompted], open_in_new_window: open_new }]
				return
			}
			if delegate.on_confirm.len > 0 {
				call_confirmation(delegate.on_confirm.pop(), [PromptResult{ paths: [prompted], open_in_new_window: open_new }], mut host)
			}
		}
	}
	host.emit_dismiss(picker.get().id)
}

pub fn (delegate &OpenPathDelegate) should_dismiss() bool { return delegate.dismiss }

pub fn (mut delegate OpenPathDelegate) dismissed(picker_id u64, mut host Host) {
	delegate.cancel_flag.store(true)
	if delegate.on_confirm.len > 0 {
		call_confirmation(delegate.on_confirm.pop(), []PromptResult{}, mut host)
	}
	host.emit_dismiss(picker_id)
}

pub fn (mut task ReplaceTask) poll(mut picker Picker, mut host Host) bool {
	if task.done { return true }
	if !picker_is_live(&task.picker, &picker) {
		task.drop()
		return true
	}
	answer := host.poll_replace_prompt(task.operation.get())
	if !answer.ready { return false }
	picker.delegate.dismiss = true
	if (answer.answer or { -1 }) == 0 {
		if picker.delegate.on_confirm.len > 0 {
			call_confirmation(picker.delegate.on_confirm.pop(), [PromptResult{ paths: [task.paths.pop()], open_in_new_window: task.open_in_new_window }], mut host)
		}
		host.emit_dismiss(picker.identity.get().id)
	}
	task.drop()
	return true
}

fn take_results(mut results PromptResults) []PromptResult {
	results.values.reverse_in_place()
	mut values := []PromptResult{}
	for results.values.len > 0 { values << results.values.pop() }
	return values
}
