// Public ownership integration control from uilabel/ownership_fixtures/positive.v.txt.
module check_uilabel
import uilabel
pub fn run() {
	mut label := uilabel.new_label('before'.to_owned())
	assert *label.borrow_text() == 'before'
	label.set_text('after'.to_owned())
	theme := uilabel.Theme{buffer_font_family: 'Mono'}
	rendered := label.italic().render(&theme)
	assert *rendered.text.get() == 'after'
}
