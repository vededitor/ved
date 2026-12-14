// Public ownership integration control from modules/gpui/gpuitextexample/ownership_fixtures/positive.v.txt.
module check_gpuitextexample
import modules.gpui.gpuitextexample as typography
pub fn run() {
	app := typography.new_app()
	assert typography.get_global(&app).get().font_size == 16
	specimen := typography.new_specimen(1)
	copy := specimen.clone()
	first := specimen.scale(2).render(16, &app)
	second := copy.invert().render(16, &app)
	assert first.text_size == 32 && second.text_size == 16
	mut example := typography.new_text_example()
	view := example.render(16, &app)
	mut events := typography.EventContext{}
	typography.invoke_click(&view.children[0].children[0], mut example, mut events)
	assert events.notifications == 1
}
