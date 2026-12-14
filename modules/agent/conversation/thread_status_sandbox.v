// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.sandboxtooltip as tooltip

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
	unsandboxed := status.settings_sandbox.unsandboxed || status.thread_sandbox.unsandboxed
	tree := status_tooltip(&status).render(&cx.thread_entries.file_icons)
	mut button := ctrl_button('sandbox-status', 'Sandbox', 'open_sandbox_settings', {})
	button.style['icon'] = if unsandboxed { 'lock_off' } else { 'lock' }
	button.style['color'] = if unsandboxed { 'muted' } else { 'default' }
	button.children << UiElement{
		kind: 'sandbox_status_tooltip'
		children: [callout_element(&tree, none)]
	}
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

fn status_tooltip(status &VerifiedSandboxStatus) tooltip.SandboxStatusTooltip {
	if status.settings_sandbox.unsandboxed { return tooltip.disabled_in_settings() }
	display := augment_settings_sandbox_policy(&status.settings_sandbox.policy, status.baseline_writable_paths)
	settings := sandbox_section('Defined in your settings:', &display, true)
	if status.thread_sandbox.unsandboxed { return tooltip.disabled_for_thread(settings) }
	overrides := SandboxPolicyDisplay.from_policy(&status.thread_sandbox.policy)
	if sandbox_policy_grants_nothing(&overrides) { return tooltip.enabled(settings, none) }
	return tooltip.enabled(settings, sandbox_section('Allowed for this thread:', &overrides, false))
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

pub fn sandbox_section(title string, policy &SandboxPolicyDisplay, show_empty bool) tooltip.SandboxSection {
	mut section := tooltip.new_section(title)
	if show_empty || !fs_grants_nothing(&policy.fs) {
		section = section.group(tooltip.new_group('Write Access').rows(sandbox_fs_rows(&policy.fs)))
	}
	if show_empty || !network_grants_nothing(&policy.network) {
		section = section.group(tooltip.new_group('Network Access').rows(sandbox_network_rows(&policy.network)))
	}
	return section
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

pub fn sandbox_fs_rows(fs &SandboxFsDisplay) []tooltip.SandboxRow {
	if fs.unrestricted { return [tooltip.message('All paths except protected Git metadata')] }
	if fs.entries.len == 0 { return [tooltip.message('None')] }
	mut rows := []tooltip.SandboxRow{}
	for entry in fs.entries {
		rows << tooltip.path(if entry.isolated_tmp { '/tmp (isolated)' } else { entry.path.clone() })
	}
	return rows
}

pub fn sandbox_network_rows(network &SandboxNetworkPolicy) []tooltip.SandboxRow {
	if network.kind == .unrestricted { return [tooltip.message('All domains (unrestricted)')] }
	if network_grants_nothing(network) { return [tooltip.message('None')] }
	return network.allowed_domains.map(tooltip.domain(it.clone()))
}
