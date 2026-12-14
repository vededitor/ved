// SPDX-License-Identifier: GPL-3.0-or-later
// Component preview examples are production source, including their local errors.
module workspacenotifications

import sync.arc

pub fn scope() string { return 'Notification' }

pub fn description() string {
	return 'A workspace notification that surfaces a message in a framed container, with an optional title, secondary message, copy button, and primary/secondary action buttons.'
}

pub struct PreviewError implements Copy {}

pub fn (_ PreviewError) primary_message() string {
	return 'Something went wrong while loading your project.'
}

pub fn (_ PreviewError) primary_action() ErrorAction { return dismiss_action() }

pub fn (_ PreviewError) secondary_message() []string {
	return ['Check your network connection and try again.']
}

pub fn (_ PreviewError) severity() ErrorSeverity { return .error }

pub struct BasicError implements Copy {}

pub fn (_ BasicError) primary_message() string { return 'Failed to save the file.' }

pub fn (_ BasicError) primary_action() ErrorAction { return dismiss_action() }

pub fn (_ BasicError) severity() ErrorSeverity { return .critical }

pub struct LanguageServerError implements Copy {}

pub fn (_ LanguageServerError) primary_message() string {
	return 'Error: Prepare rename via rust-analyzer failed: No references found at position'
}

pub fn (_ LanguageServerError) secondary_message() []string { return []string{} }

pub fn (_ LanguageServerError) primary_action() ErrorAction { return dismiss_action() }

pub fn (_ LanguageServerError) severity() ErrorSeverity { return .critical }

pub struct PortalSetupError implements Copy {}

pub fn (_ PortalSetupError) primary_message() string {
	return 'Linux desktop portal initialization failed.'
}

pub fn (_ PortalSetupError) secondary_message() []string {
	return ['Zed needs an xdg-desktop-portal implementation to open files.']
}

pub fn (_ PortalSetupError) severity() ErrorSeverity { return .critical }

pub fn (_ PortalSetupError) primary_action() ErrorAction {
	return link_action('See Docs', 'https://zed.dev/docs/linux#i-cant-open-any-files')
}

pub struct UpdateRequiredError implements Copy {}

pub fn (_ UpdateRequiredError) primary_message() string {
	return 'An update is required to continue using Zed AI.'
}

pub fn (_ UpdateRequiredError) severity() ErrorSeverity { return .critical }

pub fn (_ UpdateRequiredError) primary_action() ErrorAction {
	return link_action('Update Zed', 'https://zed.dev/releases')
}

pub fn (_ UpdateRequiredError) secondary_action() []ErrorAction { return [dismiss_action()] }

pub struct PreviewExample implements Owned, IClone, Drop {
pub mut:
	label        string
	notification arc.Arc[NotificationEntity]
	width        f32 = 440
}

pub struct PreviewGroup implements Owned, IClone, Drop {
pub mut:
	title    string
	examples []PreviewExample
}

pub struct Preview implements Owned, IClone, Drop {
pub mut:
	groups  []PreviewGroup
	gap     int = 6
	padding int = 4
}

pub fn preview(host &arc.Arc[Backend], window_id u64) !Preview {
	mut result := Preview{}
	defer { result.drop() }
	mut states := PreviewGroup{ title: 'States' }
	defer { states.drop() }
	states.examples << PreviewExample{ label: 'Normal', notification: message_entity(new_message('A regular informational notification.', host.get(), window_id)!, host.clone(), window_id)! }
	states.examples << PreviewExample{ label: 'With Title', notification: message_entity((new_message('Some informational content for the user.', host.get(), window_id)!).with_title('Notification Title'), host.clone(), window_id)! }
	states.examples << PreviewExample{ label: 'With Primary Action (start icon)', notification: message_entity((new_message('A new version of Zed is available for download.', host.get(), window_id)!).with_title('Update Available').primary_message('Restart Now').primary_icon(.arrow_circle), host.clone(), window_id)! }
	states.examples << PreviewExample{ label: 'With Primary Action (end icon)', notification: message_entity((new_message('Release notes for this version are available online.', host.get(), window_id)!).with_title('What’s New').primary_message('Read Release Notes').primary_end_icon(.arrow_up_right), host.clone(), window_id)! }
	long_message := 'Errors in user keymap file. In section with context = "Workspace":\n• In binding "ctrl-r", expected two-element array of [name, input], found ["editor::Apply"].\n• In binding "ctrl-shift-r", action "editor::Reload" is not registered.'
	states.examples << PreviewExample{ label: 'Long Content + Primary Action', notification: message_entity((new_message(long_message, host.get(), window_id)!).primary_message('Open Keymap File').primary_icon(.settings), host.clone(), window_id)! }
	error_value := PreviewError{}
	states.examples << PreviewExample{ label: 'Error', notification: message_entity(from_workspace_error(WorkspaceError{ type_key: 'PreviewError', primary_text: error_value.primary_message(), primary_action: error_value.primary_action(), secondary_text: error_value.secondary_message(), severity: error_value.severity() }, host.get(), window_id)!, host.clone(), window_id)! }
	result.groups << states.clone()
	mut headers := PreviewGroup{ title: 'Header Actions (top right)' }
	defer { headers.drop() }
	headers.examples << PreviewExample{ label: 'Close Only', notification: message_entity(new_message('Default header with just a close button.', host.get(), window_id)!, host.clone(), window_id)! }
	headers.examples << PreviewExample{ label: 'Copy + Close', notification: message_entity((new_message('This message can be copied to the clipboard.', host.get(), window_id)!).copy_text('This message can be copied to the clipboard.'), host.clone(), window_id)! }
	headers.examples << PreviewExample{ label: 'No Close', notification: message_entity((new_message("This notification can't be closed manually.", host.get(), window_id)!).show_close_button(false), host.clone(), window_id)! }
	result.groups << headers.clone()
	mut errors := PreviewGroup{ title: 'Workspace Errors' }
	defer { errors.drop() }
	basic := BasicError{}
	language := LanguageServerError{}
	portal := PortalSetupError{}
	update := UpdateRequiredError{}
	errors.examples << PreviewExample{ label: 'Basic', notification: message_entity(from_workspace_error(WorkspaceError{ type_key: 'BasicError', primary_text: basic.primary_message(), primary_action: basic.primary_action(), severity: basic.severity() }, host.get(), window_id)!, host.clone(), window_id)! }
	errors.examples << PreviewExample{ label: 'With Secondary Message', notification: message_entity(from_workspace_error(WorkspaceError{ type_key: 'LanguageServerError', primary_text: language.primary_message(), secondary_text: language.secondary_message(), primary_action: language.primary_action(), severity: language.severity() }, host.get(), window_id)!, host.clone(), window_id)! }
	errors.examples << PreviewExample{ label: 'With Documentation Link', notification: message_entity(from_workspace_error(WorkspaceError{ type_key: 'PortalSetupError', primary_text: portal.primary_message(), secondary_text: portal.secondary_message(), primary_action: portal.primary_action(), severity: portal.severity() }, host.get(), window_id)!, host.clone(), window_id)! }
	errors.examples << PreviewExample{ label: 'With Primary + Secondary Action', notification: message_entity(from_workspace_error(WorkspaceError{ type_key: 'UpdateRequiredError', primary_text: update.primary_message(), primary_action: update.primary_action(), secondary_action: update.secondary_action(), severity: update.severity() }, host.get(), window_id)!, host.clone(), window_id)! }
	result.groups << errors.clone()
	return result.clone()
}
