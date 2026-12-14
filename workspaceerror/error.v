// Zed crates/workspace/src/workspace_error.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module workspaceerror

import time

pub enum ErrorSeverity { critical error warning }
pub fn (severity ErrorSeverity) auto_dismiss_delay() ?time.Duration {
	return match severity {
		.critical { none }
		.error { 30 * time.second }
		.warning { 20 * time.second }
	}
}

// The behavior triggered when the user invokes an ErrorAction.
pub enum HandlerKind {
	// Run the provided callback when the action is invoked.
	// The notification is still dismissed afterwards by the button's click handler.
	action
	// Dismiss the notification without running any extra logic.
	dismiss
}
pub struct ErrorActionHandler {
pub:
	kind HandlerKind
	action_id string
	url string
}

pub enum IconPosition { start end }

// An icon to display on an action button, with its position relative to the label.
//
// Bundled together so the position is only carried around when an icon is actually set
// — there's no meaningful "position" without an icon to position.
pub struct ActionIcon {
pub:
	name string
	position IconPosition
}
// Show name at the start (left) of the action button label.
pub fn start_icon(name string) ActionIcon { return ActionIcon{name: name, position: .start} }
// Show name at the end (right) of the action button label.
pub fn end_icon(name string) ActionIcon { return ActionIcon{name: name, position: .end} }

pub struct ErrorAction {
pub:
	label string
	handler ErrorActionHandler
pub mut:
	icon ?ActionIcon
	tooltip ?string
}
pub fn new_action(label string, action_id string) ErrorAction {
	return ErrorAction{label: label, handler: ErrorActionHandler{kind: .action, action_id: action_id}}
}
// Creates a dismiss-only action labelled "Dismiss".
//
// Useful as a sensible default for WorkspaceError.primary_action when the error has no
// recovery affordance beyond closing the notification.
pub fn dismiss() ErrorAction { return ErrorAction{label: 'Dismiss', handler: ErrorActionHandler{kind: .dismiss}} }

// Show icon at the start (left) of the action button label.
pub fn (mut action ErrorAction) with_icon(icon string) { action.icon = start_icon(icon) }
// Show icon at the end (right) of the action button label.
//
// Useful for actions that navigate the user elsewhere — for example the trailing
// ⇗ produced by link.
pub fn (mut action ErrorAction) with_end_icon(icon string) { action.icon = end_icon(icon) }
pub fn link(label string, url string) ErrorAction {
	mut action := ErrorAction{label: label, handler: ErrorActionHandler{kind: .action, action_id: 'OpenBrowser', url: url}}
	action.with_end_icon('ArrowUpRight')
	return action
}
// Missing V UI workspace action dispatcher.
pub interface ActionHost {
mut:
	dispatch(action_id &string, url &string)
	dismiss_notification()
}
pub fn (action &ErrorAction) invoke(mut host ActionHost) {
	if action.handler.kind == .action { host.dispatch(&action.handler.action_id, &action.handler.url) }
	host.dismiss_notification()
}
pub interface WorkspaceError {
	primary_message() string
	secondary_message() ?string
	// The primary action shown in the error notification.
	//
	// If in doubt, use ErrorAction.dismiss.
	primary_action() ErrorAction
	secondary_action() ?ErrorAction
	severity() ErrorSeverity
}
// Owned strings, static strings and formatted errors share this adapter.
pub struct MessageError {
pub:
	message string
}
pub fn (e &MessageError) primary_message() string { return e.message.clone() }
pub fn (e &MessageError) secondary_message() ?string { return none }
pub fn (e &MessageError) primary_action() ErrorAction { return dismiss() }
pub fn (e &MessageError) secondary_action() ?ErrorAction { return none }
pub fn (e &MessageError) severity() ErrorSeverity { return .critical }
pub struct PortalError {
	message string
}
pub fn new_portal_error(message string) PortalError { return PortalError{message: message} }
pub fn (e &PortalError) primary_message() string { return e.message.clone() }
pub fn (e &PortalError) secondary_message() ?string { return none }
pub fn (e &PortalError) primary_action() ErrorAction { return link('See docs', 'https://zed.dev/docs/linux#i-cant-open-any-files') }
pub fn (e &PortalError) secondary_action() ?ErrorAction { return none }
pub fn (e &PortalError) severity() ErrorSeverity { return .critical }
