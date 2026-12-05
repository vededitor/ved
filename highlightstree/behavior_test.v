module highlightstree

import sync.arc

fn sample_range(start int, end int) AnchorRange {
	return AnchorRange{Anchor{ buffer_id: 1, excerpt_id: 10, point: Point{0, start}, offset: start }, Anchor{ buffer_id: 1, excerpt_id: 10, point: Point{0, end}, offset: end }}
}

fn sample_editor() Editor {
	return Editor{
		id:              7
		cursor:          sample_range(2, 3).start
		snapshot:        Snapshot{ excerpts: [Excerpt{ id: 10, buffer_id: 1, path: 'example.v', end_offset: 100, captures: [SyntaxCapture{ range: sample_range(1, 4), capture_name: 'variable', highlight_id: 1 }] }] }
		text_highlights: [TextHighlight{
			key:    'search'
			ranges: [
				sample_range(0, 9),
				sample_range(0, 9),
			]
		}]
		semantic_tokens: [SemanticToken{
			range:          sample_range(1, 3)
			token_type:     'variable'
			modifiers:      ['readonly']
			modifier_label: 'readonly'
			rules:          [SemanticRule{
				modifiers: ['readonly']
				styles:    [
					'missing',
					'variable',
				]
			}]
		}]
	}
}

fn test_categories_and_color_preview() {
	assert HighlightCategory{ kind: .text, key: 'search' }.label() == 'text: search'
	assert HighlightCategory{ kind: .syntax, capture_name: 'type', theme_key: 'type.builtin' }.label() == 'syntax: type → type.builtin'
	assert HighlightCategory{ kind: .semantic, token_type: 'variable', token_modifiers: 'readonly', theme_key: 'constant' }.label() == 'semantic token: variable [readonly] → constant'
	assert format_hsla_as_hex(Hsla{ h: 0, s: 1, l: 0.5 }) == '#FF0000'
	assert format_hsla_as_hex(Hsla{ h: 1.0 / 3, s: 1, l: 0.5, a: 0.5 }) == '#00FF0080'
	preview := render_style_preview(HighlightStyle{ font_weight: 700, underline: false }, true)
	assert preview.text == 'bold underline'
}

fn test_refresh_filters_sorting_selection_and_lifetime() {
	workspace := arc.new(Workspace{ id: 1 })
	theme := arc.new(SyntaxTheme{ entries: [ThemeEntry{ id: 1, name: 'variable' }] })
	editor := arc.new(sample_editor())
	mut app := App{}
	mut view := new_view(workspace.downgrade(), &editor, theme.clone(), 42, 100, mut app)
	assert view.take_refresh_job(129) == none
	job := view.take_refresh_job(130) or { panic('missing refresh') }
	view.complete_job(job.run(), mut app)
	assert view.entry_count() == 3
	assert view.selected() or { -1 } == 1
	view.select_next(mut app)
	assert view.selected() or { -1 } == 2
	assert app.operations[app.operations.len - 2].ranges[0].start.point.column == 4
	view.toggle(.semantic, mut app)
	assert view.entry_count() == 2
	mut toolbar := new_toolbar()
	assert toolbar.set_active_pane_item(&view, mut app) == 'primary-left'
	assert (toolbar.render_header(&view) or { panic('header') }).text == '2 / 3 highlights'
	view.toggle(.text, mut app)
	view.toggle(.syntax, mut app)
	assert view.entry_count() == 0
	assert view.items().len == 0
	filtered_node := view.render()
	assert filtered_node.text == 'All highlights are filtered out'
	clone := view.clone_on_split(43, 200, mut app)
	assert clone.entry_count() == 0
	view.handle_item_removed(7, mut app)
	empty_node := view.render()
	assert empty_node.text == 'Not attached to an editor'
	assert editor.get().id == 7
}

fn test_stale_refresh_and_excerpt_separators() {
	workspace := arc.new(Workspace{})
	theme := arc.new(SyntaxTheme{})
	mut app := App{}
	editor := arc.new(sample_editor())
	mut view := new_view(workspace.downgrade(), &editor, theme, 3, 0, mut app)
	job := view.take_refresh_job(30) or { panic('job') }
	output := job.run()
	view.schedule_refresh_highlights(31)
	view.complete_job(output, mut app)
	assert view.entry_count() == 0
	view.apply_highlight_refresh([HighlightEntry{ range: sample_range(0, 1), buffer_id: 1, buffer_point_range: PointRange{Point{0, 0}, Point{0, 1}}, category: HighlightCategory{ kind: .text } }], mut app)
	assert !view.update_selection_for_cursor(Anchor{ valid: false }, &Snapshot{}, false)
	assert view.selected() == none
}

struct ExpiredHandles {
	editor arc.Weak[Editor]
	theme  arc.Weak[SyntaxTheme]
}

fn release_view_and_refresh_job() ExpiredHandles {
	workspace := arc.new(Workspace{})
	editor := arc.new(sample_editor())
	theme := arc.new(SyntaxTheme{})
	weak_editor := editor.downgrade()
	weak_theme := theme.downgrade()
	mut app := App{}
	mut view := new_view(workspace.downgrade(), &editor, theme.clone(), 98, 0, mut app)
	assert editor.strong_count() == 2
	assert theme.strong_count() == 2
	job := view.take_refresh_job(30) or { panic('job') }
	assert theme.strong_count() == 3
	assert job.input.snapshot.excerpts.len == 1
	return ExpiredHandles{weak_editor, weak_theme}
}

fn test_view_and_refresh_job_release_shared_owners() {
	expired := release_view_and_refresh_job()
	assert expired.editor.upgrade() == none
	assert expired.theme.upgrade() == none
}
