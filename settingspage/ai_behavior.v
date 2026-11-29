// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// page_data.rs:9137-9142, external AgentSettingsContent setter contract.
// The new sidebar fields supersede legacy settings even when the new value
// is None, so each callback clears its legacy field before assigning.
fn ai_write_threads_sidebar_position(mut settings SettingsContent, value ?Value, _ &PageContext) {
	settings.write('agent.sidebar_side', none)
	settings.write('agent.threads_sidebar.position', value)
}

// page_data.rs:9162-9167.
fn ai_write_threads_sidebar_default_width(mut settings SettingsContent, value ?Value, _ &PageContext) {
	settings.write('agent.threads_sidebar_default_width', none)
	settings.write('agent.threads_sidebar.default_width', value)
}

// page_data.rs:9187-9192.
fn ai_write_threads_sidebar_auto_open(mut settings SettingsContent, value ?Value, _ &PageContext) {
	settings.write('agent.threads_sidebar_auto_open', none)
	settings.write('agent.threads_sidebar.auto_open', value)
}

// page_data.rs:9346-9353. An organization can force feedback off, while an
// enabled organization leaves the user's own optional value in control.
fn ai_agent_feedback_organization_override(organization &OrganizationConfiguration) ?Value {
	if organization.agent_thread_feedback_enabled {
		return none
	}
	return sv_bool(false)
}
