// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership smoke for the ten second-batch ports after rank 300.
module main

import modules.foundation.shellutil
import modules.editor.foldingranges
import modules.agent.edit_prediction.editablecontext
import modules.text.ropechunk
import modules.theme.themeschema
import modules.editor.editoractions
import modules.platform.macos.macoskeyboard
import modules.gpui.linelayout
import modules.language.bracketranges
import modules.settings.workspacecontent

struct FoldingHost {}

fn (mut host FoldingHost) has_lsp_folding_ranges(editor_id u64) bool { return editor_id == 7 }

fn main() {
	argument := 'hello world'
	quoted := shellutil.ShellKind.posix.try_quote(&argument) or { panic('shell quoting failed') }
	assert quoted.to_string() == "'hello world'"
	variable := r'$NAME'
	assert shellutil.to_cmd_variable(&variable) == '%NAME%'

	mut editor := foldingranges.new_editor(7)
	editor.use_document_folding_ranges = true
	mut folding_host := FoldingHost{}
	assert editor.document_folding_ranges_enabled(mut folding_host)

	context_snapshot := editablecontext.new_snapshot('first\nsecond\nthird')
	context_range := editablecontext.anchor_range_for_row_range(&context_snapshot, editablecontext.RowRange{ start: 1, end: 2 }) or { panic('missing context range') }
	assert context_range.start.point.row == 1 && context_range.end.point.row == 2
	mut context_ranges := [
		editablecontext.ResolvedEditableContextRange{ range: editablecontext.PointRange{ start: editablecontext.Point{}, end: editablecontext.Point{ row: 10 } }, order: 8, context_source: .git_log },
		editablecontext.ResolvedEditableContextRange{ range: editablecontext.PointRange{ start: editablecontext.Point{ row: 3 }, end: editablecontext.Point{ row: 5 } }, order: 2, context_source: .oracle_snippet },
	]
	editablecontext.split_overlapping_ranges(mut context_ranges)
	assert context_ranges.len == 3 && context_ranges[1].context_source == .oracle_snippet

	chunk_text := 'a😀\tb\n'
	chunk := ropechunk.new_chunk(&chunk_text)
	view := chunk.slice(ropechunk.ByteRange{ start: 1, end: 5 })
	assert *view.text() == '😀'
	assert !chunk.is_char_boundary(2)

	status_input := themeschema.StatusColorsContent{ created: '#00ff00' }
	status := themeschema.status_colors_refinement(&status_input)
	colors := themeschema.ThemeColorsContent{}
	refined := themeschema.theme_colors_refinement(&colors, &status, false)
	assert (refined.version_control_added or { panic('missing color fallback') }).a == 1

	comments_json := '{}'
	comments := editoractions.build_toggle_comments(&comments_json) or { panic(err) }
	assert comments.comment_empty_lines && !comments.ignore_indent
	assert comments.name() == 'editor::ToggleComments'
	registry := editoractions.registered_actions()
	assert registry.len == 309

	layout_id := 'com.apple.keylayout.German'
	mapper := macoskeyboard.new_mapper(&layout_id)
	mapped := mapper.map_key_equivalent(macoskeyboard.Keystroke{ key: '[' }, true)
	assert mapped.inner.key == 'ö'

	line := linelayout.LineLayout{ width: 20, len: 2, runs: [linelayout.ShapedRun{ glyphs: [
		linelayout.ShapedGlyph{ index: 0 },
		linelayout.ShapedGlyph{ index: 1, position: linelayout.Point{ x: 10 } },
	] }] }
	assert (line.index_for_x(12) or { -1 }) == 1

	brackets := bracketranges.new_snapshot(bracketranges.SnapshotData{
		text:                 '(x)'
		language_has_grammar: true
		grammars:             [bracketranges.Grammar{ id: 1, brackets_config: bracketranges.BracketsConfig{ open_capture_ix: 0, close_capture_ix: 1, patterns: [bracketranges.Pattern{}] } }]
		query_matches:        [bracketranges.QueryMatch{ captures: [
			bracketranges.Capture{ index: 0, range: bracketranges.ByteRange{ start: 0, end: 1 }, kind: 10 },
			bracketranges.Capture{ index: 1, range: bracketranges.ByteRange{ start: 2, end: 3 }, kind: 20 },
		], scope: bracketranges.ByteRange{ end: 3 } }]
		chunks:               [bracketranges.RowChunk{ anchors: bracketranges.ByteRange{ end: 3 } }]
	})
	pairs := brackets.all_bracket_ranges(bracketranges.ByteRange{ end: 3 })
	assert pairs.entries.len == 1 && pairs.entries[0].close_range.start == 2

	workspace_json := '{"confirm_quit":true}'
	workspace := workspacecontent.workspace_settings_content_from_json(&workspace_json) or { panic(err) }
	assert workspace.confirm_quit or { false }
	assert workspacecontent.DocumentFoldingRanges.on.enabled()
	assert workspacecontent.SemanticTokens.combined.use_tree_sitter()
	println('All ten after-300 batch-two ports passed the combined ownership smoke.')
}
