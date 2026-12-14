// vtest vflags: -ownership
module uiupdatebutton

import math

fn record(payload &[]string, _ &ClickEvent, mut context Context) { context.actions << (*payload)[0].clone() }
fn dynamic_tooltip(payload &[]string, context &Context) string { return '${(*payload)[0]} ${context.tooltip_revision}' }
fn test_states_and_progress_geometry() {
	theme := Theme{text: Rgba{r: 1, a: 0.5}, border: Rgba{b: 1, a: 0.75}}
	checking_view := checking().render(&theme)
	assert checking_view.disabled && checking_view.icon.rotation_seconds == 2
	assert checking_view.border_color.b == 1
	assert checking_view.border_color.a == 0.75
	progress := downloading(f32(1.5)).render(&theme)
	assert progress.icon.circular_progress == ?f32(1)
	assert progress.icon.box_size == 12 && progress.icon.radius == 3.75
	assert math.abs(progress.icon.stroke_width - f32(0.9)) < 0.000001
	assert progress.icon.background.a == f32(0.1)
	assert progress.icon.foreground.a == f32(0.5)
	ready := updated('1.0'.to_owned()).render(&theme)
	assert ready.show_dismiss && !ready.disabled
	assert ready.id == 'Restart to Update' && ready.dismiss_id == 'dismiss-Restart to Update'
	assert ready.border_color.a == f32(0.075)
	error_view := errored('network'.to_owned()).render(&theme)
	assert error_view.icon.color == .warning && error_view.show_dismiss
}
fn test_tooltip_rounding_and_clamping() {
	version := '1.2'
	assert downloading_tooltip_message(&version, none) == 'Update to Version: 1.2'
	assert downloading_tooltip_message(&version, f32(-0.1)) == 'Update to Version: 1.2 (0% downloaded)'
	assert downloading_tooltip_message(&version, f32(1.1)) == 'Update to Version: 1.2 (100% downloaded)'
	assert downloading_tooltip_message(&version, f32(0.125)) == 'Update to Version: 1.2 (12% downloaded)'
	assert downloading_tooltip_message(&version, f32(0.375)) == 'Update to Version: 1.2 (38% downloaded)'
}
fn test_owned_callbacks_repeat_and_disabled_main_click() {
	theme := Theme{}
	mut context := Context{}
	view := updated('old').tooltip_fn(TooltipBuilder{payload: ['revision'.to_owned()], builder: dynamic_tooltip}).on_click(ClickHandler{payload: ['click'.to_owned()], handler: record}).on_dismiss(ClickHandler{payload: ['dismiss'.to_owned()], handler: record}).render(&theme)
	assert view.render_tooltip(&context) == ?string('revision 0')
	context.tooltip_revision = 2
	assert view.render_tooltip(&context) == ?string('revision 2')
	event := ClickEvent{}
	view.click(&event, mut context)
	view.dismiss(&event, mut context)
	assert context.actions == ['click', 'dismiss']
	blocked := checking().on_click(ClickHandler{payload: ['bad'.to_owned()], handler: record}).render(&theme)
	blocked.click(&event, mut context)
	assert context.actions.len == 2
	assert preview(&theme).len == 6
}

fn test_download_progress_canvas_preserves_glyph_geometry_and_alpha() {
	theme := Theme{text: Rgba{r: 1, a: 0.5}}
	plain := checking().render(&theme)
	assert plain.icon.progress_canvas() == none
	view := downloading(f32(0.25)).render(&theme)
	canvas := view.icon.progress_canvas()?
	assert canvas.fraction == 0.25
	assert canvas.size == 12 && canvas.radius == 3.75
	assert math.abs(canvas.stroke_width - f32(0.9)) < 0.000001
	assert canvas.background.a == f32(0.1)
	assert canvas.foreground.a == f32(0.5)
	assert canvas.foreground.to_rgb().r == 1
}
