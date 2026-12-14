// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

fn test_status_button_renders_verified_policy_and_keeps_settings_action() {
	mut cx := ViewContext{}
	mut view := ThreadView{session_id: 'session'}
	assert view.render_sandbox_status(mut cx) == none
	view.core.connection.native = true
	view.core.connection.native_threads['session'] = &NativeProfileThread{}
	assert view.render_sandbox_status(mut cx) == none
	cx.thread_entries.file_icons['/project'] = 'project.svg'
	status := VerifiedSandboxStatus{
		baseline_writable_paths: ['/project']
		settings_sandbox: ThreadSandboxSnapshot{policy: SandboxPolicySnapshot{writable_paths: ['/project']}}
		thread_sandbox: ThreadSandboxSnapshot{policy: SandboxPolicySnapshot{
			network: SandboxNetworkPolicy{kind: .restricted, allowed_domains: ['example.org']}
		}}
	}
	view.complete_sandbox_status(view.controls.pending_sandbox_request, 'ready', status, mut cx)!
	row := view.render_sandbox_status(mut cx)?
	button := &row.children[0]
	assert button.style['icon'] == 'lock'
	assert button.actions[0].kind == 'thread_control.open_sandbox_settings'
	root := &button.children[0].children[0]
	assert root.children[0].text == 'Sandboxing'
	assert root.style['w_rems_from_px'] == '280'
	content := &root.children[1]
	settings := &content.children[0]
	assert settings.children[0].text == 'Defined in your settings:'
	assert settings.children[1].children[1].children[1].children[0].style['path'] == 'project.svg'
	assert settings.children[2].children[1].children[1].text == 'None'
	overrides := &content.children[1].children[1]
	assert overrides.children.len == 2
	assert overrides.children[0].text == 'Allowed for this thread:'
	network := &overrides.children[1].children[1]
	assert network.children[0].text == 'Network Access'
	assert network.children[1].children[1].children[0].text == 'example.org'
	mut window := Window{id: 'main'}
	assert view.dispatch_thread_control_action(&button.actions[0], mut window, mut cx)
	effect := cx.effects.last()
	assert effect.kind == 'window.dispatch_action'
	assert effect.payload['action'] == 'OpenSettingsAt'
	assert effect.payload['path'] == 'agent.sandbox_permissions'
	assert effect.payload['window'] == 'main'
}

fn test_status_button_disabled_and_empty_overrides() {
	mut cx := ViewContext{}
	mut view := ThreadView{session_id: 'session'}
	view.core.connection.native = true
	view.core.connection.native_threads['session'] = &NativeProfileThread{}
	for i in 0 .. 3 {
		cx.thread_controls.sandbox_refresh['session'] = SandboxStatusRefresh{
			key: i.str()
			ready: VerifiedSandboxStatus{
				settings_sandbox: ThreadSandboxSnapshot{unsandboxed: i == 2}
				thread_sandbox: ThreadSandboxSnapshot{unsandboxed: i > 0}
			}
		}
		row := view.render_sandbox_status(mut cx)?
		button := &row.children[0]
		content := &button.children[0].children[0].children[1]
		if i == 0 {
			assert content.children.len == 1
			assert button.style['icon'] == 'lock'
		} else {
			assert button.style['icon'] == 'lock_off' && button.style['color'] == 'muted'
			if i == 1 {
				assert content.children[0].style['opacity'] == '0.5'
				assert content.children[2].text == 'Sandboxing is disabled for this thread'
			} else {
				assert content.children.len == 1
				assert content.children[0].text == 'You have sandboxing disabled in settings.'
			}
		}
	}
}
