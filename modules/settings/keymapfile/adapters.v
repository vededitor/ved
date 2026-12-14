// SPDX-License-Identifier: GPL-3.0-or-later
module keymapfile

import sync.arc

// These callbacks are source-external GPUI, SettingsAssets and settings_json
// contracts. They borrow inputs unless a parameter is passed by value. Callbacks
// retained here must be static; stateful native adapters retain their own state.
pub struct Host {
pub:
	asset              fn (&string) !string                   = missing_asset
	build_action       fn (&string, &JsonValue, bool) !Action = missing_build_action
	parse_predicate    fn (&string) !ContextPredicate         = missing_predicate
	load_binding       fn (&string, Action, ContextRef, bool, string, bool) !KeyBinding = missing_binding
	parse_keystrokes   fn (&string, OperatingSystem) ![]Keystroke                       = missing_keystrokes
	should_match       fn (&Keystroke, &Keystroke) bool        = canonical_keystrokes_match
	unparse_keystroke  fn (&Keystroke, OperatingSystem) string = missing_unparse
	actions_equal      fn (&Action, &Action) bool              = descriptor_actions_equal
	clone_action       fn (&Action) Action                     = descriptor_action_clone
	action_inventory   fn () []ActionRegistration              = missing_action_inventory
	registered_actions fn () []ActionRegistration              = missing_action_inventory
	action_name_schema fn (&[]string, &map[string]string, &map[string]string, &map[string]string) JsonValue = missing_action_name_schema
	replace_json       fn (&string, &[]string, &JsonValue, bool, &string, bool, int, int) !TextEdit         = missing_replace_json
	append_json        fn (&string, &JsonValue, int) !TextEdit = missing_append_json
	log_warning        fn (&string) = log_warning
	validators         []arc.Arc[ValidatorRegistry]
}

pub struct ActionBuildError {
pub:
	name      string
	detail    string
	not_found bool
}

pub fn (e &ActionBuildError) msg() string { return e.detail.clone() }

pub fn (e &ActionBuildError) code() int { return if e.not_found { 1 } else { 2 } }

pub struct InvalidKeystrokeError {
pub:
	keystroke        string
	expected_message string
}

pub fn (e &InvalidKeystrokeError) msg() string { return e.keystroke.clone() }

pub fn (e &InvalidKeystrokeError) code() int { return 3 }

fn missing_asset(_ &string) !string { return error('missing SettingsAssets loader') }

fn missing_build_action(name &string, _ &JsonValue, _ bool) !Action {
	return ActionBuildError{ name: name.clone(), detail: 'missing GPUI action builder' }
}

fn missing_predicate(_ &string) !ContextPredicate {
	return error('missing GPUI context predicate parser')
}

fn missing_binding(_ &string, _ Action, _ ContextRef, _ bool, _ string, _ bool) !KeyBinding {
	return error('missing GPUI KeyBinding::load adapter')
}

fn missing_keystrokes(_ &string, _ OperatingSystem) ![]Keystroke {
	return error('missing GPUI keystroke parser and keyboard mapper')
}

fn missing_unparse(_ &Keystroke, _ OperatingSystem) string {
	panic('missing GPUI platform keystroke unparser')
}

fn missing_action_inventory() []ActionRegistration { panic('missing GPUI action registry') }

fn missing_action_name_schema(_ &[]string, _ &map[string]string, _ &map[string]string, _ &map[string]string) JsonValue {
	panic('missing settings_content::ActionName schema builder')
}

fn missing_replace_json(_ &string, _ &[]string, _ &JsonValue, _ bool, _ &string, _ bool, _ int, _ int) !TextEdit {
	return error('missing settings_json::replace_top_level_array_value_in_json_text')
}

fn missing_append_json(_ &string, _ &JsonValue, _ int) !TextEdit {
	return error('missing settings_json::append_top_level_array_value_in_json_text')
}

fn missing_file_load() FileLoadResult {
	return FileLoadResult{ status: .failed, error_message: 'missing fs::Fs::load' }
}

fn missing_initial_content() string { panic('missing settings::initial_keymap_content') }

fn log_warning(message &string) { eprintln(*message) }

fn canonical_keystrokes_match(left &Keystroke, right &Keystroke) bool {
	return left.canonical == right.canonical
}

fn descriptor_actions_equal(left &Action, right &Action) bool {
	return left.kind == right.kind && left.type_id == right.type_id && left.name == right.name && left.has_input == right.has_input && left.input.equals(&right.input) && left.payload == right.payload
}

fn descriptor_action_clone(action &Action) Action { return action.clone() }

pub fn register_validators(registrations []ValidatorRegistration) ValidatorRegistry {
	mut entries := []ValidatorEntry{}
	for registration in registrations {
		validator := registration.build()
		type_id := validator.action_type_id()
		mut replaced := false
		for i in 0 .. entries.len {
			if entries[i].type_id == type_id {
				entries[i] = ValidatorEntry{ type_id: type_id, validator: validator }
				replaced = true
				break
			}
		}
		if !replaced { entries << ValidatorEntry{ type_id: type_id, validator: validator } }
	}
	entries.sort(a.type_id < b.type_id)
	return ValidatorRegistry{ entries: entries }
}

pub fn load_keymap_file(filesystem &arc.Arc[FileSystem]) KeymapLoadTask {
	return KeymapLoadTask{ filesystem: filesystem.clone() }
}

pub fn (task KeymapLoadTask) wait() !string {
	return wait_keymap_load(task)
}

fn wait_keymap_load(task KeymapLoadTask) !string {
	fs := task.filesystem.get()
	result := fs.load()
	match result.status {
		.loaded { return result.content.clone() }
		.not_found { return fs.initial_content() }
		.failed { return error(result.error_message) }
	}
}

// Markdown helpers are intentionally separate from JSON escaping: diagnostics
// preserve literal action inputs without turning them into Markdown syntax.
pub fn markdown_inline_code(value &string) string {
	mut fence_length := 1
	mut run := 0
	for c in value.bytes() {
		if c == `\`` {
			run++
			if run >= fence_length { fence_length = run + 1 }
		} else {
			run = 0
		}
	}
	fence := '`'.repeat(fence_length)
	padding := if value.starts_with('`') || value.ends_with('`') { ' ' } else { '' }
	return fence + padding + *value + padding + fence
}

pub fn markdown_escape(value &string) string {
	mut out := ''.to_owned()
	for c in value.bytes() {
		if c in [u8(`\\`), `\``, `*`, `_`, `{`, `}`, `[`, `]`, `<`, `>`, `(`, `)`, `#`, `+`, `-`,
			`.`, `!`, `|`] {
			out += '\\'
		}
		out += c.ascii_str()
	}
	return out
}
