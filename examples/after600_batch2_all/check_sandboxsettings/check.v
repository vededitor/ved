// Public ownership integration control from modules/settings/sandboxsettings/ownership_fixtures/positive.v.txt.
module check_sandboxsettings
import modules.settings.sandboxsettings
pub fn run() {
	mut cx := sandboxsettings.Context{}
	row := sandboxsettings.render_host_row(0, 'example.com'.to_owned(), &cx)
	assert row.text == 'example.com'
	page := sandboxsettings.render_list_section('Domains', '', [row], sandboxsettings.render_add_host_input(&cx), sandboxsettings.Hsla{})
	assert page.children.len == 3
	sandboxsettings.set_sandbox_enabled(true, mut cx)
	update := cx.pending.pop_left()
	mut user := sandboxsettings.UserSettings{}
	update.apply(mut user)
	assert (user.sandbox.allow_unsandboxed or { panic('missing boolean') }) == false
	assert user.has_sandbox_permissions
}
