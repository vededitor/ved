// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.editor.inlaymap
import modules.search.filefinder
import modules.settings.keymapfile
import modules.agent.elicitation
import modules.editor.editoreditprediction

fn main() {
	$if !ownership ? {
		$compile_error('Compile these translations with V -ownership')
	}
	check_inlay_snapshots()
	check_file_query()
	check_keymap()
	check_elicitation()
	check_prediction_styles()
	println('Ranks 102–106: all five modules linked and exercised with V ownership')
}

fn check_inlay_snapshots() {
	// Bind both owning tuple slots: the tested compiler does not drop `_` slots.
	mut inlay_map, original := inlaymap.new_inlay_map(inlaymap.buffer_snapshot(inlaymap.BufferData{
		text: 'abc'.to_owned()
	}))
	updated, edits := inlay_map.splice(&[]inlaymap.InlayId{}, [
		inlaymap.text_inlay(inlaymap.InlayId{.hint, 7}, inlaymap.Anchor{ offset: 1 }, 'hint'.to_owned()),
	])
	assert original.len().value == 3
	assert updated.len().value == 7
	assert edits.len == 1
	mut cursor := updated.inlay_point_cursor()
	assert cursor.map(inlaymap.Point{0, 2}, .left).point.column == 6
}

fn check_file_query() {
	selection := '  src/main.v\n:12  '
	query := filefinder.sanitize_file_query(&selection) or { panic('missing query') }
	assert query == 'src/main.v :12'
}

fn check_keymap() {
	content := '[{ // JSONC retains section and binding order\n"context":"Editor", "bindings":{"ctrl-s":"workspace::Save",},},]'
	file := keymapfile.parse(&content) or { panic(err) }
	assert file.sections().section_entries.len == 1
	assert file.section_entries[0].bindings().binding_entries.len == 1
	assert file.section_entries[0].binding_entries[0].action.kind == .string_value
	assert file.section_entries[0].binding_entries[0].action.text == 'workspace::Save'
}

fn check_elicitation() {
	title := 'Count'
	input := '12'
	schema := elicitation.PropertySchema{ kind: .integer, integer_minimum: i64(1), integer_maximum: i64(20) }
	value := elicitation.validate_integer_value(&title, &schema, &input) or { panic(err) }
	assert value == 12
	request := elicitation.Elicitation{
		id:     'example'.to_owned()
		mode:   .form
		status: .pending
		schema: elicitation.preview_form_schema()
	}
	assert elicitation.should_render_elicitation(&request)
	assert request.schema.properties.len == 4
}

fn check_prediction_styles() {
	theme := editoreditprediction.ThemeStatus{ predictive: 'predictive'.to_owned(), created_background: 'created'.to_owned() }
	styles := editoreditprediction.make_suggestion_styles(&theme)
	assert styles.insertion.has_color && styles.insertion.color == 'predictive'
	assert styles.whitespace.has_background_color && styles.whitespace.background_color == 'created'
	preview := editoreditprediction.PredictionPreview{ active: false, released_fast: true }
	assert preview.released_too_fast()
}
