// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

pub fn (mut view ThreadView) refresh_sandbox_status(mut cx ViewContext) ?VerifiedSandboxStatus {
	view.as_native_thread(&cx) or { return none }
	refresh := cx.thread_controls.sandbox_refresh[view.session_id] or {
		if view.controls.pending_sandbox_request == 0 {
			view.controls.pending_sandbox_request = cx.allocate_task_id()
			cx.effect(HostEffect{ kind: 'native.refresh_verified_sandbox_status', session_id: view.session_id.clone(), task_id: view.controls.pending_sandbox_request })
		}
		return none
	}
	if known := view.controls.sandbox_status_key {
		if known == refresh.key { return view.controls.sandbox_status }
	}
	if ready := refresh.ready {
		view.controls.sandbox_status = ready.clone()
		view.controls.sandbox_status_key = refresh.key.clone()
		view.controls.pending_sandbox_status_key = none
		view.controls.pending_sandbox_request = 0
		return ready.clone()
	}
	if pending := view.controls.pending_sandbox_status_key {
		if pending == refresh.key { return none }
	}
	if view.controls.pending_sandbox_request != 0 {
		cx.effect(HostEffect{ kind: 'cancel_sandbox_status_wait', session_id: view.session_id.clone(), task_id: view.controls.pending_sandbox_request })
	}
	view.controls.sandbox_status = none
	view.controls.sandbox_status_key = none
	view.controls.pending_sandbox_status_key = refresh.key.clone()
	view.controls.pending_sandbox_request = if refresh.request_id != 0 {
		refresh.request_id
	} else {
		cx.allocate_task_id()
	}
	cx.effect(HostEffect{
		kind:       'await_verified_sandbox_status'
		session_id: view.session_id.clone()
		task_id:    view.controls.pending_sandbox_request
		payload:    {
			'key': refresh.key.clone()
		}
	})
	return none
}

pub fn (mut view ThreadView) complete_sandbox_status(request_id u64, key string, status VerifiedSandboxStatus, mut cx ViewContext) ! {
	if request_id == 0 || request_id != view.controls.pending_sandbox_request {
		return error('Sandbox status completion is stale')
	}
	if pending := view.controls.pending_sandbox_status_key {
		if pending != key {
			return error('Sandbox status key changed while verification was pending')
		}
	}
	view.controls.sandbox_status = status.clone()
	view.controls.sandbox_status_key = key.clone()
	view.controls.pending_sandbox_status_key = none
	view.controls.pending_sandbox_request = 0
	cx.thread_controls.sandbox_refresh[view.session_id.clone()] = SandboxStatusRefresh{ key: key, ready: status }
	cx.notify()
}

pub fn (mut view ThreadView) render_sandbox_status(mut cx ViewContext) ?UiElement {
	status := view.refresh_sandbox_status(mut cx) or { return none }
	settings := status.settings_sandbox.clone()
	thread_layer := status.thread_sandbox.clone()
	unsandboxed := settings.unsandboxed || thread_layer.unsandboxed
	mut tooltip := UiElement{ kind: 'sandbox_status_tooltip' }
	if settings.unsandboxed {
		tooltip.text = 'Disabled in settings'
	} else {
		settings_display := augment_settings_sandbox_policy(&settings.policy, status.baseline_writable_paths)
		tooltip.children << sandbox_section('Defined in your settings:', &settings_display, true)
		if thread_layer.unsandboxed {
			tooltip.text = 'Disabled for this thread'
			tooltip.children[0].style['disabled'] = 'true'
		} else {
			tooltip.text = 'Sandbox enabled'
			thread_display := SandboxPolicyDisplay.from_policy(&thread_layer.policy)
			if !sandbox_policy_grants_nothing(&thread_display) {
				tooltip.children << sandbox_section('Allowed for this thread:', &thread_display, false)
			}
		}
	}
	mut button := ctrl_button('sandbox-status', 'Sandbox', 'open_sandbox_settings', {})
	button.style['icon'] = if unsandboxed { 'lock_off' } else { 'lock' }
	button.style['color'] = if unsandboxed { 'muted' } else { 'default' }
	button.children << tooltip
	return UiElement{
		kind:     'h_flex'
		style:    {
			'gap': '1'
		}
		children: [button, UiElement{
			kind:  'divider'
			style: {
				'direction': 'vertical'
			}
		}]
	}
}

pub fn SandboxPolicyDisplay.from_policy(policy &SandboxPolicySnapshot) SandboxPolicyDisplay {
	mut entries := []WritableEntryDisplay{}
	if !policy.filesystem_unrestricted {
		for path in policy.writable_paths { entries << WritableEntryDisplay{ path: path.clone() } }
	}
	return SandboxPolicyDisplay{ fs: SandboxFsDisplay{ unrestricted: policy.filesystem_unrestricted, entries: entries }, network: policy.network.clone() }
}

pub fn augment_settings_sandbox_policy(policy &SandboxPolicySnapshot, baseline []string) SandboxPolicyDisplay {
	if policy.filesystem_unrestricted {
		return SandboxPolicyDisplay{ fs: SandboxFsDisplay{ unrestricted: true }, network: policy.network.clone() }
	}
	mut merged := []string{}
	for path in baseline { if path !in merged { merged << path.clone() } }
	for path in policy.writable_paths { if path !in merged { merged << path.clone() } }
	mut entries := []WritableEntryDisplay{}
	for path in merged { entries << WritableEntryDisplay{ path: path.clone() } }
	$if linux {
		entries << WritableEntryDisplay{ isolated_tmp: true }
	}
	return SandboxPolicyDisplay{ fs: SandboxFsDisplay{ entries: entries }, network: policy.network.clone() }
}

pub fn sandbox_section(title string, policy &SandboxPolicyDisplay, show_empty bool) UiElement {
	mut groups := []UiElement{}
	if show_empty || !fs_grants_nothing(&policy.fs) {
		groups << UiElement{ kind: 'sandbox_group', text: 'Write Access', children: sandbox_fs_rows(&policy.fs) }
	}
	if show_empty || !network_grants_nothing(&policy.network) {
		groups << UiElement{ kind: 'sandbox_group', text: 'Network Access', children: sandbox_network_rows(&policy.network) }
	}
	return UiElement{ kind: 'sandbox_section', text: title, children: groups }
}

pub fn sandbox_policy_grants_nothing(policy &SandboxPolicyDisplay) bool {
	return fs_grants_nothing(&policy.fs) && network_grants_nothing(&policy.network)
}

pub fn fs_grants_nothing(fs &SandboxFsDisplay) bool {
	return !fs.unrestricted && fs.entries.len == 0
}

pub fn network_grants_nothing(network &SandboxNetworkPolicy) bool {
	return match network.kind {
		.blocked { true }
		.restricted { network.allowed_domains.len == 0 }
		.unrestricted { false }
	}
}

pub fn sandbox_fs_rows(fs &SandboxFsDisplay) []UiElement {
	if fs.unrestricted {
		return [UiElement{ kind: 'sandbox_message', text: 'All paths except protected Git metadata' }]
	}
	if fs.entries.len == 0 { return [UiElement{ kind: 'sandbox_message', text: 'None' }] }
	mut rows := []UiElement{}
	for entry in fs.entries {
		rows << UiElement{
			kind: 'sandbox_path'
			text: if entry.isolated_tmp {
				'/tmp (isolated)'
			} else {
				entry.path.clone()
			}
		}
	}
	return rows
}

pub fn sandbox_network_rows(network &SandboxNetworkPolicy) []UiElement {
	if network.kind == .unrestricted {
		return [UiElement{ kind: 'sandbox_message', text: 'All domains (unrestricted)' }]
	}
	if network.kind == .blocked || network.allowed_domains.len == 0 {
		return [UiElement{ kind: 'sandbox_message', text: 'None' }]
	}
	return network.allowed_domains.map(UiElement{ kind: 'sandbox_domain', text: it.clone() })
}
