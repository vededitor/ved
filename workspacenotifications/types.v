// SPDX-License-Identifier: GPL-3.0-or-later
// Source-local data and owning projections for GPUI sibling types.
module workspacenotifications

import sync.arc

pub enum IdKind {
	unique
	composite
	named
}

pub struct NotificationId implements Owned, IClone, Drop {
pub mut:
	kind       IdKind
	type_key   string
	element_id string
	name       string
}

pub fn unique[T]() NotificationId { return NotificationId{ type_key: T.name } }

pub fn unique_type(type_key string) NotificationId { return NotificationId{ type_key: type_key } }

pub fn composite[T](id string) NotificationId {
	return NotificationId{ kind: .composite, type_key: T.name, element_id: id }
}

pub fn composite_type(type_key string, id string) NotificationId {
	return NotificationId{ kind: .composite, type_key: type_key, element_id: id }
}

pub fn named(id string) NotificationId { return NotificationId{ kind: .named, name: id } }

pub fn workspace_error_notification_id() NotificationId {
	return unique_type('WorkspaceErrorNotification')
}

pub enum PromptLevel {
	info
	warning
	critical
}

pub enum ErrorSeverity {
	critical
	error
	warning
}

pub enum Icon {
	info
	warning
	x_circle
	minimize
	close
	chevron_down
	arrow_up_right
	arrow_circle
	settings
}

pub enum Color {
	muted
	warning
	error
	text
	custom
}

pub enum IconPosition {
	start
	end
}

pub struct ActionIcon implements Copy {
pub:
	name     Icon
	position IconPosition
}

pub enum ButtonStyle {
	transparent
	outlined
	filled
}

pub enum ActionKind {
	custom
	open_browser
}

pub struct Action implements Owned, IClone, Drop {
pub mut:
	kind   ActionKind
	native []Native
	url    string
}

pub enum CallbackKind {
	custom
	dispatch_action
	dismiss
}

pub struct Callback implements Owned, IClone, Drop {
pub mut:
	kind    CallbackKind
	capture []Native
	action  []Action
	invoke  fn (&Callback, &Backend, u64, u64) ! = missing_callback
}

fn missing_callback(_ &Callback, _ &Backend, _ u64, _ u64) ! {
	return error('caller notification callback unavailable')
}

pub fn (callback &Callback) call(host &Backend, target u64, window_id u64) ! {
	match callback.kind {
		.custom { callback.invoke(callback, host, target, window_id)! }
		.dispatch_action {
			host.perform(Effect{ kind: .dispatch_action, target: target, window_id: window_id, actions: callback.action.clone() })!
		}
		.dismiss {
			host.perform(Effect{ kind: .emit_dismiss, target: target, window_id: window_id })!
		}
	}
}

pub enum HandlerKind {
	action
	dismiss
}

pub struct ErrorAction implements Owned, IClone, Drop {
pub mut:
	label   string
	icon    ?ActionIcon
	tooltip []string
	handler HandlerKind
	action  []Action
}

pub fn dismiss_action() ErrorAction { return ErrorAction{ label: 'Dismiss', handler: .dismiss } }

pub fn link_action(label string, url string) ErrorAction {
	return ErrorAction{ label: label, icon: ActionIcon{ name: .arrow_up_right, position: .end }, action: [Action{ kind: .open_browser, url: url }] }
}

pub struct WorkspaceError implements Owned, IClone, Drop {
pub mut:
	type_key         string = 'String'
	primary_text     string
	secondary_text   []string
	primary_action   ErrorAction = dismiss_action()
	secondary_action []ErrorAction
	severity         ErrorSeverity = .critical
}

pub struct ErrorInfo implements Owned, IClone, Drop {
pub mut:
	display string
	debug   string
	chain   string
}

pub struct PromptAction implements Owned, IClone, Drop {
pub mut:
	title  string
	native []Native
}

pub struct PromptRequest implements Owned, IClone, Drop {
pub mut:
	id       u64
	level    PromptLevel
	lsp_name string
	message  string
	actions  []PromptAction
	native   []Native
}

pub struct PromptResponse implements Owned, IClone, Drop {
pub mut:
	notification arc.Arc[NotificationEntity]
	task         Native
	completed    bool
}

pub enum ContentKind {
	label
	custom
}

pub struct Content implements Owned, IClone, Drop {
pub mut:
	kind   ContentKind
	text   string
	native []Native
}

pub struct ContentBuilder implements Owned, Drop {
pub mut:
	kind    ContentKind
	text    string
	capture []Native
	build   fn (&ContentBuilder, &Backend, u64, u64) !Content = missing_content
}

fn missing_content(_ &ContentBuilder, _ &Backend, _ u64, _ u64) !Content {
	return error('caller AnyElement builder unavailable')
}

pub fn (builder &ContentBuilder) render(host &Backend, id u64, window_id u64) !Content {
	if builder.kind == .label { return Content{ text: builder.text.clone() } }
	return builder.build(builder, host, id, window_id)!
}

pub struct MenuEntry implements Owned, IClone, Drop {
pub mut:
	label    string
	callback arc.Arc[Callback]
}

pub enum FadeKind {
	out
	inside
}

pub struct AutoHideFade implements Copy {
pub:
	kind          FadeKind
	started_at    u64
	start_opacity f32
}

pub struct AutoHideState implements Owned, IClone, Drop {
pub mut:
	remaining_duration u64
	timer_started      ?u64
	hovered            bool
	fade               []AutoHideFade
	task               []Native
}

pub struct MessageNotification implements Owned, IClone, Drop {
pub mut:
	focus                   Native
	scroll                  Native
	content                 arc.Arc[ContentBuilder]
	button_style_value      ?ButtonStyle
	content_icon_value      ?Icon
	content_color           ?Color
	secondary_text          []string
	copy_text_value         []string
	primary_text            []string
	primary_icon_value      ?ActionIcon
	primary_color           ?Color
	primary_callback        []arc.Arc[Callback]
	secondary_message_value []string
	secondary_icon_value    ?ActionIcon
	secondary_color         ?Color
	secondary_callback      []arc.Arc[Callback]
	secondary_menu_entries  []MenuEntry
	more_info_text          []string
	more_info_url_value     []arc.Arc[string]
	close_button            bool = true
	suppress_button         bool = true
	title                   []string
	auto_hide               []AutoHideState
}

pub struct LanguageServerPrompt implements Owned, IClone, Drop {
pub mut:
	focus        Native
	request      []PromptRequest
	scroll       Native
	markdown     Native
	dismiss_task []Native
}

pub enum NotificationKind {
	message
	language_server
}

pub struct NotificationModel implements Owned, IClone, Drop {
pub mut:
	kind    NotificationKind
	message []MessageNotification
	prompt  []LanguageServerPrompt
}

pub struct NativeList implements Owned, IClone, Drop {
pub mut:
	values []Native
}

pub struct NotificationEntity implements Owned, Drop {
pub mut:
	native        Native
	model         Shared[NotificationModel]
	subscriptions Shared[NativeList]
	host          arc.Arc[Backend]
	window_id     u64
}

pub struct View implements Owned, IClone, Drop {
pub mut:
	entities []arc.Arc[NotificationEntity]
	foreign  []Native
}

pub struct Entry implements Owned, IClone, Drop {
pub mut:
	id   NotificationId
	view View
}

pub struct Notifications implements Owned, IClone, Drop {
pub mut:
	values []Entry
}

pub struct WorkspaceData implements Owned, IClone, Drop {
pub mut:
	notifications Notifications
	suppressed    []NotificationId
}

pub struct Workspace implements Owned, Drop {
pub mut:
	native      Native
	state       Shared[WorkspaceData]
	host        arc.Arc[Backend]
	window_id   u64
	toast_tasks Shared[ToastTasks]
}

pub struct Toast implements Owned, Drop {
pub mut:
	id       NotificationId
	message  string
	on_click []ToastClick
	autohide bool
}

pub struct ToastClick implements Owned, IClone, Drop {
pub mut:
	message  string
	callback arc.Arc[Callback]
}

pub struct ToastTask implements Owned, IClone, Drop {
pub mut:
	id   NotificationId
	task Native
}

pub struct ToastTasks implements Owned, IClone, Drop {
pub mut:
	values []ToastTask
}

pub enum BuilderKind {
	message
	error
	language_server
	custom
}

pub struct NotificationBuilder implements Owned, Drop {
pub mut:
	kind        BuilderKind
	message     string
	error_value []WorkspaceError
	prompt      []PromptRequest
	capture     []Native
	build       fn (&NotificationBuilder, &Workspace) !View = missing_builder
}

fn missing_builder(_ &NotificationBuilder, _ &Workspace) !View {
	return error('caller notification builder unavailable')
}

pub struct AppEntry implements Owned, IClone, Drop {
pub mut:
	id      NotificationId
	builder arc.Arc[NotificationBuilder]
}

pub struct AppNotifications implements Owned, IClone, Drop {
pub mut:
	app_notifications []AppEntry
}

pub struct WindowWorkspaces implements Owned, IClone, Drop {
pub mut:
	is_multi_workspace bool
	workspaces         []arc.Weak[Workspace]
}

pub struct AppController implements Owned, Drop {
pub mut:
	registry Shared[AppNotifications]
	windows  Shared[WindowList]
	host     arc.Arc[Backend]
}

pub enum DeferredKind {
	show
	dismiss
}

pub struct DeferredAppOperation implements Owned, IClone, Drop {
pub mut:
	completed bool
	kind      DeferredKind
	app       arc.Arc[AppController]
	id        NotificationId
	builder   []arc.Arc[NotificationBuilder]
}

pub struct ErrorPrompt implements Owned, Drop {
pub mut:
	level     PromptLevel
	message   string
	detail    string
	actions   []string
	window_id u64
}

pub enum NotifyTaskKind {
	workspace_error
	prompt_error
}

pub struct ErrorDetailCallback implements Owned, IClone, Drop {
pub mut:
	capture []Native
	invoke  fn (&ErrorDetailCallback, &ErrorInfo, u64, &Backend) ![]string = missing_detail
}

fn missing_detail(_ &ErrorDetailCallback, _ &ErrorInfo, _ u64, _ &Backend) ![]string {
	return error('caller error detail callback unavailable')
}

pub struct NotifyTask implements Owned, IClone, Drop {
pub mut:
	kind           NotifyTaskKind
	source         Native
	workspace      []arc.Weak[Workspace]
	host           arc.Arc[Backend]
	window_id      u64
	prompt_message string
	detail         []arc.Arc[ErrorDetailCallback]
	prompt_task    []Native
	completed      bool
	values         []Native
}

pub struct WindowList implements Owned, IClone, Drop {
pub mut:
	values []WindowWorkspaces
}

pub struct NotificationSettings implements Copy {
pub:
	lsp_dismiss_timeout_ms ?u64
}
