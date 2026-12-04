// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

pub fn load_embedded_fonts(mut r Runner) ! {
	paths := r.checked(Call{ op: .asset_list, text: 'fonts'.to_owned() })!
	mut tickets := []int{}
	for path in paths.strings {
		if path.ends_with('.ttf') {
			tickets << r.begin(Call{ op: .asset_load, text: path.clone() })!
		}
	}
	mut fonts := [][]u8{}
	for ticket in tickets {
		loaded := r.await_step(ticket, Number{})!
		if loaded.failure.len > 0 { return error(loaded.failure.clone()) }
		if !loaded.present { return error('embedded font asset missing') }
		fonts << loaded.bytes.clone()
	}
	r.perform(Call{ op: .add_fonts, bytes: fonts })!
}

pub fn prewarm_fonts(mut r Runner, settings &Settings) ! {
	mut fonts := [settings.ui_font.clone(), settings.buffer_font.clone()]
	for weight in [500, 600, 700] {
		mut font := settings.ui_font.clone()
		font.weight = weight
		font.italic = false
		fonts << font
	}
	mut italic := settings.ui_font.clone()
	italic.weight = 400
	italic.italic = true
	fonts << italic
	mut bold := settings.buffer_font.clone()
	bold.weight = 700
	bold.italic = false
	fonts << bold
	mut buffer_italic := settings.buffer_font.clone()
	buffer_italic.weight = 400
	buffer_italic.italic = true
	fonts << buffer_italic
	mut both := settings.buffer_font.clone()
	both.weight = 700
	both.italic = true
	fonts << both
	r.perform(Call{ op: .schedule_native, target: .prewarm_fonts, fonts: fonts })!
}

pub fn load_user_themes_in_background(mut r Runner, env &Environment) ! {
	directory := env.paths.themes.clone()
	metadata := r.effect(Call{ op: .metadata, text: directory.clone() })!
	if metadata.failure.len == 0 && metadata.present {
		if !metadata.flag { return error('Themes dir path ${directory} is not a directory') }
	} else {
		created := r.effect(Call{ op: .create_directory, text: directory.clone() })!
		if created.failure.len > 0 {
			return error('Failed to create themes dir at path ${directory}: ${created.failure}')
		}
	}
	paths := r.effect(Call{ op: .read_directory, text: directory.clone() })!
	if paths.failure.len > 0 { return error('reading themes from ${directory}: ${paths.failure}') }
	for entry in paths.entries {
		if entry.failure.len > 0 {
			r.ignore(Call{ op: .log_error, text: entry.failure.clone() })!
			continue
		}
		bytes := r.logged(Call{ op: .load_bytes, text: entry.path.clone() }, 'loading theme bytes from ${entry.path}: ')!
		if bytes.failure.len == 0 {
			r.log_and_discard(Call{ op: .load_theme, bytes: [bytes.bytes.clone()] }, '')!
		}
	}
	r.perform(Call{ op: .reload_theme })!
}

// A single stream batch is one resumable coroutine cycle. Task.poll repeats it
// while retaining the watcher prefix and discarding completed event memoization.
pub fn watch_themes(mut r Runner, env &Environment) !bool {
	watcher := r.checked(Call{ op: .begin_watch, text: env.paths.themes.clone(), number: 100 })!
	r.cycle_prefix = r.cursor
	events := r.checked(Call{ op: .next_watch, resources: watcher.resources.clone() })!
	if !events.present { return false }
	for path in events.strings {
		metadata := r.effect(Call{ op: .metadata, text: path.clone() })!
		if metadata.failure.len == 0 && metadata.present && !metadata.flag {
			bytes := r.logged(Call{ op: .load_bytes, text: path.clone() }, 'loading theme bytes from ${path}: ')!
			if bytes.failure.len == 0 {
				loaded := r.logged(Call{ op: .load_theme, bytes: [bytes.bytes.clone()] }, '')!
				if loaded.failure.len == 0 { r.checked(Call{ op: .reload_theme })! }
			}
		}
	}
	return true
}

pub fn watch_languages(mut r Runner) !bool {
	source := r.logged(Call{ op: .canonicalize, text: 'crates/grammars/src'.to_owned() }, '')!
	if source.failure.len > 0 { return false }
	watcher := r.checked(Call{ op: .begin_watch, text: source.text.clone(), number: 100 })!
	entries := r.logged(Call{ op: .read_directory, text: source.text.clone() }, '')!
	if entries.failure.len == 0 {
		for entry in entries.entries {
			if entry.failure.len > 0 {
				r.ignore(Call{ op: .log_error, text: entry.failure.clone() })!
				continue
			}
			if r.flag(Call{ op: .is_directory, text: entry.path.clone() })! {
				r.log_and_discard(Call{ op: .add_watch, text: entry.path.clone(), resources: watcher.resources.clone() }, '')!
			}
		}
	}
	r.cycle_prefix = r.cursor
	events := r.checked(Call{ op: .next_watch, resources: watcher.resources.clone() })!
	if !events.present { return false }
	mut language_file := false
	for path in events.strings {
		if path.all_after_last('/').all_after_last('\\').all_after_last('.') == 'scm' {
			language_file = true
			break
		}
	}
	if language_file { r.checked(Call{ op: .reload_languages })! }
	return true
}

pub fn dump_all_gpui_actions(mut r Runner) !string {
	registered := r.checked(Call{ op: .action_list })!
	mut actions := []ActionDefinition{}
	for action in registered.actions {
		human := r.checked(Call{ op: .humanize_action, text: action.name.clone() })!
		actions << ActionDefinition{ name: action.name.clone(), human_name: human.text.clone(), schema: action.schema.clone(), deprecated_aliases: action.deprecated_aliases.clone(), deprecation_message: action.deprecation_message.clone(), documentation: action.documentation.clone() }
	}
	actions.sort(a.name < b.name)
	definitions := r.checked(Call{ op: .schema_definitions })!
	output := r.checked(Call{ op: .encode_actions_json, actions: actions, text: definitions.text.clone(), flag: true })!
	r.perform(Call{ op: .print_stdout, text: output.text.clone() })!
	return output.text.clone()
}
