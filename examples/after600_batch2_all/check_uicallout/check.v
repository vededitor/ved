// Public ownership integration control from modules/ui/uicallout/ownership_fixtures/positive.v.txt.
module check_uicallout
import modules.ui.uicallout
pub fn run() {
	view := uicallout.new_callout().severity(.warning).icon('warning').title('message'.to_owned()).render(20)
	assert view.children.len == 2
	assert view.children[0].children[0].icon == 'warning'
}
