// SPDX-License-Identifier: GPL-3.0-or-later
module externalagents

// === Open settings.json at the agent's position ===
//
// Retained for an upcoming "Edit in settings.json" affordance that jumps the
// user to the relevant `agent_servers` entry. Not currently wired to any UI.

pub enum EntryStage {
	unopened
	waiting
	complete
}

pub struct AddSettingsEntryTask implements Owned {
	workspace WeakEntity @[required]
pub mut:
	stage     EntryStage
	open_task []Entity
}

/// Opens the user's `settings.json` in the original (editor) window, inserts a
/// scaffold `agent_servers` entry, and selects its name so the user can fill in
/// the executable path.
pub fn open_new_custom_agent_in_settings(original_window WindowHandle, mut host Host) {
	host.activate(true)
	mut workspace := host.window_workspace(original_window) or {
		host.log_error(err.msg())
		return
	}
	defer { workspace.drop() }
	host.activate_window(original_window) or {
		host.log_error(err.msg())
		return
	}
	host.spawn_settings_entry(add_custom_agent_settings_entry(workspace.downgrade()))
}

pub fn add_custom_agent_settings_entry(workspace WeakEntity) AddSettingsEntryTask {
	return AddSettingsEntryTask{ workspace: workspace }
}

// Poll only suspends at the imported file-opening task. The local continuation
// survives workspace closure once opening has started, as the Rust future does.
pub fn (mut task AddSettingsEntryTask) poll(mut host Host) !bool {
	if task.stage == .complete { return true }
	if task.stage == .unopened {
		mut workspace := task.workspace.upgrade() or {
			task.stage = .complete
			return error('workspace has been dropped')
		}
		defer { workspace.drop() }
		path := host.settings_file()
		initial := host.initial_user_settings_content()
		native_task := host.create_and_open_local_file(workspace.get(), path, initial) or {
			task.stage = .complete
			return err
		}
		task.open_task = [native_task]
		task.stage = .waiting
	}
	mut result := host.poll_open_file(&task.open_task[0]) or {
		task.stage = .complete
		task.open_task = []Entity{}
		return err
	}
	defer { result.release() }
	if result.items.len == 0 { return false }
	task.stage = .complete
	task.open_task = []Entity{}
	return finish_settings_entry(&result, mut host)
}

fn finish_settings_entry(result &OpenFilePoll, mut host Host) bool {
	item := &result.items[0]
	if !item.is_editor { return true }
	weak_editor := item.entity.downgrade()
	mut editor := weak_editor.upgrade() or {
		host.log_error('settings editor has been dropped')
		return true
	}
	defer { editor.drop() }
	text := host.editor_buffer_text(editor.get())
	mut settings := host.parse_user_settings(text.clone()) or {
		host.log_error(err.msg())
		return true
	}
	unique_name := insert_scaffold(mut settings)
	edits := host.edits_for_update(text, &settings) or {
		host.log_error(err.msg())
		return true
	}
	if edits.len == 0 { return true }
	mut ranges := []BufferRange{}
	for ix in 0 .. edits.len { ranges << edits[ix].range }
	host.edit_buffer(editor.get(), edits)
	if name := unique_name {
		if snapshot := host.singleton_snapshot(editor.get()) {
			if range := find_text_in_buffer(name, ranges[0].start, &snapshot) {
				host.select_ranges_newest(editor.get(), [range])
			}
		}
	}
	return true
}

pub fn insert_scaffold(mut settings SettingsFile) ?string {
	for i in 0 .. 255 {
		candidate := if i == 0 { 'your_agent'.to_owned() } else { 'your_agent_${i}' }
		if !settings.has_agent_servers || candidate !in settings.agent_servers {
			settings.has_agent_servers = true
			settings.agent_servers[candidate] = CustomAgentServerSettings{ source: .custom, path: 'path_to_executable' }
			return candidate.clone()
		}
	}
	return none
}

pub fn find_text_in_buffer(text string, start int, snapshot &BufferSnapshot) ?BufferRange {
	chars := text.runes()
	mut offset := start
	mut char_offset := 0
	if start < 0 || start > snapshot.text.len { return none }
	for c in snapshot.text[start..].runes() {
		if char_offset >= chars.len { break }
		offset++
		if c == chars[char_offset] { char_offset++ } else { char_offset = 0 }
	}
	if char_offset == chars.len {
		return BufferRange{ start: if offset > chars.len { offset - chars.len } else { 0 }, end: offset }
	}
	return none
}
