// vtest vflags: -ownership -enable-globals
module uitreeviewitem

import sync.arc

__global tree_releases int

fn tree_click(payload &[]string, event &ClickEvent, mut context EventContext) {
	assert payload[0] == 'click'
	context.notifications += u64(event.count)
}
fn tree_hover(_ &[]string, hovered bool, mut context EventContext) { if hovered { context.notifications += 10 } }
fn tree_secondary(_ &[]string, event &MouseDownEvent, mut context EventContext) { if event.right { context.notifications += 100 } }
fn tree_tooltip(payload &[]string, mut context EventContext) string { context.notifications++; return payload[0].clone() }
fn tree_release(_ u64) { tree_releases++ }

fn test_tree_accessibility_styles_and_nested_layout() {
	theme := Theme{rem_pixels: 14, border: Color{a: 0.8}, element_active: Color{a: 0.6}}
	root := new_item('root'.to_owned(), 'Root'.to_owned()).root_item(true).expanded(true).toggle_state(true).render(&theme)
	assert root.inner_role == 'tree_item'
	assert root.aria_label == 'Root' && root.aria_selected && root.aria_level == 1
	assert root.aria_expanded or { false }
	assert root.disclosure && root.disclosure_expanded
	assert root.height_rems == 2
	assert root.border_color.a == f32(0.8)*f32(0.4)
	assert (root.background or { panic('missing selection') }).a == f32(0.3)
	assert !root.label_muted
	child := new_item('child'.to_owned(), 'Child'.to_owned()).group_name('group'.to_owned()).tab_index(3).render(&theme)
	assert child.aria_level == 2 && child.aria_expanded == none
	assert !child.disclosure && child.indent_width_pixels == 22 && child.indent_line_width_pixels == 1
	assert child.nested_full_width && child.nested_flex_grow
	assert child.label_muted && child.border_color.a == 0
	assert child.tab_index or { -1 } == 3
}

fn test_disabled_only_filters_primary_click() {
	item := new_item('id'.to_owned(), 'Label'.to_owned()).root_item(true)
		.on_click(ClickHandler{payload: ['click'], invoke: tree_click})
		.on_toggle(ClickHandler{payload: ['click'], invoke: tree_click})
		.on_hover(HoverHandler{invoke: tree_hover})
		.on_secondary_mouse_down(MouseHandler{invoke: tree_secondary})
		.tooltip(TooltipBuilder{payload: ['tip'], build: tree_tooltip}).disabled(true).render(&Theme{})
	mut context := EventContext{}
	assert !item.click(&ClickEvent{}, mut context)
	assert item.toggle(&ClickEvent{}, mut context)
	assert item.hover(true, mut context)
	assert !item.secondary_mouse_down(&MouseDownEvent{right: false}, mut context)
	assert item.secondary_mouse_down(&MouseDownEvent{}, mut context)
	assert item.open_tooltip(mut context) or { '' } == 'tip'
	assert context.notifications == 112
}

fn tree_ownership_scope() arc.Weak[NativeOwner] {
	owner := arc.new(NativeOwner{id: 1, release: tree_release})
	weak := owner.downgrade()
	item := new_item('id'.to_owned(), 'Label'.to_owned()).root_item(true).track_focus(&owner)
		.on_toggle(ClickHandler{payload: ['click'], owners: [owner.clone()], invoke: tree_click}).render(&Theme{})
	assert owner.strong_count() == 3
	mut context := EventContext{}
	assert item.toggle(&ClickEvent{}, mut context)
	return weak
}

fn test_callback_capture_and_focus_owner_release() {
	tree_releases = 0
	weak := tree_ownership_scope()
	assert weak.upgrade() == none
	assert tree_releases == 1
}

fn test_component_previews_preserve_source_flags() {
	examples := preview(&Theme{})
	assert examples.len == 4
	assert examples[0].items.len == 6
	assert examples[1].items[1].aria_selected
	assert examples[2].items[0].aria_selected
	assert examples[3].items[0].aria_selected
	assert scope() == 'Navigation'
	assert description().contains('parent-child')
}
