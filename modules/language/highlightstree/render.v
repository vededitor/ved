module highlightstree

pub fn (view &HighlightsTreeView) render_entry(entry &HighlightEntry, selected bool) Node {
	return Node{
		kind:     'highlight-entry'
		text:     entry.range_display.clone()
		children: [
			render_style_preview(entry.style, selected),
			Node{ kind: 'label', text: entry.category.label(), attrs: ['small', 'muted'] },
		]
		attrs:    ['h-flex', 'gap-1', 'pl-0.5rem', 'hover:element_hover',
			if selected { 'text-bg:element_selected' } else { 'text-bg:transparent' }]
	}
}

pub fn (view &HighlightsTreeView) render_separator(label &string) Node {
	return Node{
		kind:  'excerpt-separator'
		text:  label.clone()
		attrs: ['h-flex', 'gap-1', 'px-0.5rem', 'background:surface_background', 'border-bottom-1',
			'border:border_variant', 'small', 'muted']
	}
}

pub fn (view &HighlightsTreeView) compute_items(start int, end int) []Node {
	mut nodes := []Node{}
	for index in int_max(0, start) .. int_min(end, view.display_items.len) {
		item := &view.display_items[index]
		if item.separator {
			nodes << view.render_separator(&item.label)
		} else {
			selected := if selected := view.selected_item_ix {
				selected == item.entry_ix
			} else {
				false
			}
			node := view.render_entry(&view.cached_entries[item.entry_ix], selected)
			nodes << Node{ kind: node.kind.clone(), text: node.text.clone(), attrs: node.attrs.clone(), children: node.children.clone(), entry_ix: item.entry_ix }
		}
	}
	return nodes
}

// Typed event dispatch retains the original closures' selection/hover behavior.
pub fn (mut view HighlightsTreeView) mouse_down(entry_ix int, mut app App) {
	view.selected_item_ix = entry_ix
	view.skip_next_scroll = true
	view.update_editor_with_range_for_entry(entry_ix, mut app, select_editor_range)
	app.notify(view.id)
}

pub fn (mut view HighlightsTreeView) mouse_move(entry_ix int, mut app App) {
	if old := view.hovered_item_ix {
		if old == entry_ix { return }
	}
	view.hovered_item_ix = entry_ix
	view.update_editor_with_range_for_entry(entry_ix, mut app, highlight_editor_range)
	app.notify(view.id)
}

pub fn (view &HighlightsTreeView) render() Node {
	if view.display_items.len > 0 {
		return Node{
			kind:     'uniform-list'
			id:       'HighlightsTreeView'
			children: view.compute_items(0, view.display_items.len)
			attrs:    [
				'flex-1',
				'track-focus',
				'key-context:HighlightsTreeView',
				'action:select_previous',
				'action:select_next',
				'background:editor_background',
				'size-full',
				'track-scroll',
				'text-bg:background',
				'vertical-scrollbar',
			]
		}
	}
	mut text := ''.to_owned()
	mut detail := ''.to_owned()
	if _ := view.editor_handle() {
		if view.cached_entries.len > 0 {
			text = 'All highlights are filtered out'.to_owned()
			detail = 'Enable text, syntax, or semantic highlights in the toolbar'.to_owned()
		} else {
			text = 'No highlights found'.to_owned()
			detail = 'The editor has no text, syntax, or semantic token highlights'.to_owned()
		}
	} else {
		text = 'Not attached to an editor'.to_owned()
		detail = 'Focus an editor to show highlights'.to_owned()
	}
	return Node{
		kind:     'empty-state'
		text:     text
		children: [Node{ kind: 'label', text: detail, attrs: ['small'] }]
		attrs:    [
			'v-flex',
			'items-center',
			'text-center',
			'gap-2',
			'max-width-3.5',
			'size-full',
			'justify-center',
		]
	}
}

pub enum Toggle {
	text
	syntax
	semantic
}

// Toggles showing text highlights.
// Toggles showing semantic token highlights.
// Toggles showing syntax token highlights.
pub fn (mut view HighlightsTreeView) toggle(toggle Toggle, mut app App) {
	match toggle {
		.text { view.show_text_highlights = !view.show_text_highlights }
		.syntax { view.show_syntax_tokens = !view.show_syntax_tokens }
		.semantic { view.show_semantic_tokens = !view.show_semantic_tokens }
	}
	if editor := view.editor_handle() {
		snapshot := editor.get().snapshot.clone()
		view.rebuild_display_items(&snapshot)
	}
	app.notify(view.id)
}

// Placeholder handle for GPUI's mutable entity store. The toolbar uses an entity ID
// and the host passes its matching borrowed view when rendering or dispatching.
pub struct HighlightsTreeToolbarItemView {
mut:
	tree_view         ?u64
	subscription      ?u64
	settings_deployed bool
}

pub fn new_toolbar() HighlightsTreeToolbarItemView { return HighlightsTreeToolbarItemView{} }

pub fn default_toolbar() HighlightsTreeToolbarItemView { return new_toolbar() }

pub fn (toolbar &HighlightsTreeToolbarItemView) render_header(view &HighlightsTreeView) ?Node {
	id := toolbar.tree_view or { return none }
	if id != view.id { return none }
	total := view.cached_entries.len
	filtered := view.entry_count()
	label := if filtered == total {
		'${total} highlights'
	} else {
		'${filtered} / ${total} highlights'
	}
	return Node{ kind: 'button-like', id: 'highlights header', text: label }
}

pub fn (toolbar &HighlightsTreeToolbarItemView) render_settings_button(view ?&HighlightsTreeView) Node {
	mut text := true
	mut syntax := true
	mut semantic := true
	if tree := view {
		text = tree.show_text_highlights
		syntax = tree.show_syntax_tokens
		semantic = tree.show_semantic_tokens
	}
	return Node{
		kind:     'popover-menu'
		id:       'highlights-tree-settings'
		text:     'Highlights Settings'
		attrs:    ['anchor:top-right', 'icon:filter', 'icon-size:small',
			'deployed:${toolbar.settings_deployed}']
		children: [
			Node{
				kind:  'toggle'
				text:  'Text Highlights'
				id:    'ToggleTextHighlights'
				attrs: [
					'selected:${text}',
					'icon-position:start',
				]
			},
			Node{
				kind:  'toggle'
				text:  'Syntax Tokens'
				id:    'ToggleSyntaxTokens'
				attrs: [
					'selected:${syntax}',
					'icon-position:start',
				]
			},
			Node{
				kind:  'toggle'
				text:  'Semantic Tokens'
				id:    'ToggleSemanticTokens'
				attrs: [
					'selected:${semantic}',
					'icon-position:start',
				]
			},
		]
	}
}

pub fn (toolbar &HighlightsTreeToolbarItemView) render_toolbar(view ?&HighlightsTreeView) Node {
	mut children := []Node{}
	if tree := view {
		if header := toolbar.render_header(tree) { children << header }
	}
	children << toolbar.render_settings_button(view)
	return Node{ kind: 'h-flex', attrs: ['gap-1'], children: children }
}

pub fn (mut toolbar HighlightsTreeToolbarItemView) set_active_pane_item(view ?&HighlightsTreeView, mut app App) string {
	if tree := view {
		toolbar.tree_view = tree.id
		toolbar.subscription = tree.id
		app.operations << Operation{ kind: 'observe-tree-notifications', entity_id: tree.id }
		return 'primary-left'
	}
	toolbar.tree_view = none
	toolbar.subscription = none
	return 'hidden'
}

pub fn (toolbar &HighlightsTreeToolbarItemView) toggle_entry(toggle Toggle, mut view HighlightsTreeView, mut app App) {
	id := toolbar.tree_view or { return }
	if id == view.id { view.toggle(toggle, mut app) }
}
