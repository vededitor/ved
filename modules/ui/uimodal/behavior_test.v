// vtest vflags: -ownership
module uimodal

import sync.arc
import modules.gpui.gpuicolor

struct TestHost { mut: cancellations int }
fn (mut host TestHost) dispatch_cancel() ! { host.cancellations++ }
fn test_header_order_description_and_dismiss_action() {
	theme := Theme{base04_rems: 0.4, base08_rems: 0.8, base12_rems: 1.2}
	mut header := new_header().headline('Headline'.to_owned()).description('Details'.to_owned()).icon(Node{kind: .icon, text: 'Info'}).show_dismiss_button(true)
	header.extend([text_element('Extra'.to_owned())])
	view := header.render(&theme)
	assert view.style.min_width_zero && view.style.flex_none
	assert view.style.padding_top_rems == f32(0.8)
	assert view.style.padding_bottom_rems == f32(0.4)
	assert view.style.padding_left_rems == f32(1.2)
	column := &view.children[0]
	assert column.children.len == 2
	left := &column.children[0].children[0]
	assert left.children.len == 3
	assert left.children[0].text == 'Info'
	assert left.children[1].kind == .headline && left.children[1].text == 'Headline'
	assert left.children[1].color == .muted && left.children[1].text_size == .small
	assert left.children[2].text == 'Extra'
	assert column.children[1].text == 'Details'
	assert column.children[1].style.margin_bottom_rems == f32(0.5)
	mut host := TestHost{}
	column.children[0].children[1].click(mut host) or { panic(err) }
	assert host.cancellations == 1
}
fn release_test_lease(_ u64) {}
fn consume_rendered(node Node) { drop_owned(node) }
fn test_modal_owns_scroll_and_defers_section_style() {
	owner := arc.new(NativeLease{id: 7, release: release_test_lease})
	mut modal := new('Settings'.to_owned(), ScrollHandle{owner: owner.clone()})
	modal.extend([text_element('before'.to_owned())])
	mut section := new_section().meta('metadata'.to_owned())
	section.extend([text_element('body'.to_owned())])
	modal = modal.section(section).show_dismiss(true).footer(new_footer())
	theme := Theme{base06_rems: 0.625}
	view := modal.render(&theme)
	assert view.id == 'Settings' && view.children.len == 3
	assert view.children[1].id == 'Settings_container'
	assert view.children[1].style.overflow_y_scroll
	assert view.children[1].children[0].text == 'before'
	assert view.children[1].children[1].children[1].style.padding_left_rems == f32(1.25)
	assert view.children[1].children[1].children[2].style.flex_one
	assert owner.strong_count() == 2
	consume_rendered(view)
	assert owner.strong_count() == 1
	plain := new('plain'.to_owned(), none).render(&theme)
	assert !plain.children[1].style.overflow_y_scroll
}
fn test_footer_sections_rows_and_slots() {
	theme := Theme{border_variant: gpuicolor.hsla(0.1, 0.2, 0.3, 0.4)}
	footer := default_footer().start_slot(text_element('start'.to_owned())).end_slot(text_element('end'.to_owned())).render(&theme)
	assert footer.children.len == 2
	assert footer.children[0].children[0].text == 'start'
	assert footer.children[1].children[0].text == 'end'
	assert footer.style.border_top_pixels == 1 && footer.style.border_color.a == f32(0.4)
	empty_footer := new_footer().start_slot(none).render(&theme)
	assert empty_footer.children.len == 2 && empty_footer.children[0].children.len == 0
	section := default_section().padded(false).header(section_header_from_shared('Section'.to_owned()).end_slot(text_element('slot'.to_owned()))).render(&theme)
	assert section.children[1].style.padding_left_rems == 0
	assert section.children[0].children[0].id == 'Section'
	assert section.children[0].children[0].children[0].style.height_rems == ?f32(1.75)
	mut row := default_row()
	row.extend([text_element('row'.to_owned())])
	row_view := row.render()
	assert row_view.style.width_full && row_view.style.padding_top_rems == f32(0.25)
	assert row_view.children[0].text == 'row'
	text := 'Static'
	assert section_header_from_static(&text).render(&theme).id == 'Static'
	assert default_header().render(&theme).children[0].children.len == 1
}
