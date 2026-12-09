// vtest vflags: -ownership
module uilistheader

struct ClickHost { mut: count int }
fn (mut host ClickHost) action(captures &[]string, _ &ClickEvent) { assert captures[0] == 'toggle'; host.count++ }
fn clicked(captures &[]string, event &ClickEvent, mut host Ui2Host) { host.action(captures, event) }

fn test_layout_slots_density_focus_and_callback_sharing() {
	header := new('Header').toggle(false).focused(true).dock(.right).inset(true)
		.toggle_state(true).on_toggle(ToggleCallback{captures: ['toggle'], invoke: clicked})
		.start_slot(Element{kind: 'icon'}).end_slot(Element{kind: 'counter'})
		.end_hover_slot(Element{kind: 'hover_action'})
	tree := header.render(&Settings{density: .comfortable})
	assert tree.group == 'list_header' && tree.id == 'Header'
	content := &tree.children[0]
	assert content.height or { f32(0) } == 1.25
	assert content.padding_x == 0.5 && content.border_right == 2
	assert content.border_color == 'border_focused'
	assert content.background == 'ghost_element_selected'
	assert content.children[2].visible_on_hover == 'list_header'
	left := &content.children[0]
	assert left.children[0].open or { true } == false
	assert left.children[1].children[0].kind == 'icon'
	mut host := Ui2Host(ClickHost{})
	left.children[0].click(&ClickEvent{}, mut host)
	left.children[1].click(&ClickEvent{}, mut host)
	if mut host is ClickHost { assert host.count == 2 }
	assert preview(&Settings{}).children.len == 3
}
