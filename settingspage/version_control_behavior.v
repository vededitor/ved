// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// page_data.rs:8269. The parent Git/enabled objects must exist before
// the absent disable_git leaf defaults to false. Disabled selects field set 0;
// enabled selects field set 1 containing Git status and Git diff settings.
fn version_control_git_integration_discriminant(settings &SettingsContent, _ &PageContext) ?int {
	if !settings.has('git.enabled') {
		return none
	}
	disabled := settings.read('git.enabled.disable_git') or { sv_bool(false) }
	return if disabled.boolean { 0 } else { 1 }
}

// page_data.rs:8367. None remains absent instead of selecting false.
fn version_control_auto_fetch_discriminant(settings &SettingsContent, _ &PageContext) ?int {
	enabled := settings.read('git.auto_fetch.enabled')?
	return if enabled.boolean { 1 } else { 0 }
}

// page_data.rs:8507-8520.
fn version_control_inline_blame_discriminant(settings &SettingsContent, _ &PageContext) ?int {
	enabled := settings.read('git.inline_blame.enabled')?
	return if enabled.boolean { 1 } else { 0 }
}
