// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership smoke for the eighth ten-file batch after rank 300.
// Exercises local behavior and owned data; no native service is required.
module main

import modules.gpui.gpuientitymap
import modules.agent.editsession
import modules.telemetry.diagnosticsview
import modules.agent.acp.acpterminal
import modules.editor.editorfold
import modules.platform.macos.appletext
import modules.git.diffmultibuffer
import modules.terminal.terminalalacritty
import modules.extensions.wasmhost
import modules.terminal.replsession
import modules.project.lsplogstore as native

fn release_smoke(id u64) {
	assert id > 0
}

fn smoke_entities() {
	mut entities := gpuientitymap.new_entity_map()
	mut owner := entities.insert(entities.reserve[string](), 'owned editor state'.to_owned())
	weak := owner.downgrade()
	mut shared := owner.clone()
	assert *entities.read(&owner) == 'owned editor state'
	assert shared.equals(&owner) && weak.is_upgradable()
	owner.release()
	assert weak.is_upgradable()
	shared.release()
	assert !weak.is_upgradable()
	dropped := entities.take_dropped()
	assert dropped.len() == 1
	weak.assert_released()
}

fn smoke_edit_session() ! {
	encoded := '{"input_path":"src/雪.v","new_text":"new","old_text":"old","diff":"@@ -1 +1 @@"}'.to_owned()
	output := editsession.output_from_json(&encoded)!
	assert output.kind == .success && output.new_text == 'new'
	assert *output.old_text[0].get() == 'old'
	assert output.str() == 'Edited src/雪.v successfully'
	round_trip := output.to_json()
	assert editsession.output_from_json(&round_trip)!.input_path[0] == 'src/雪.v'
	failed := editsession.error_output('permission denied')
	assert failed.str() == 'permission denied\nNo edits were made.'
}

fn smoke_diagnostics() {
	owner := native.new_entity(1, release_smoke)
	mut view := diagnosticsview.DiagnosticsView{ identity: owner.downgrade(), workspace: owner.downgrade(), project: owner.clone(), focus: owner.clone(), editor: owner.clone(), multibuffer: owner.clone(), subscription: owner.clone(), summary: diagnosticsview.Summary{ error_count: 3, warning_count: 2 } }
	tab := view.tab_content('text')
	assert tab.children.len == 2
	assert tab.children[0].children[1].text == '3'
	assert tab.children[1].children[0].icon == 'warning'
	view.summary = diagnosticsview.Summary{}
	assert view.tab_content('text').children[0].children[1].text == 'No problems'
}

fn smoke_acp_terminal() {
	mut environment := {
		'PAGER':     'less'
		'GIT_PAGER': 'delta'
		'KEEP':      'yes'
	}
	acpterminal.disable_pagers_through_env(mut environment)
	assert environment['PAGER'] == '' && environment['GIT_PAGER'] == 'cat' && environment['KEEP'] == 'yes'
	status := acpterminal.exit_status_from_v1(acpterminal.V1ExitStatus{ exit_code: u32(4_294_967_295), signal: 'TERM' })
	output := acpterminal.new_process_output('hello 世界'.to_owned(), true).with_exit_status(status)
	text := output.text()
	assert *text.value() == 'hello 世界' && output.truncated
	assert output.exit_status[0].exit_code == ?i64(4_294_967_295) && output.exit_status[0].signal == ?string('TERM')
}

fn smoke_editor_folds() {
	text := 'before ééBODY after'.to_owned()
	stored := editorfold.fingerprint_fold(&text, editorfold.OffsetRange{ start: 7, end: 15 })
	assert stored.start_fingerprint or { '' } == 'ééBODY'
	assert editorfold.clip_offset(&text, 8, .left) == 7 && editorfold.clip_offset(&text, 8, .right) == 9
	shifted := 'xxbefore ééBODY after'.to_owned()
	folds := [stored]
	ranges := editorfold.restore_fold_ranges(&shifted, &folds)
	assert ranges == [editorfold.TextRange(editorfold.OffsetRange{ start: 9, end: 17 })]
	assert (editorfold.GutterDimensions{ margin: 2, right_padding: 5 }).fold_area_width() == 7
}

fn smoke_apple_text() {
	text := 'A🦀é'.to_owned()
	mut converter := appletext.new_string_index_converter(&text)
	converter.advance_to_utf16_ix(3)
	assert converter.utf16_ix == 3 && converter.utf8_ix == 5
	mut copied := converter.clone()
	copied.advance_to_utf16_ix(4)
	assert copied.utf8_ix == 7 && copied.utf16_ix == 4
	assert converter.utf8_ix == 5
	assert appletext.fontkit_style(.italic) == .italic
}

fn smoke_diff_multibuffer() {
	path := 'src/nested/a.rs'.to_owned()
	key := diffmultibuffer.path_key_for(diffmultibuffer.Settings{ group_by: .status, sort_by: .name }, false, &path, diffmultibuffer.FileStatus{ kind: .untracked })
	assert key.sort_prefix == ?u64(3) && key.path == 'a.rs/src/nested/a.rs'
	assert diffmultibuffer.tree_sort_path(&path) == '\x00src/\x00nested/a.rs'
	left := 'a/b'.to_owned()
	right := 'a!'.to_owned()
	assert diffmultibuffer.compare_path(&left, &right) < 0
	assert !diffmultibuffer.FileStatus{ index: .deleted, worktree: .added }.is_deleted()
}

fn smoke_terminal_backend() {
	size := terminalalacritty.window_size_from_terminal_bounds(terminalalacritty.TerminalBounds{ line_count: 24, column_count: 80, cell_width: 8.75, line_height: 16.5 })
	assert size.num_lines == 24 && size.num_cols == 80 && size.cell_width == 8 && size.cell_height == 16
	assert terminalalacritty.alacritty_cursor_shape(.bar) == .beam
	assert terminalalacritty.process_line('  result\u2003\t') or { '' } == '  result'
	assert terminalalacritty.process_line('\t\n\u2003') == none
}

fn smoke_wasm_host() {
	bytes := [u8(0), 1, 0, 20, 1, 2]
	version := wasmhost.parse_wasm_extension_version_custom_section(&bytes) or { panic('missing version') }
	assert version.major == 1 && version.minor == 20 && version.patch == 258
	short := [u8(0), 1]
	assert wasmhost.parse_wasm_extension_version_custom_section(&short) == none
	assert wasmhost.compilation_cache_weight(10, 20) == 30
	assert wasmhost.compilation_cache_weight(u64(0xffffffff), 1) == u32(0xffffffff)
}

fn local_repl_update(owner &replsession.WeakEntity, update replsession.SessionUpdate) bool {
	assert owner.id == 11 && update.kind == .interrupt
	return true
}

fn smoke_repl_session() {
	owner := replsession.entity(11, release_smoke)
	button := replsession.SessionButton{ id: 'interrupt', kind: .interrupt, session: owner.downgrade(), api: replsession.NativeApi{ update_session: local_repl_update } }
	button.click()
	disabled := replsession.SessionButton{ disabled: true, kind: .shutdown, session: owner.downgrade() }
	disabled.click()
	message := replsession.Message{ id: 'execution-1', content: replsession.MessageContent{ kind: .execute_request, code: 'print("雪")', allow_stdin: true } }
	copied := message.clone()
	assert copied.id == 'execution-1' && copied.content.code == message.content.code && copied.content.allow_stdin
}

fn main() {
	smoke_entities()
	smoke_edit_session() or { panic(err) }
	smoke_diagnostics()
	smoke_acp_terminal()
	smoke_editor_folds()
	smoke_apple_text()
	smoke_diff_multibuffer()
	smoke_terminal_backend()
	smoke_wasm_host()
	smoke_repl_session()
	println('batch8: all 10 module smoke groups passed')
}
