module autoupdateui

#include "@VMODROOT/modules/application/autoupdateui/ownership_test_abi.h"
fn C.zedv_aui_reset()
fn C.zedv_aui_release(u64)
fn C.zedv_aui_drop_count(u64) u64
fn release_native(id u64) { C.zedv_aui_release(id) }

enum Failure { none markdown http parse project buffer workspace_update flag_read clear_flag }

struct TestHost implements Owned {
mut:
	release_channel ReleaseChannel
	version Version = Version{major: 1, minor: 21, patch: 3, pre: 'preview.1', build: 'sha'}
	updaters []Handle
	workspace_owners []Handle
	retained []Handle
	preview_workspaces []WeakHandle
	next_id u64 = 100
	events []string
	opened []string
	errors []ReleaseNotesError
	telemetry_events []string
	dismissals []u64
	registration []WorkspaceAction
	failure Failure
	notes_json string = '{"title":"Release 1.21.3","release_notes":"# Highlights\\nHello"}'
	partial_read_error bool
	buffer_text string
	buffer_title string
	api_path string
	has_markdown bool
	project_searchable bool
	activate_preview bool
	disable_ai_value bool
	dismissed_value bool
	show_flag bool
	app_available bool = true
	no_release_url bool
	drop_workspaces_during_buffer bool
	last_client_id u64
	last_language_request u64
	last_task_id u64
	focus_ids []u64
	presentation_ids []u64
}

fn make_host(channel ReleaseChannel) TestHost {
	return TestHost{release_channel: channel, updaters: [new_handle(1, .updater, release_native)],
		workspace_owners: [new_handle(2, .workspace, release_native), new_handle(3, .workspace, release_native)]}
}
fn (mut host TestHost) handle(kind HandleKind) Handle { id := host.next_id; host.next_id++; return new_handle(id, kind, release_native) }
fn (mut host TestHost) lease() NativeLease { id := host.next_id; host.next_id++; return NativeLease{id, release_native} }
fn (mut host TestHost) channel() ReleaseChannel { return host.release_channel }
fn (mut host TestHost) app_version() Version { return host.version.clone() }
fn (mut host TestHost) release_notes_url() ?string { if host.no_release_url { return none }; return 'https://zed.dev/releases/${host.release_channel.dev_name()}' }
fn (mut host TestHost) updater() ?Handle { host.events << 'get-updater'; if host.updaters.len == 0 { return none }; return host.updaters[0].clone() }
fn (mut host TestHost) current_version(_ &Handle) Version { return host.version.clone() }
fn (mut host TestHost) disable_ai() bool { return host.disable_ai_value }
fn (mut host TestHost) announcement_dismissed(key &string) bool { assert *key == delta_announcement_key; return host.dismissed_value }
fn (mut host TestHost) set_announcement_dismissed(key &string, dismissed bool) { assert *key == delta_announcement_key; host.events << 'persist-dismissed'; host.dismissed_value = dismissed }
fn (mut host TestHost) observe_workspaces() NativeLease { host.events << 'observe'; return host.lease() }
fn (mut host TestHost) register_action(_ &Handle, action WorkspaceAction) { host.registration << action }
fn (mut host TestHost) spawn_task(kind TaskKind) NativeLease { host.events << 'spawn-${kind}'; lease := host.lease(); host.last_task_id = lease.id; return lease }
fn (mut host TestHost) client() Handle { host.events << 'client'; handle := host.handle(.client); host.last_client_id = handle.id(); return handle }
fn (mut host TestHost) build_url(_ &Handle, path &string) string { host.api_path = path.clone(); return 'https://zed.dev${*path}' }
fn (mut host TestHost) request_markdown_language(_ &Handle) Handle { host.events << 'request-markdown'; handle := host.handle(.language_request); host.last_language_request = handle.id(); return handle }
fn (mut host TestHost) await_markdown_language(_ &Handle) !Handle { host.events << 'await-markdown'; if host.failure == .markdown { return error('Markdown is unavailable') }; return host.handle(.language) }
fn (mut host TestHost) get_release_notes(_ &Handle, url &string, follow_redirects bool) !HttpResponse {
	host.events << 'get'; assert follow_redirects; assert url.starts_with('https://zed.dev/api/release_notes/v2/')
	if host.failure == .http { return error('HTTP offline') }
	text := if host.failure == .parse { '{invalid' } else { host.notes_json.clone() }
	return HttpResponse{body: text.bytes(), read_error: if host.partial_read_error { ?string('partial body') } else { none }}
}
fn (mut host TestHost) read_response_body(response HttpResponse) BodyRead { host.events << 'read'; return BodyRead{bytes: response.body, error_message: response.read_error} }
fn (mut host TestHost) project_for_workspace(_ &Handle) !Handle { host.events << 'project'; if host.failure == .project { return error('project is closed') }; return host.handle(.project) }
fn (mut host TestHost) project_languages(_ &Handle) Handle { host.events << 'registry'; return host.handle(.language_registry) }
fn (mut host TestHost) request_buffer(_ &Handle, language ?Handle, project_searchable bool) Handle {
	host.events << 'request-buffer'; host.has_markdown = language != none; host.project_searchable = project_searchable
	return host.handle(.buffer_request)
}
fn (mut host TestHost) await_buffer(_ &Handle) !Handle {
	host.events << 'await-buffer'
	if host.drop_workspaces_during_buffer { host.workspace_owners = []Handle{} }
	if host.failure == .buffer { return error('buffer creation failed') }
	return host.handle(.buffer)
}
fn (mut host TestHost) edit_buffer(_ &Handle, text string) { host.events << 'edit'; host.buffer_text = text }
fn (mut host TestHost) singleton_buffer(buffer Handle, title string) Handle { host.events << 'singleton'; host.buffer_title = title; host.retained << buffer; return host.handle(.multibuffer) }
fn (mut host TestHost) begin_workspace_update(_ &Handle) ! { host.events << 'update-workspace'; if host.failure == .workspace_update { return error('workspace update failed') } }
fn (mut host TestHost) create_editor(buffer Handle, project Handle) Handle { host.events << 'editor'; host.retained << buffer; host.retained << project; return host.handle(.editor) }
fn (mut host TestHost) create_preview(mode MarkdownPreviewMode, editor Handle, workspace WeakHandle, language_registry Handle) Handle {
	assert mode == .default_mode
	host.events << 'preview'; host.retained << editor; host.retained << language_registry; host.preview_workspaces << workspace
	return host.handle(.preview)
}
fn (mut host TestHost) add_item_to_active_pane(_ &Handle, preview Handle, position ?int, activate bool) { assert position == none; host.events << 'add-item'; host.activate_preview = activate; host.retained << preview }
fn (mut host TestHost) notify(_ &Handle) { host.events << 'notify' }
fn (mut host TestHost) show_error(_ &Handle, failure ReleaseNotesError) { host.events << 'show-error'; host.errors << failure }
fn (mut host TestHost) open_url(url &string) { host.events << 'open'; host.opened << url.clone() }
fn (mut host TestHost) log_error(message &string) { host.events << 'log:${*message}' }
fn (mut host TestHost) telemetry(event &string) { host.events << 'telemetry'; host.telemetry_events << event.clone() }
fn (mut host TestHost) focus_handle() Handle { handle := host.handle(.focus); host.focus_ids << handle.id(); return handle }
fn (mut host TestHost) workspaces() []Handle { return host.workspace_owners.clone() }
fn (mut host TestHost) show_notification(_ &Handle, _ u64, kind NotificationKind) NativeLease { host.events << 'show-${kind}'; lease := host.lease(); host.presentation_ids << lease.id; return lease }
fn (mut host TestHost) emit_dismiss(id u64) { host.events << 'dismiss'; host.dismissals << id }
fn (mut host TestHost) request_notification_flag(_ &Handle) Handle { host.events << 'request-flag'; return host.handle(.flag_read) }
fn (mut host TestHost) await_notification_flag(_ &Handle) !bool { host.events << 'await-flag'; if host.failure == .flag_read { return error('flag read failed') }; return host.show_flag }
fn (mut host TestHost) begin_app_update() bool { host.events << 'app-update'; return host.app_available }
fn (mut host TestHost) clear_notification_flag(_ &Handle) ! { host.events << 'clear-flag'; if host.failure == .clear_flag { return error('flag clear failed') }; host.show_flag = false }

fn test_init_registers_channel_specific_actions_and_preserves_read_order() {
	for channel in [ReleaseChannel.stable, .preview, .nightly, .dev] {
		mut host := make_host(channel)
		mut app := init(mut host)
		workspace := host.workspace_owners[0].clone()
		app.workspace_created(&workspace, mut host)
		assert host.registration[0] == .view_release_notes_locally
		assert host.registration.len == if channel in [.nightly, .dev] { 2 } else { 1 }
		if channel == .nightly { assert host.events == ['get-updater', 'observe']; assert app.notification_tasks.len == 0 }
		else { assert host.events[0..4] == ['get-updater', 'request-flag', 'spawn-update_notification', 'observe']; assert app.notification_tasks.len == 1 }
		app.run_pending(mut host)
		assert app.notification_count() == 0 && 'clear-flag' !in host.events
	}
}

fn test_stable_and_preview_release_notes_build_full_owned_preview_pipeline() {
	for channel in [ReleaseChannel.stable, .preview] {
		mut host := make_host(channel)
		mut app := Application{}
		workspace := host.workspace_owners[0].clone()
		view_release_notes_locally(mut app, &workspace, mut host)
		assert host.api_path == '/api/release_notes/v2/${channel.dev_name()}/1.21.3-preview.1+sha'
		assert host.events == ['client', 'request-markdown', 'spawn-release_notes']
		app.run_pending(mut host)
		assert host.events[3..] == ['await-markdown', 'get', 'read', 'project', 'registry', 'request-buffer', 'await-buffer', 'edit', 'singleton', 'update-workspace', 'editor', 'preview', 'add-item', 'notify']
		assert host.buffer_title == 'Release 1.21.3' && host.buffer_text == '# Highlights\nHello'
		assert host.has_markdown && !host.project_searchable && host.activate_preview
		assert host.errors.len == 0 && host.preview_workspaces[0].upgrade() != none
	}
}

fn test_nightly_dev_open_browser_and_missing_url_is_quiet() {
	for channel in [ReleaseChannel.nightly, .dev] {
		mut host := make_host(channel)
		mut app := Application{}
		workspace := host.workspace_owners[0].clone()
		view_release_notes_locally(mut app, &workspace, mut host)
		assert host.opened == ['https://zed.dev/releases/${channel.dev_name()}']
		assert app.release_notes_tasks.len == 0 && 'client' !in host.events
		host.no_release_url = true
		view_release_notes_locally(mut app, &workspace, mut host)
		assert host.opened.len == 1 && host.errors.len == 0
	}
}

fn test_markdown_failure_logs_and_partial_read_error_still_uses_valid_body() {
	mut host := make_host(.stable)
	host.failure = .markdown
	host.partial_read_error = true
	mut app := Application{}
	workspace := host.workspace_owners[0].clone()
	view_release_notes_locally(mut app, &workspace, mut host)
	app.run_pending(mut host)
	assert 'log:Markdown is unavailable' in host.events
	assert !host.has_markdown && host.errors.len == 0 && host.activate_preview
}

fn test_http_parse_project_and_buffer_failures_show_browser_error() {
	for failure in [Failure.http, .parse, .project, .buffer] {
		mut host := make_host(.stable)
		host.failure = failure
		mut app := Application{}
		workspace := host.workspace_owners[0].clone()
		view_release_notes_locally(mut app, &workspace, mut host)
		app.run_pending(mut host)
		assert host.errors.len == 1 && !host.activate_preview
		assert host.errors[0].primary_message() == "Couldn't load release notes"
		assert host.errors[0].severity() == .error
		action := host.errors[0].primary_action()
		assert action.kind == .link && action.label == 'View in Browser' && action.url == 'https://zed.dev/releases/stable'
		if failure == .http { assert 'log:HTTP offline' in host.events && 'read' !in host.events }
	}
	mut host := make_host(.stable)
	host.no_release_url = true
	workspace := host.workspace_owners[0].clone()
	notify_release_notes_failed_to_show(&workspace, mut host)
	assert host.errors[0].primary_action().kind == .dismiss
}

fn queue_notes_without_retaining_workspace(mut app Application, mut host TestHost) {
	workspace := host.workspace_owners[0].clone()
	view_release_notes_locally(mut app, &workspace, mut host)
}
fn test_workspace_closure_between_awaits_does_not_retain_or_create_preview() {
	mut host := make_host(.stable)
	host.drop_workspaces_during_buffer = true
	mut app := Application{}
	weak := host.workspace_owners[0].downgrade()
	queue_notes_without_retaining_workspace(mut app, mut host)
	app.run_pending(mut host)
	assert weak.upgrade() == none
	assert !host.activate_preview && host.errors.len == 0
	assert host.events.any(it.contains('workspace no longer exists'))
}

fn test_workspace_update_failure_reports_failed_error_delivery() {
	mut host := make_host(.stable)
	host.failure = .workspace_update
	mut app := Application{}
	queue_notes_without_retaining_workspace(mut app, mut host)
	app.run_pending(mut host)
	assert !host.activate_preview && host.errors.len == 0
	assert 'log:workspace update failed' in host.events
}

fn test_delta_version_gate_ai_preference_and_persistent_dismissal() {
	mut host := make_host(.stable)
	for version in [Version{major: 0, minor: 99}, Version{major: 1, minor: 21, patch: 999}, Version{major: 1, minor: 22, pre: 'rc.1'}] {
		assert announcement_for_version(&version, mut host) == none
	}
	for version in [Version{major: 1, minor: 22}, Version{major: 1, minor: 22, patch: 1, pre: 'rc.1'}, Version{major: 2}] {
		content := announcement_for_version(&version, mut host) or { panic('announcement expected') }
		assert content.heading == 'Introducing Delta' && content.bullet_items.len == 3
	}
	version := Version{major: 1, minor: 22}
	host.disable_ai_value = true
	assert announcement_for_version(&version, mut host) == none
	host.disable_ai_value = false
	host.dismissed_value = true
	assert announcement_for_version(&version, mut host) == none
}

fn test_toast_content_callbacks_render_width_and_focus_clone_lifetime() {
	C.zedv_aui_reset()
	mut host := make_host(.stable)
	version := Version{major: 1, minor: 22}
	content := announcement_for_version(&version, mut host) or { panic('expected content') }
	toast := new_announcement(content, mut host)
	focus := toast.focus_handle()
	assert focus.id() == toast.focus.id()
	view := toast.render(800, 20)
	assert view.self_end && view.flex_none && view.width_rem == 25 && view.max_width_px == 770
	assert view.illustration == 'Delta' && view.bullet_items.len == 3
	assert toast.render(10, 16).max_width_px == 0
	invoke_toast_action(view.secondary_action.clone(), 5, mut host)
	assert host.opened == ['https://delta.dev/docs/getting-started'] && !host.dismissed_value
	assert host.telemetry_events == ['Delta Announcement Secondary Click'] && host.dismissals.len == 0
	invoke_toast_action(view.primary_action.clone(), 5, mut host)
	assert host.events[host.events.len - 4..] == ['telemetry', 'open', 'dismiss', 'persist-dismissed']
	assert host.dismissed_value && host.opened[1] == 'https://delta.dev/'
	toast.dismiss(8, mut host)
	assert host.dismissals == [u64(5), 8]
	invoke_toast_action(view.dismiss_action.clone(), 9, mut host)
	assert host.telemetry_events.last() == 'Delta Announcement Dismiss'
}

fn test_show_update_strips_prebuild_and_clones_announcement_per_workspace() {
	mut host := make_host(.preview)
	mut app := Application{}
	show_update_notification(mut app, mut host)
	assert app.notification_count() == 2
	assert app.notification_message(0) == 'Updated to Zed Preview 1.21.3'
	assert !app.notifications[0].show_suppress_button && app.notifications[0].primary_message == 'View Release Notes'
	host.version = Version{major: 1, minor: 22, pre: 'rc.1', build: 'sha'}
	show_update_notification(mut app, mut host)
	assert app.notification_count() == 2
	assert app.notification_kind(0) == .announcement && app.notification_kind(1) == .announcement
	first := app.render_notification(0, 800, 16) or { panic('missing first announcement') }
	second := app.render_notification(1, 800, 16) or { panic('missing second announcement') }
	assert first.heading == second.heading && first.bullet_items.len == second.bullet_items.len
	id := app.notification_id(0)
	app.click_notification(id, .secondary, mut host)
	assert app.notification_count() == 2 && !host.dismissed_value
	app.click_notification(id, .primary, mut host)
	assert app.notification_count() == 0 && host.dismissed_value
	host.dismissed_value = false
	show_update_notification(mut app, mut host)
	app.click_notification(app.notification_id(0), .dismiss, mut host)
	assert app.notification_count() == 0 && app.active_template.len == 0
}

fn test_generic_message_weak_callback_dismisses_even_after_workspace_closes() {
	mut host := make_host(.stable)
	mut app := Application{}
	show_update_notification(mut app, mut host)
	id := app.notification_id(0)
	weak := host.workspace_owners[0].downgrade()
	host.workspace_owners = []Handle{}
	assert weak.upgrade() == none
	app.click_notification(id, .primary, mut host)
	assert host.dismissals == [id] && app.release_notes_tasks.len == 0
	mut alive_host := make_host(.stable)
	mut alive_app := Application{}
	show_update_notification(mut alive_app, mut alive_host)
	alive_app.click_notification(alive_app.notification_id(0), .primary, mut alive_host)
	assert alive_app.release_notes_tasks.len == 1 && alive_host.dismissals.len == 1
	alive_weak := alive_host.workspace_owners[0].downgrade()
	alive_host.workspace_owners = []Handle{}
	assert alive_weak.upgrade() == none
}

fn test_app_notification_template_reaches_future_workspaces_and_dismisses_globally() {
	C.zedv_aui_reset()
	mut host := make_host(.stable)
	host.version = Version{major: 1, minor: 22}
	mut app := Application{}
	show_update_notification(mut app, mut host)
	assert app.notification_count() == 2
	new_workspace := new_handle(33, .workspace, release_native)
	app.workspace_created(&new_workspace, mut host)
	assert app.notification_count() == 3 && app.notification_kind(2) == .announcement
	view := app.render_notification(2, 600, 16) or { panic('new workspace did not receive the factory') }
	assert view.heading == 'Introducing Delta'
	app.click_notification(app.notification_id(2), .primary, mut host)
	assert app.notification_count() == 0 && app.active_template.len == 0
	for id in host.focus_ids { assert C.zedv_aui_drop_count(id) == 1 }
	for id in host.presentation_ids { assert C.zedv_aui_drop_count(id) == 1 }
	another_workspace := new_handle(34, .workspace, release_native)
	app.workspace_created(&another_workspace, mut host)
	assert app.notification_count() == 0
}

fn test_notification_read_show_clear_order_nightly_skip_and_failure_paths() {
	mut host := make_host(.dev)
	host.show_flag = true
	mut app := init(mut host)
	app.run_pending(mut host)
	assert app.notification_count() == 2 && !host.show_flag
	assert host.events.index('await-flag') < host.events.index('show-message')
	assert host.events.index('show-message') < host.events.index('clear-flag')
	for failure in [Failure.flag_read, .clear_flag] {
		mut failing := make_host(.stable)
		failing.show_flag = true
		failing.failure = failure
		mut failed_app := init(mut failing)
		failed_app.run_pending(mut failing)
		assert failing.show_flag
		if failure == .flag_read { assert failed_app.notification_count() == 0 && 'clear-flag' !in failing.events }
		else { assert failed_app.notification_count() == 2 && 'log:flag clear failed' in failing.events }
	}
	mut unavailable := make_host(.stable)
	unavailable.show_flag = true
	unavailable.app_available = false
	mut unavailable_app := init(mut unavailable)
	unavailable_app.run_pending(mut unavailable)
	assert unavailable_app.notification_count() == 0 && unavailable.show_flag
	mut missing := make_host(.stable)
	missing.updaters = []Handle{}
	mut missing_app := init(mut missing)
	show_update_notification(mut missing_app, mut missing)
	assert missing_app.notification_count() == 0 && missing_app.notification_tasks.len == 0
}

fn cancel_tasks_and_subscription(mut host TestHost) []u64 {
	mut app := init(mut host)
	workspace := host.workspace_owners[0].clone()
	view_release_notes_locally(mut app, &workspace, mut host)
	return [app.subscriptions[0].id, app.notification_tasks[0].lease.id, app.notification_tasks[0].flag_request.id(), host.last_client_id, host.last_language_request, host.last_task_id]
}
fn test_cancelled_task_contexts_and_subscriptions_release_once() {
	C.zedv_aui_reset()
	mut host := make_host(.stable)
	ids := cancel_tasks_and_subscription(mut host)
	for id in ids { assert C.zedv_aui_drop_count(id) == 1 }
	assert C.zedv_aui_drop_count(1) == 0 && C.zedv_aui_drop_count(2) == 0
	mut app := Application{}
	queue_notes_without_retaining_workspace(mut app, mut host)
	client_id := host.last_client_id
	language_id := host.last_language_request
	task_id := host.last_task_id
	app.run_pending(mut host)
	assert C.zedv_aui_drop_count(client_id) == 1 && C.zedv_aui_drop_count(language_id) == 1 && C.zedv_aui_drop_count(task_id) == 1
}
