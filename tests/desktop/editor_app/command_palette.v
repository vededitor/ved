// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os

fn open_command_palette(mut editor editorui.Editor, query string) {
	send(mut editor, `p`, platform.mod_control | platform.mod_shift, '')
	assert editor.prompt == .command_palette
	if query.len > 0 { send(mut editor, 0, 0, query) }
}

// next_tab and previous_tab activate the neighboring tabs. On macOS,
// Ctrl+Tab opens Zed's tab switcher, so they use Zed's Cmd+} and Cmd+{.
fn next_tab(mut editor editorui.Editor) {
	$if macos {
		send(mut editor, `]`, platform.mod_super | platform.mod_shift, '')
	} $else {
		send(mut editor, platform.key_tab, platform.mod_control, '')
	}
}

fn previous_tab(mut editor editorui.Editor) {
	$if macos {
		send(mut editor, `[`, platform.mod_super | platform.mod_shift, '')
	} $else {
		send(mut editor, platform.key_tab, platform.mod_control | platform.mod_shift, '')
	}
}

fn check_multi_case_conversion() ! {
	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	text := 'MixEd HTTPServer Kelvin'
	mut document := editorapp.new_document(text.clone())!
	selections := [
		editorapp.SelectionState{ anchor: 1, cursor: 1, id: 1 },
		editorapp.SelectionState{ anchor: 3, cursor: 3, id: 4 },
		editorapp.SelectionState{ anchor: 16, cursor: 6, id: 2 },
		editorapp.SelectionState{ anchor: 20, cursor: 20, id: 3 },
	]
	document.set_selections(&selections)
	mut editor := editorui.new_editor(document, platform.headless(480, 359)!, 480, 359)!
	open_command_palette(mut editor, 'Toggle Case')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'mixed httpserver kelvin'
	after := editor.document().selections()
	assert after.len == 3 && editor.document().selected_text() == 'mixed'
	assert after[1].cursor == 6 && after[1].anchor == 16
	assert after[2].anchor == 17 && after[2].cursor == 23
	send(mut editor, `z`, shortcut, '')
	assert editor.document().text() == text && editor.document().selections() == selections
	send(mut editor, `z`, shortcut | platform.mod_shift, '')
	assert editor.document().text() == 'mixed httpserver kelvin' && editor.document().selections() == after

	// The first replacement grows by one byte. An unchanged word keeps its
	// caret, and the later backward selection moves with the text.
	mut growing := editorapp.new_document('İ ok END')!
	start := [editorapp.SelectionState{ anchor: 0, cursor: 0, id: 1 },
		editorapp.SelectionState{ anchor: 4, cursor: 4, id: 2 },
		editorapp.SelectionState{ anchor: 9, cursor: 6, id: 3 }]
	growing.set_selections(&start)
	mut lower := editorui.new_editor(growing, platform.headless(480, 359)!, 480, 359)!
	open_command_palette(mut lower, 'Convert to Lowercase')
	send(mut lower, platform.key_enter, 0, '')
	assert lower.document().text() == 'i\u0307 ok end'
	result := lower.document().selections()
	assert result.len == 3 && result[0].anchor == 0 && result[0].cursor == 3
	assert result[1].anchor == 5 && result[1].cursor == 5
	assert result[2].anchor == 10 && result[2].cursor == 7
	send(mut lower, `z`, shortcut, '')
	assert lower.document().text() == 'İ ok END' && lower.document().selections() == start
}

fn check_convert_case() ! {
	check_multi_case_conversion()!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	text := '  cafe\u0301 Straße!\nİ ΟΣ ΟΣΑ\n'
	control := platform.mod_control
	shift := platform.mod_shift
	send(mut editor, 0, 0, text.clone())
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 5 })
	caret := editor.document().cursor
	open_command_palette(mut editor, 'convert to uppercase')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'CAFE\u0301'
	assert editor.document().text() == '  CAFE\u0301 Straße!\nİ ΟΣ ΟΣΑ\n'
	send(mut editor, `z`, control, '')
	assert editor.document().text() == text && editor.document().cursor == caret && !editor.document().has_selection()
	send(mut editor, `z`, control | shift, '')
	assert editor.document().selected_text() == 'CAFE\u0301'

	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 9 })
	send(mut editor, platform.key_home, shift, '')
	assert editor.document().selected_text() == 'İ ΟΣ ΟΣΑ'
	open_command_palette(mut editor, 'convert to lowercase')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selected_text() == 'i\u0307 ος οσα'
	assert editor.document().cursor == editor.document().line_start(1) && editor.document().anchor == editor.document().line_end(1)
	send(mut editor, `z`, control, '')
	assert editor.document().selected_text() == 'İ ΟΣ ΟΣΑ' && editor.document().cursor < editor.document().anchor
	send(mut editor, `z`, control | shift, '')
	assert editor.document().selected_text() == 'i\u0307 ος οσα' && editor.document().cursor < editor.document().anchor
	println('editor integration: case conversion uses the word or selection and preserves Unicode, direction, and undo')
}

fn check_identifier_case_commands() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	original := 'HTTPServer2Name'
	send(mut editor, 0, 0, original.clone())
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 5 })
	caret := editor.document().cursor
	for command, expected in {
		'Convert to Snake Case': 'http_server_2_name'
		'Convert to Kebab Case': 'http-server-2-name'
		'Convert to Camel Case': 'httpServer2Name'
		'Convert to Pascal Case': 'HttpServer2Name'
	} {
		open_command_palette(mut editor, command.clone())
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .none && editor.document().text() == expected
		assert editor.document().selected_text() == expected
		send(mut editor, `z`, platform.mod_control, '')
		assert editor.document().text() == original
		assert editor.document().cursor == caret && !editor.document().has_selection()
	}
	println('editor integration: identifier case commands convert acronym and digit boundaries and undo as one edit')
}

fn check_title_and_sentence_case_commands() ! {
	original := 'foo_bar\n2026 "HELLO" WORLD\n'
	mut editor := editorui.new_editor(editorapp.new_document(original.clone())!, platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 4 })
	caret := editor.document().cursor
	open_command_palette(mut editor, 'Convert to Title Case')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'Foo Bar'
	send(mut editor, `z`, control, '')
	assert editor.document().text() == original && editor.document().cursor == caret
	assert !editor.document().has_selection()

	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 100 })
	send(mut editor, platform.key_home, platform.mod_shift, '')
	anchor := editor.document().anchor
	cursor := editor.document().cursor
	open_command_palette(mut editor, 'Convert to Sentence Case')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == '2026 "Hello" world'
	assert editor.document().cursor == cursor
	send(mut editor, `z`, control, '')
	assert editor.document().text() == original && editor.document().anchor == anchor
	assert editor.document().cursor == cursor && editor.document().selected_text() == '2026 "HELLO" WORLD'
	println('editor integration: title and sentence case convert the word or selection and preserve undo')
}

fn check_case_toggle_commands() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	original := 'MixEd Straße'
	control := platform.mod_control
	send(mut editor, 0, 0, original.clone())
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 2 })
	caret := editor.document().cursor
	open_command_palette(mut editor, 'Toggle Case')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'mixed Straße'
	assert editor.document().selected_text() == 'mixed'
	open_command_palette(mut editor, 'Toggle Case')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'MIXED Straße'
	send(mut editor, `z`, control, '')
	send(mut editor, `z`, control, '')
	assert editor.document().text() == original && editor.document().cursor == caret
	assert !editor.document().has_selection()

	send(mut editor, platform.key_end, control, '')
	send(mut editor, platform.key_home, control | platform.mod_shift, '')
	open_command_palette(mut editor, 'Convert to Opposite Case')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'mIXeD sTRASSE'
	assert editor.document().cursor == 0
	send(mut editor, `z`, control, '')
	assert editor.document().selected_text() == original && editor.document().cursor == 0
	println('editor integration: case toggles preserve selection direction and undo to the caret or original text')
}

fn check_read_only_mode() ! {
	original := 'alpha\nbeta\n'
	mut editor := editorui.new_editor(editorapp.new_document(original.clone())!, platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	shift := platform.mod_shift
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 6 })
	send(mut editor, 0, 0, '!')
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 5 })
	send(mut editor, platform.key_home, shift, '')
	assert editor.document().selected_text() == 'beta'
	revision := editor.document().revision()
	open_command_palette(mut editor, 'Toggle Read-Only Mode')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().read_only
	for key in [`x`, `v`, `z`] {
		send(mut editor, u64(key), control, '')
		assert editor.status == 'The document is read-only.'
	}
	send(mut editor, `z`, control | shift, '')
	assert editor.status == 'The document is read-only.'
	send(mut editor, 0, 0, 'blocked')
	assert editor.status == 'The document is read-only.'
	assert editor.document().revision() == revision && editor.document().selected_text() == 'beta'

	send(mut editor, `n`, control, '')
	assert !editor.document().read_only
	send(mut editor, 0, 0, 'editable tab')
	assert editor.document().text() == 'editable tab'
	next_tab(mut editor)
	assert editor.document().read_only && editor.document().revision() == revision
	open_command_palette(mut editor, 'Toggle Read-Only Mode')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && !editor.document().read_only
	assert editor.document().selected_text() == 'beta'
	send(mut editor, `z`, control, '')
	assert editor.document().text() == original && editor.document().cursor == 'alpha'.len
	send(mut editor, `z`, control | shift, '')
	assert editor.document().text() == 'alpha!\nbeta\n'
	println('editor integration: read-only mode protects edits per tab and keeps undo history')
}

fn check_insert_uuid_commands() ! {
	original := 'π old\n値 tail\n'
	document := editorapp.new_document(original.replace('\n', '\r\n'))!
	mut editor := editorui.new_editor(document, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 2 })
	for _ in 0 .. 5 { send(mut editor, platform.key_left, platform.mod_shift, '') }
	assert editor.document().selected_text() == 'old\n値'
	anchor := editor.document().anchor
	start := editor.document().cursor
	for version in [`4`, `7`] {
		open_command_palette(mut editor, 'Insert UUID v${version}')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .none && editor.document().line_ending_label() == 'CRLF'
		assert editor.document().cursor == start + 36 && !editor.document().has_selection()
		id := editor.document().text_range(start, start + 36)
		assert id[14] == u8(version) && id[19] in [`8`, `9`, `a`, `b`]
		for index, byte in id {
			if index in [8, 13, 18, 23] {
				assert byte == `-`
			} else {
				assert (byte >= `0` && byte <= `9`) || (byte >= `a` && byte <= `f`)
			}
		}
		assert editor.document().text() == 'π ${id} tail\n'
		send(mut editor, `z`, platform.mod_control, '')
		assert editor.document().text() == original
		assert editor.document().cursor == start && editor.document().anchor == anchor
	}
	println('editor integration: both UUID commands preserve line endings and restore a backward selection on undo')
}

fn check_multi_base64() ! {
	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	for text in ['/w== YWI=', 'Y2Fmw6k= /w==', 'Y2Fmw6k= YWI='] {
		first := text.all_before(' ')
		mut document := editorapp.new_document(text.clone())!
		selections := [
			editorapp.SelectionState{ anchor: first.len, cursor: 0, id: 2 },
			editorapp.SelectionState{ anchor: first.len + 1, cursor: first.len + 1, id: 1 },
			editorapp.SelectionState{ anchor: text.len, cursor: text.len, id: 3 },
		]
		document.set_selections(&selections)
		mut editor := editorui.new_editor(document, platform.headless(480, 359)!, 480, 359)!
		revision := editor.document().revision()
		open_command_palette(mut editor, 'Convert from Base64')
		send(mut editor, platform.key_enter, 0, '')
		if text.contains('/w==') {
			assert editor.status == 'The editor requires valid UTF-8 text.'
			assert editor.document().text() == text && editor.document().revision() == revision
			assert editor.document().selections() == selections
			continue
		}
		assert editor.document().text() == 'café ab'
		decoded := editor.document().selections()
		assert decoded.len == 2 && decoded[0].anchor == 'café'.len && decoded[0].cursor == 0
		assert editor.document().selected_text() == 'ab'
		send(mut editor, `z`, shortcut, '')
		assert editor.document().text() == text && editor.document().selections() == selections
		send(mut editor, `z`, shortcut | platform.mod_shift, '')
		assert editor.document().text() == 'café ab' && editor.document().selections() == decoded
		open_command_palette(mut editor, 'Convert to Base64')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().text() == text && editor.document().selected_text() == 'YWI='
		send(mut editor, `z`, shortcut, '')
		assert editor.document().text() == 'café ab' && editor.document().selections() == decoded
	}
}

fn check_base64_commands() ! {
	check_multi_base64()!
	original := '  café!\n8J+RqeKAjfCfkrs=\n/w==\n'
	mut editor := editorui.new_editor(editorapp.new_document(original.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 5 })
	caret := editor.document().cursor
	open_command_palette(mut editor, 'Convert to Base64')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'Y2Fmw6k='
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == original && editor.document().cursor == caret

	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 17 })
	open_command_palette(mut editor, 'Convert from Base64')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == '👩‍💻'
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == original
	editor.go_to_location(editorapp.FileLocation{ line: 3, column: 1 })
	open_command_palette(mut editor, 'Convert from Base64')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'The editor requires valid UTF-8 text.'
	assert editor.document().text() == original && !editor.document().has_selection()
	println('editor integration: Base64 commands encode words, decode padded tokens, and reject invalid UTF-8')
}

fn check_command_palette(root &string) ! {
	path := os.join_path(*root, 'palette.txt')
	os.write_file(path, 'first\nsecond\n')!
	document := editorapp.open_document(path.clone())!
	mut editor := editorui.new_editor(document, platform.headless(480, 359)!, 480, 359)!
	editor.frame()!
	before := editor.window.pixel_checksum()!
	open_command_palette(mut editor, 'no such command')
	editor.frame()!
	assert editor.window.pixel_checksum()! != before
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .command_palette && editor.document().text() == 'first\nsecond\n'
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && !editor.document().is_dirty()

	open_command_palette(mut editor, 'DELETE_LINE')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'second\n'
	open_command_palette(mut editor, 'undo')
	send(mut editor, platform.key_enter, 0, '')
	assert !editor.document().is_dirty() && editor.document().text() == 'first\nsecond\n'

	open_command_palette(mut editor, '')
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	// Zed lists every command alphabetically by its `namespace: action` name.
	$if macos {
		assert editor.prompt == .confirm_clear_navigation_history
	} $else {
		assert editor.prompt == .file_picker
	}
	send(mut editor, platform.key_escape, 0, '')
	open_command_palette(mut editor, 'line endings')
	// The first row: Zed's palette starts 80 points below the window's top.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 82, y: $if macos { 130 } $else { 160 } })!
	assert editor.prompt == .line_ending
	send(mut editor, platform.key_escape, 0, '')

	open_command_palette(mut editor, 'save as')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .save_as
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, 0, 0, 'local ')
	os.write_file(path, 'external\n')!
	open_command_palette(mut editor, 'reload file')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .confirm_reload && editor.document().text() == 'local first\nsecond\n'
	send(mut editor, platform.key_escape, 0, '')
	open_command_palette(mut editor, 'close tab')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .confirm_discard && editor.running && editor.document().is_dirty()
	send(mut editor, platform.key_escape, 0, '')
	assert os.read_file(path)! == 'external\n'
	println('editor integration: command palette search, keyboard and mouse dispatch, and save safeguards passed')
}
