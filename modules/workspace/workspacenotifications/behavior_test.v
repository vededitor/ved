// SPDX-License-Identifier: GPL-3.0-or-later
module workspacenotifications

import sync.arc

#flag -I @VMODROOT/modules/workspace/workspacenotifications
#include "fixture.h"

fn C.wn_reset()
fn C.wn_create(&char) u64
fn C.wn_release(u64)
fn C.wn_created_count() int
fn C.wn_released_count() int
fn C.wn_dump()
fn C.wn_event(int, u64, &char)
fn C.wn_event_count(int) int
fn C.wn_last_text() &char
fn C.wn_last_target() u64
fn C.wn_set_clock(u64)
fn C.wn_clock() u64
fn C.wn_duration(u64)
fn C.wn_last_duration() u64
fn C.wn_set_status(int)
fn C.wn_status() int
fn C.wn_set_prompt_status(int)
fn C.wn_prompt_status() int
fn C.wn_set_timeout(int)
fn C.wn_timeout() int
fn C.wn_set_fail_prompt(int)
fn C.wn_prompt_fails() int
fn C.wn_response(int)
fn C.wn_response_count() int
fn C.wn_selected_index() int
fn C.wn_schedule(int)
fn C.wn_schedule_count(int) int

fn fixture_release(value &NativeResource) { C.wn_release(value.id) }

fn fixture_native(kind string) Native {
	return native(NativeResource{ id: C.wn_create(kind.str), kind: kind, release: fixture_release })
}

fn fixture_create(_ &NativeResource, request &CreateRequest) !Native {
	return fixture_native(request.kind.str())
}

fn fixture_effect(_ &NativeResource, effect &Effect) ! {
	C.wn_event(int(effect.kind), effect.target, effect.text.str)
}

fn fixture_observe(_ &NativeResource, request &Observation) !Native {
	assert request.notification.len == 1
	assert request.workspace.len == 1
	return fixture_native('subscription:${request.kind}')
}

fn fixture_clock(_ &NativeResource) !u64 { return C.wn_clock() }

fn fixture_timer(_ &NativeResource, duration u64) !Native {
	C.wn_duration(duration)
	return fixture_native('timer')
}

fn fixture_poll(_ &NativeResource, task &Native) !TaskReply {
	status := if task.resource().kind == 'window_prompt' {
		C.wn_prompt_status()
	} else {
		C.wn_status()
	}
	if status == 0 { return TaskReply{} }
	if status == 2 {
		return TaskReply{
			status:     .failed
			error_info: ErrorInfo{
				display: 'display'
				debug:   'debug'
				chain:   if task.resource().kind == 'newline_error' {
					'chain\n'
				} else {
					'chain'
				}
			}
		}
	}
	if task.resource().kind == 'success_value' {
		return TaskReply{ status: .ready, values: [fixture_native('result')] }
	}
	return TaskReply{ status: .ready }
}

fn fixture_settings(_ &NativeResource) !NotificationSettings {
	if C.wn_timeout() < 0 { return NotificationSettings{} }
	return NotificationSettings{ lsp_dismiss_timeout_ms: u64(C.wn_timeout()) }
}

fn fixture_respond(_ &NativeResource, request &PromptRequest, index int) !Native {
	assert request.actions.len > index
	C.wn_response(index)
	return fixture_native('response')
}

fn fixture_prompt(_ &NativeResource, prompt &ErrorPrompt) !Native {
	assert prompt.level == .critical
	assert prompt.actions == ['OK']
	C.wn_event(100, prompt.window_id, prompt.detail.str)
	if C.wn_prompt_fails() != 0 { return error('window closed') }
	return fixture_native('window_prompt')
}

fn fixture_workspace(_ &NativeResource, _ u64) ![]arc.Weak[Workspace] {
	return []arc.Weak[Workspace]{}
}

fn fixture_response_schedule(_ &NativeResource, task &PromptResponse) ! {
	assert !task.completed
	C.wn_schedule(1)
}

fn fixture_task_schedule(_ &NativeResource, task &NotifyTask) ! {
	assert !task.completed
	C.wn_schedule(2)
}

fn fixture_defer_schedule(_ &NativeResource, operation &DeferredAppOperation) ! {
	assert !operation.completed
	C.wn_schedule(3)
}

fn fixture_window(_ &NativeResource, _ u64) !bool { return C.wn_prompt_fails() == 0 }

fn fixture_host() arc.Arc[Backend] {
	return backend(Backend{ resource: fixture_native('host'), window_available: fixture_window, create: fixture_create, effect: fixture_effect, observe: fixture_observe, now: fixture_clock, timer: fixture_timer, poll: fixture_poll, settings: fixture_settings, respond: fixture_respond, prompt: fixture_prompt, workspace_for_window: fixture_workspace, schedule_response: fixture_response_schedule, schedule_task: fixture_task_schedule, schedule_deferred: fixture_defer_schedule })
}

fn fixture_no_detail(_ &ErrorDetailCallback, _ &ErrorInfo, _ u64, _ &Backend) ![]string {
	return []string{}
}

fn fixture_detail(_ &ErrorDetailCallback, error_info &ErrorInfo, window_id u64, _ &Backend) ![]string {
	assert error_info.debug == 'debug'
	assert window_id == 7
	return ['custom detail']
}

fn fixture_callback(callback &Callback, host &Backend, target u64, window_id u64) ! {
	assert callback.capture.len == 1
	host.perform(Effect{ kind: .dispatch_action, target: target, window_id: window_id, text: callback.capture[0].resource().kind.clone() })!
}

fn fixture_custom_content(builder &ContentBuilder, _ &Backend, _ u64, _ u64) !Content {
	return Content{ kind: .custom, text: builder.text.clone(), native: builder.capture.clone() }
}

fn assert_all_released() {
	if C.wn_created_count() != C.wn_released_count() { C.wn_dump() }
	assert C.wn_created_count() == C.wn_released_count()
}

fn last_text() string { return unsafe { C.wn_last_text().vstring().clone() } }

fn test_ids_insertion_suppression_and_release() {
	C.wn_reset()
	mut host := fixture_host()
	mut owner := workspace(fixture_native('workspace'), host.clone(), 7)
	assert unique[int]() == unique_type('int')
	assert composite[int]('x') != named('x')
	mut id := named('notice')
	show_notification(&owner, id.clone(), arc.new(NotificationBuilder{ message: 'first' }))!
	assert owner.get().has_notification(&id)
	mut state := owner.get().state.snapshot()
	assert state.notifications.values.len == 1
	mut first := state.notifications.values[0].view.entities[0].clone()
	mut leases := first.get().subscriptions.snapshot()
	assert leases.values.len == 2
	leases.drop()
	state.drop()
	show_notification(&owner, id.clone(), arc.new(NotificationBuilder{ message: 'replacement' }))!
	assert C.wn_event_count(int(EffectKind.notify)) == 3
	owner.get().suppress_notification(&id)!
	assert !owner.get().has_notification(&id)
	assert owner.get().is_notification_suppressed(id.clone())
	before := C.wn_created_count()
	show_notification(&owner, id.clone(), arc.new(NotificationBuilder{ message: 'hidden' }))!
	assert C.wn_created_count() == before
	owner.get().clear_all_notifications()!
	first.drop()
	id.drop()
	owner.drop()
	host.drop()
	assert_all_released()
}

fn test_timers_hover_fades_and_duration_progress() {
	C.wn_reset()
	mut host := fixture_host()
	mut state := auto_hide_state(10_000_000_000, host.get())!
	assert C.wn_last_duration() == 10_000_000_000
	C.wn_set_clock(4_000_000_000)
	state.set_hovered(true, host.get(), 1, 7)!
	assert state.remaining_duration == 6_000_000_000 && state.task.len == 0
	state.set_hovered(false, host.get(), 1, 7)!
	assert C.wn_last_duration() == 6_000_000_000
	state.finish_timer()
	state.start_fading_out(host.get())!
	C.wn_set_clock(5_000_000_000)
	assert state.opacity(host.get())! == f32(0.5)
	state.set_hovered(true, host.get(), 1, 7)!
	assert state.fade[0].kind == .inside
	C.wn_set_clock(5_100_000_000)
	assert state.opacity(host.get())! == f32(0.75)
	C.wn_set_clock(5_200_000_000)
	assert !state.refresh_animation(host.get())! && !state.needs_animation_frame()
	state.set_hovered(false, host.get(), 1, 7)!
	assert C.wn_last_duration() == 0
	state.finish_timer()
	state.start_fading_out(host.get())!
	C.wn_set_clock(7_200_000_000)
	assert state.refresh_animation(host.get())!
	assert duration_progress(0, 0) == 1 && duration_progress(4, 2) == 1
	assert duration_progress(0, 100) == 0
	state.drop()
	host.drop()
	assert_all_released()
}

fn test_message_render_actions_and_owned_view() {
	C.wn_reset()
	mut host := fixture_host()
	mut builder := arc.new(ContentBuilder{ kind: .custom, text: 'body', capture: [fixture_native('body-owner')], build: fixture_custom_content })
	mut message := (new_from_builder(builder.clone(), host.get(), 7)!).with_title('Title').primary_message('Go').primary_end_icon(.arrow_up_right).primary_icon_color(.warning).primary_on_click(Callback{ capture: [fixture_native('primary')], invoke: fixture_callback }).secondary_message('Again').secondary_icon(.settings).secondary_icon_color(.error).secondary_on_click(Callback{ capture: [fixture_native('secondary')], invoke: fixture_callback }).secondary_menu_entry('Menu', Callback{ capture: [fixture_native('menu')], invoke: fixture_callback }).copy_text('copy').secondary_content('secondary').content_icon(.info, .muted).more_info_message('Docs').more_info_url('https://example.test')
	mut entity := message_entity(message.clone(), host.clone(), 7)!
	mut view := render_message(&entity, &RenderEnvironment{ window_id: 7, current_view: 9, viewport_height: 1000, line_height: 20, shift: true })!
	assert view.title == ['Title'] && view.content.text == 'body'
	assert view.content_max_height == 600 && view.icon_wrapper_height == 20
	assert view.buttons.len == 3 && view.buttons[1].split && view.buttons[1].split_transparent
	icon := view.buttons[0].icon or { panic('missing icon') }
	assert icon == ActionIcon{ name: .arrow_up_right, position: .end }
	assert view.close[0].suppress && view.close[0].meta == ['Click to Close']
	view.click_button(0)!
	view.click_button(1)!
	view.secondary_menu[0].click(0)!
	assert C.wn_event_count(int(EffectKind.dispatch_action)) == 3
	assert C.wn_event_count(int(EffectKind.emit_dismiss)) == 3
	view.click_button(2)!
	assert last_text() == 'https://example.test'
	view.copy()!
	assert last_text() == 'copy'
	view.click_close()!
	assert C.wn_event_count(int(EffectKind.emit_suppress)) == 1
	view.modifiers_changed()!
	assert C.wn_last_target() == 9
	entity.drop()
	message.drop()
	builder.drop()
	view.click_button(0)!
	view.drop()
	host.drop()
	assert_all_released()
}

fn test_error_builder_fluent_options_and_render_branches() {
	C.wn_reset()
	mut host := fixture_host()
	mut message := from_workspace_error(WorkspaceError{ primary_text: 'error', secondary_text: ['details'], primary_action: ErrorAction{ label: 'Retry', icon: ActionIcon{ name: .settings }, action: [Action{ native: [fixture_native('retry')] }] }, secondary_action: [dismiss_action()], severity: .warning }, host.get(), 7)!
	assert message.auto_hide.len == 1 && C.wn_last_duration() == 20_000_000_000
	assert !message.suppress_button && message.copy_text_value == ['error']
	mut entity := message_entity(message.clone(), host.clone(), 7)!
	mut view := render_message(&entity, &RenderEnvironment{ window_id: 7, shift: true })!
	assert !view.close[0].suppress && view.close[0].meta.len == 0
	assert view.buttons[0].style or { panic('style missing') } == ButtonStyle.outlined
	view.click_button(1)!
	assert C.wn_event_count(int(EffectKind.emit_dismiss)) == 2
	view.drop()
	entity.drop()
	message.drop()
	mut no_close := (new_message('text', host.get(), 7)!).show_close_button(false).more_info_message('without URL')
	mut other := message_entity(no_close.clone(), host.clone(), 7)!
	mut minimal := render_message(&other, &RenderEnvironment{})!
	assert minimal.suffix_present && minimal.buttons.len == 0 && minimal.close.len == 0 && !minimal.modifiers_listener
	minimal.drop()
	other.drop()
	no_close.drop()
	host.drop()
	assert_all_released()
}

fn test_poll_notification_motion_and_hover_policy() {
	C.wn_reset()
	mut host := fixture_host()
	mut message := (new_message('fade', host.get(), 7)!).auto_dismiss(.error, host.get())!
	mut entity := message_entity(message.clone(), host.clone(), 7)!
	C.wn_set_status(1)
	poll_notification(&entity, false)!
	mut view := render_message(&entity, &RenderEnvironment{ window_id: 7 })!
	assert C.wn_event_count(int(EffectKind.request_animation_frame)) == 1 && view.opacity == 1
	C.wn_set_clock(2_000_000_000)
	mut expired := render_message(&entity, &RenderEnvironment{ window_id: 7 })!
	assert expired.opacity == 0 && C.wn_event_count(int(EffectKind.emit_dismiss)) == 1
	expired.drop()
	view.drop()
	entity.drop()
	message.drop()
	mut reduced := (new_message('reduced', host.get(), 7)!).auto_dismiss(.warning, host.get())!
	mut second := message_entity(reduced.clone(), host.clone(), 7)!
	poll_notification(&second, true)!
	assert C.wn_event_count(int(EffectKind.emit_dismiss)) == 2
	second.drop()
	reduced.drop()
	host.drop()
	assert_all_released()
}

fn test_prompt_dedup_timeout_and_response_consumption() {
	C.wn_reset()
	C.wn_set_timeout(200)
	mut host := fixture_host()
	mut owner := workspace(fixture_native('workspace'), host.clone(), 7)
	mut request := PromptRequest{ id: 4, level: .warning, lsp_name: 'server', message: 'message', native: [fixture_native('request')] }
	show_language_server_prompt(&owner, &request)!
	assert C.wn_last_duration() == 200_000_000
	before := C.wn_created_count()
	show_language_server_prompt(&owner, &request)!
	assert before == C.wn_created_count()
	mut choices := PromptRequest{
		id:       5
		level:    .critical
		lsp_name: 'server'
		message:  'choose'
		actions:  [
			PromptAction{ title: 'Yes' },
			PromptAction{ title: 'No' },
		]
		native:   [fixture_native('choice-request')]
	}
	show_language_server_prompt(&owner, &choices)!
	mut state := owner.get().state.snapshot()
	assert state.notifications.values.len == 2
	mut prompt_owner := state.notifications.values[1].view.entities[0].clone()
	mut response := select_option(&prompt_owner, 1)!
	assert C.wn_response_count() == 1 && C.wn_selected_index() == 1
	select_option(&prompt_owner, 0) or { assert err.msg() == 'Response already sent' }
	mut empty := render_prompt(&prompt_owner, &RenderEnvironment{})!
	assert empty.empty
	assert !response.poll()!
	C.wn_set_status(1)
	assert response.poll()!
	assert C.wn_event_count(int(EffectKind.emit_dismiss)) == 1
	response.drop()
	empty.drop()
	prompt_owner.drop()
	state.drop()
	choices.drop()
	request.drop()
	owner.drop()
	host.drop()
	assert_all_released()
}

fn test_prompt_render_markdown_button_and_failed_response() {
	C.wn_reset()
	mut host := fixture_host()
	mut prompt := new_language_prompt(PromptRequest{ id: 10, level: .warning, lsp_name: 'rust-analyzer', message: 'body', actions: [PromptAction{ title: 'Run' }] }, host.get(), 7)!
	mut entity := prompt_entity(prompt.clone(), host.clone(), 7)!
	mut environment := RenderEnvironment{ window_id: 7, viewport_height: 1000, shift: true, theme: ThemeInputs{ ui_font_family: 'UI', buffer_font_family: 'Code', ui_fallbacks: Fallbacks{}, buffer_fallbacks: Fallbacks{ present: true, values: ['Mono'] }, text: Hsla{ a: 1 }, editor_background: Hsla{ a: 0.8 }, accent: Hsla{ h: 0.2 }, base_style: TextStyle{ font_family: 'Old', fallbacks: Fallbacks{ present: true, values: ['Base'] }, native: [fixture_native('text-style')] } } }
	mut view := render_prompt(&entity, &environment)!
	assert view.max_height == 800 && view.icon == .warning && view.icon_color == .warning
	assert view.close[0].meta == ['Click to close'] && view.buttons.len == 1
	assert view.markdown_style.base.font_family == 'UI' && view.markdown_style.base.fallbacks.values == ['Base']
	assert view.markdown_style.inline_code.background or { panic('background absent') } == Hsla{ a: 0.4 }
	assert view.markdown_style.inline_code.fallbacks.values == ['Mono']
	view.copy()!
	assert last_text() == 'body'
	url := 'https://example.test'
	view.click_url(&url)!
	assert last_text() == 'https://example.test'
	view.modifiers_changed()!
	view.click_close()!
	assert C.wn_event_count(int(EffectKind.emit_suppress)) == 1
	mut response := select_option(&entity, 0)!
	C.wn_set_status(2)
	assert response.poll()!
	assert C.wn_event_count(int(EffectKind.emit_dismiss)) == 0
	assert last_text() == 'Stream already closed: debug'
	response.drop()
	view.drop()
	environment.drop()
	entity.drop()
	prompt.drop()
	host.drop()
	assert_all_released()
}

fn test_app_deferred_registry_window_filter_and_initial_notifications() {
	C.wn_reset()
	mut host := fixture_host()
	mut app := app_controller(host.clone())
	mut first := workspace(fixture_native('first'), host.clone(), 1)
	mut second := workspace(fixture_native('second'), host.clone(), 2)
	mut ignored := workspace(fixture_native('ignored'), host.clone(), 3)
	app.get().windows.replace(WindowList{
		values: [
			WindowWorkspaces{ is_multi_workspace: true, workspaces: [
				first.downgrade(),
				second.downgrade(),
			] },
			WindowWorkspaces{ workspaces: [ignored.downgrade()] },
		]
	})
	mut id := named('global')
	mut builder := arc.new(NotificationBuilder{ message: 'global' })
	show_app_notification(&app, id.clone(), builder.clone())!
	assert C.wn_schedule_count(3) == 1 && !first.get().has_notification(&id)
	mut operation := DeferredAppOperation{ app: app.clone(), id: id.clone(), builder: [builder.clone()] }
	operation.run()!
	operation.run()!
	assert first.get().has_notification(&id) && second.get().has_notification(&id) && !ignored.get().has_notification(&id)
	first.get().suppress_notification(&id)!
	mut next := workspace(fixture_native('new'), host.clone(), 4)
	show_initial_notifications(&next, app.get())!
	assert next.get().has_notification(&id)
	dismiss_app_notification(&app, &id)!
	assert C.wn_schedule_count(3) == 2 && second.get().has_notification(&id)
	mut removal := DeferredAppOperation{ kind: .dismiss, app: app.clone(), id: id.clone() }
	removal.run()!
	assert !second.get().has_notification(&id)
	mut registry := app.get().registry.snapshot()
	assert registry.app_notifications.len == 0
	registry.drop()
	removal.drop()
	operation.drop()
	builder.drop()
	id.drop()
	next.drop()
	ignored.drop()
	second.drop()
	first.drop()
	app.drop()
	host.drop()
	assert_all_released()
}

fn test_toast_timer_and_result_extension_ownership() {
	C.wn_reset()
	mut host := fixture_host()
	mut owner := workspace(fixture_native('workspace'), host.clone(), 7)
	mut id := named('toast')
	show_toast(&owner, Toast{ id: id.clone(), message: 'saved', autohide: true })!
	assert owner.get().has_notification(&id) && C.wn_last_duration() == 5_000_000_000
	owner.get().poll_toasts()!
	assert owner.get().has_notification(&id)
	C.wn_set_status(1)
	owner.get().poll_toasts()!
	assert !owner.get().has_notification(&id)
	mut result := NativeList{ values: notify_err(success(fixture_native('result')), &owner)! }
	assert result.values.len == 1 && result.values[0].resource().kind == 'result'
	result.drop()
	absent := notify_err(failure[int](ErrorInfo{ display: 'display', debug: 'DEBUG' }), &owner)!
	mut string_id := unique_type('String')
	assert absent.len == 0 && owner.get().has_notification(&string_id)
	string_id.drop()
	assert C.wn_event_count(int(EffectKind.log_error)) == 1
	mut weak := owner.downgrade()
	owner.drop()
	assert notify_workspace_async_err(failure[int](ErrorInfo{ display: 'lost', debug: 'LOST' }), weak.clone(), host.get())!.len == 0
	weak.drop()
	id.drop()
	host.drop()
	assert_all_released()
}

fn test_task_continuations_prompt_punctuation_and_success_owner() {
	C.wn_reset()
	mut host := fixture_host()
	title := 'Cannot continue'
	mut task := prompt_err(fixture_native('error'), &title, host.clone(), 7, ErrorDetailCallback{ invoke: fixture_no_detail })
	assert !task.poll()!
	C.wn_set_status(2)
	assert !task.poll()!
	assert last_text() == 'chain.'
	assert !task.poll()!
	C.wn_set_prompt_status(2)
	assert task.poll()! && task.completed && task.values.len == 0
	task.drop()
	mut newline := prompt_err(fixture_native('newline_error'), &title, host.clone(), 7, ErrorDetailCallback{ invoke: fixture_no_detail })
	assert !newline.poll()!
	assert last_text() == 'chain\n'
	assert newline.poll()!
	newline.drop()
	mut custom := prompt_err(fixture_native('error'), &title, host.clone(), 7, ErrorDetailCallback{ invoke: fixture_detail })
	assert !custom.poll()!
	assert last_text() == 'custom detail'
	assert custom.poll()!
	custom.drop()
	C.wn_set_fail_prompt(1)
	mut gone := prompt_err(fixture_native('error'), &title, host.clone(), 7, ErrorDetailCallback{ invoke: fixture_no_detail })
	assert gone.poll()!
	gone.drop()
	C.wn_set_status(1)
	mut success_task := prompt_err(fixture_native('success_value'), &title, host.clone(), 7, ErrorDetailCallback{ invoke: fixture_no_detail })
	assert success_task.poll()! && success_task.values.len == 1
	assert success_task.values[0].resource().kind == 'result'
	success_task.drop()
	host.drop()
	assert_all_released()
}

fn test_detached_schedulers_and_preview_shape() {
	C.wn_reset()
	mut host := fixture_host()
	mut owner := workspace(fixture_native('workspace'), host.clone(), 7)
	detach_and_notify_err(fixture_native('task'), owner.downgrade(), host.clone(), 7)!
	title := 'message'
	detach_and_prompt_err(fixture_native('task'), &title, host.clone(), 7, ErrorDetailCallback{ invoke: fixture_no_detail })!
	assert C.wn_schedule_count(2) == 2
	before := C.wn_created_count()
	mut examples := preview(&host, 7)!
	assert C.wn_created_count() - before == 40
	assert scope() == 'Notification' && description().contains('framed container')
	assert examples.groups.len == 3 && examples.groups[0].examples.len == 6 && examples.groups[1].examples.len == 3 && examples.groups[2].examples.len == 4
	mut error_model := examples.groups[0].examples[5].notification.get().model.snapshot()
	assert error_model.message[0].auto_hide.len == 1
	error_model.drop()
	for i in 0 .. 4 {
		mut model := examples.groups[2].examples[i].notification.get().model.snapshot()
		assert model.message[0].auto_hide.len == 0
		model.drop()
	}
	examples.drop()
	owner.drop()
	host.drop()
	assert_all_released()
}

fn test_missing_external_adapters_fail_explicitly() {
	mut host := backend(Backend{})
	host.get().clock() or { assert err.msg().contains('unavailable') }
	new_message('body', host.get(), 0) or { assert err.msg().contains('unavailable') }
	mut app := app_controller(host.clone())
	show_app_notification(&app, named('x'), arc.new(NotificationBuilder{ message: 'x' })) or { assert err.msg().contains('unavailable') }
	app.drop()
	host.drop()
}
