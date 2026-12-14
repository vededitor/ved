module main

import modules.settings.keymapeditor
import modules.settings.migrator
import modules.collaboration.collabpanel

fn main() {
	$if !ownership ? {
		$compile_error('ranks 51, 53 and 55 require V -ownership')
	}

	// Switching from action search enables exact keystroke matching.
	mode := keymapeditor.search_mode_invert(keymapeditor.SearchMode{})
	assert keymapeditor.exact_match(mode)
	println('keymap search: keystroke=${mode.keystroke}, exact=${mode.exact}')

	// Registry order is retained by the owning migration plans.
	keymap_plan := migrator.keymap_migrations()
	settings_plan := migrator.settings_migrations()
	assert keymap_plan.values.len == 7
	assert settings_plan.values.len == 39
	println('migration stages: ${keymap_plan.values.len} keymap, ${settings_plan.values.len} settings')

	// The translated engine owns edits and returns independent changed text.
	text := '{"old": true}'
	edits := migrator.EditBatch{
		values: [migrator.Edit{
			range:       migrator.ByteRange{ start: 2, end: 5 }
			replacement: 'new'
		}]
	}
	host := migrator.Host{}
	result := migrator.apply_tree_edits(&text, edits, &host) or { panic(err) }
	assert result.changed && result.text == '{"new": true}'
	assert text == '{"old": true}'
	println('migrated configuration: ${result.text}')

	// A connected session shows the collaboration view when policy allows it.
	session := collabpanel.Snapshot{
		is_or_was_connected: true
	}
	visible := collabpanel.is_signed_in_view_visible(&session, false)
	assert visible
	assert !collabpanel.is_signed_in_view_visible(&session, true)
	println('collaboration view visible: ${visible}')
}
