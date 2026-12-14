// vtest vflags: -ownership
module uiavatar

import modules.gpui.gpuicolor
import sync.arc

fn test_avatar_size_border_fallback_and_grayscale() {
	theme := Theme{rem_size: 20, element_disabled: gpuicolor.hsla(0, 0, 0.1, 0.7), text_muted: gpuicolor.hsla(0, 0, 0.5, 0.4)}
	view := new(image_uri('avatar.png'.to_owned())).grayscale(true).border_color(gpuicolor.red()).size(rems(2)).render(&theme)
	width := view.style.width or { panic('missing width') }
	assert width.value == 42 && width.unit == .pixels
	assert view.style.border_pixels == 1 && view.style.rounding == .full
	assert view.children[0].grayscale && view.children[0].style.size_full
	assert view.children[0].fallback[0].children[0].icon == .person
	assert view.children[0].fallback[0].children[0].icon_rems == f32(14) / 16
	assert view.children[0].fallback[0].children[0].icon_color.a == f32(0.4)
	plain := new(image_uri('x'.to_owned())).size(pixels(9)).size(none).render(&theme)
	assert (plain.style.width or { panic('missing width') }).value == 20
	assert plain.style.border_pixels == 0 && plain.children.len == 1
}
fn tooltip_text(payload &[]string, mut context TooltipContext) TooltipView {
	context.revision++
	return TooltipView{text: '${(*payload)[0]} ${context.revision}'}
}
fn test_audio_indicator_owned_tooltip_repeats_and_offsets() {
	theme := Theme{rem_size: 32, error: gpuicolor.red()}
	view := new_audio_indicator(.deafened).tooltip(TooltipBuilder{payload: ['status'.to_owned()], build: tooltip_text}).render(&theme)
	assert (view.style.width or { panic('missing width') }).value == 24
	assert (view.style.height or { panic('missing height') }).value == f32(10) / 16
	assert (view.style.bottom or { panic('missing bottom') }).value == f32(-3) / 16
	assert view.children[0].id == 'muted-indicator'
	assert view.children[0].children[0].icon == .audio_off
	assert view.children[0].style.padding_x_pixels == 4 && view.children[0].style.padding_y_pixels == 2
	mut context := TooltipContext{}
	first := view.children[0].open_tooltip(mut context) or { panic('tooltip missing') }
	second := view.children[0].open_tooltip(mut context) or { panic('tooltip missing') }
	assert first.text == 'status 1' && second.text == 'status 2'
	muted := new_audio_indicator(.muted).render(&theme)
	assert muted.children[0].children[0].icon == .mic_mute
	assert muted.children[0].open_tooltip(mut context) == none
}
fn test_availability_rounding_and_late_theme_resolution() {
	theme := Theme{rem_size: 21.25, created: gpuicolor.green(), deleted: gpuicolor.red()}
	avatar := new(image_uri('x'.to_owned())).indicator(Indicator(new_availability_indicator(.free).border_color(gpuicolor.white())))
	view := avatar.render(&theme)
	indicator := &view.children[1].children[0]
	assert (indicator.style.width or { panic('missing size') }).value == 13
	assert indicator.style.radius_pixels == 13
	assert indicator.style.border_pixels == 2
	assert (indicator.style.bottom or { panic('missing offset') }).value == -2
	assert (indicator.style.background or { panic('missing color') }).h == gpuicolor.green().h
	busy := new_availability_indicator(.busy).avatar_size(f32(20)).render(&theme)
	assert (busy.style.width or { panic('missing size') }).value == 8
	assert (busy.style.background or { panic('missing color') }).h == gpuicolor.red().h
}
fn release_test_resource(_ u64) {}
fn consume_avatar(node Node) { drop_owned(node) }
fn test_native_resource_retention_and_all_previews() {
	owner := arc.new(NativeLease{id: 9, release: release_test_resource})
	theme := Theme{}
	view := new(native_image(owner.clone())).indicator(Indicator(native_element(owner.clone()))).render(&theme)
	assert owner.strong_count() == 3
	consume_avatar(view)
	assert owner.strong_count() == 1
	previews := preview(&theme)
	assert previews.gap_rems == f32(1.5) && previews.examples.len == 7
	assert previews.examples[2].description.contains('visual space')
	assert previews.examples[6].name == 'Availability: Busy'
	assert scope() == 'Collaboration' && description().contains('Avatar::new')
}
