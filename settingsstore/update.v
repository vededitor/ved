// SPDX-License-Identifier: GPL-3.0-or-later
module settingsstore

pub fn load_settings(host &Host) !string {
	path := host.api().settings_path(host.id())
	return host.api().fs_load(host.id(), &path) or {
		if err is FsError {
			if err.not_found { return host.api().initial_user_text(host.id()) }
		}
		return err
	}
}

fn (mut store SettingsStore) update_settings_file_inner(host Host, updates []Update, kind UpdateKind, vscode Json) Completion {
	completion := new_completion(&store.host)
	mut pending := PendingUpdate{ kind: kind, updates: updates, vscode: vscode, host: host, completion: completion.clone() }
	if store.queue_closed {
		pending.drop()
		warning := 'Failed to update settings file: update queue is closed'
		store.host.api().log_warning(store.host.id(), &warning)
		return completion
	}
	store.updates << pending
	return completion
}

pub fn (mut store SettingsStore) update_settings_file(host Host, update Update) {
	_ = store.update_settings_file_with_completion(host, update)
}

pub fn (mut store SettingsStore) update_settings_file_with_completion(host Host, update Update) Completion {
	return store.update_settings_file_inner(host, [update], .edit, Json{})
}

pub fn (mut store SettingsStore) import_vscode_settings(host Host, vscode Json) Completion {
	return store.update_settings_file_inner(host, [], .import_vscode, vscode)
}

// Execute exactly one queued FnOnce update. The worker keeps FIFO order across
// errors; completing an update never consumes or cancels later queue entries.
pub fn (mut store SettingsStore) process_next_update() bool {
	if store.updates.len == 0 { return false }
	mut pending := store.updates.pop_left()
	defer { pending.drop() }
	store.run_update(mut pending) or {
		message := err.msg()
		pending.completion.finish(message.clone(), false)
		store.host.api().log_error(store.host.id(), &message)
		return true
	}
	pending.completion.finish('', false)
	return true
}

pub fn (mut store SettingsStore) process_updates() {
	for store.process_next_update() {
	}
}

pub fn (mut store SettingsStore) close_update_queue() {
	store.queue_closed = true
	for mut pending in store.updates { pending.drop() }
	store.updates = []PendingUpdate{}
}

fn (mut store SettingsStore) run_update(mut pending PendingUpdate) ! {
	old_text := load_settings(&pending.host)!
	new_text := if pending.kind == .edit {
		if pending.updates.len != 1 {
			return error('settings update callback must be invoked exactly once')
		}
		change := pending.updates.pop()
		store.new_text_for_update(old_text, change)!
	} else {
		store.get_vscode_edits(old_text, &pending.vscode)!
	}
	path := pending.host.api().settings_path(pending.host.id())
	mut target := path.clone()
	if pending.host.api().fs_is_file(pending.host.id(), &path)! {
		target = pending.host.api().fs_canonicalize(pending.host.id(), &path) or {
			formatted_path := pending.host.api().debug_path(pending.host.id(), &path)
			return error('Failed to canonicalize settings path ${formatted_path}: ${err}')
		}
	}
	pending.host.api().fs_atomic_write(pending.host.id(), &target, &new_text) or {
		formatted_path := pending.host.api().debug_path(pending.host.id(), &target)
		return error('Failed to write settings to file ${formatted_path}: ${err}')
	}
	// Publish only after atomic_write resolves, then report parse/migration errors
	// to both the oneshot completion and the worker's error logger.
	result := store.set_user_settings(&new_text)
	_ = result.result()!
}

// BEGIN settings_store source comments L849-L850
// Apply one consumed settings update to the JSON file and return its edited text.
// END settings_store source comments
pub fn (store &SettingsStore) new_text_for_update(old_text string, update Update) !string {
	return store.new_text_for_update_inner(old_text, update)
}

fn (store &SettingsStore) new_text_for_update_inner(old_text string, update Update) !string {
	edits := store.edits_for_update_inner(&old_text, update)!
	return apply_text_edits(old_text, &edits)
}

pub fn apply_text_edits(text string, edits &[]TextEdit) !string {
	mut result := text
	for edit in edits {
		if edit.start < 0 || edit.end < edit.start || edit.end > result.len
			|| !utf8_boundary(&result, edit.start) || !utf8_boundary(&result, edit.end) {
			return error('settings_json returned an invalid UTF-8 text edit')
		}
		// Keep native edit ordering: offsets apply to the progressively edited text.
		result = result[..edit.start] + edit.replacement + result[edit.end..]
	}
	return result
}

fn utf8_boundary(text &string, index int) bool {
	return index == 0 || index == text.len || ((*text)[index] & u8(0xc0)) != u8(0x80)
}

pub fn (store &SettingsStore) get_vscode_edits(old_text string, vscode &Json) !string {
	old_user := store.old_content_for_update(&old_text)!
	mut new_user := old_user.clone()
	imported := store.host.api().vscode_content(store.host.id(), vscode)
	store.merge_into(mut new_user.content, &imported)
	edits := store.edits_between(&old_text, &old_user, &new_user)
	return apply_text_edits(old_text, &edits)
}

// BEGIN settings_store source comments L881-L882
// Apply one consumed settings update and return the ordered JSON text edits.
// END settings_store source comments
pub fn (store &SettingsStore) edits_for_update(text &string, update Update) ![]TextEdit {
	return store.edits_for_update_inner(text, update)
}

fn (store &SettingsStore) edits_for_update_inner(text &string, update Update) ![]TextEdit {
	mut change := update
	defer { change.drop() }
	old_user := store.old_content_for_update(text)!
	mut new_user := old_user.clone()
	change.apply(mut new_user.content)
	return store.edits_between(text, &old_user, &new_user)
}

fn (store &SettingsStore) old_content_for_update(text &string) !UserSettings {
	if trim_unicode(text).len == 0 { return UserSettings{} }
	parsed := store.host.api().parse(store.host.id(), .user, text)
	if parsed.status.kind == .failed {
		message := 'Failed to parse settings for update: ${parsed.status.error_text}'
		store.host.api().log_error(store.host.id(), &message)
	}
	if parsed.users.len == 0 {
		return error('Settings file could not be parsed. Fix syntax errors before updating.')
	}
	return parsed.users[0].clone()
}

fn (store &SettingsStore) edits_between(text &string, old_user &UserSettings, new_user &UserSettings) []TextEdit {
	old_value := store.host.api().serialize_user(store.host.id(), old_user)
	new_json := store.host.api().serialize_user(store.host.id(), new_user)
	indent := store.host.api().infer_indent(store.host.id(), text)
	// The native settings_json primitive owns the temporary key path, mutable text
	// and edit list; this method preserves its original text and selected indent.
	return store.host.api().json_edits(store.host.id(), text, indent, &old_value, &new_json)
}

fn unicode_whitespace(value rune) bool {
	return value in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)]
		|| (value >= rune(0x2000) && value <= rune(0x200a))
}

pub fn trim_unicode(text &string) string {
	mut first := 0
	mut last := 0
	mut offset := 0
	mut started := false
	for value in text.runes() {
		length := value.str().len
		if !unicode_whitespace(value) {
			if !started {
				first = offset
				started = true
			}
			last = offset + length
		}
		offset += length
	}
	return if started { (*text)[first..last] } else { ''.to_owned() }
}
