module acpconnection

__global (
	fixture_drops            [128]int
	fixture_cancels          [128]int
	fixture_polls            [128]int
	fixture_calls            map[Operation]int
	fixture_flags            map[Operation]bool
	fixture_next_task        int
	fixture_warnings         int
	fixture_metadata_calls   int
	fixture_metadata_version ProtocolVersion
	fixture_metadata_state   PatchState
	fixture_metadata_changed bool
)

struct FixturePayload implements Owned, Drop {
	number int
mut:
	released bool
}

@[markused]
fn (mut payload FixturePayload) drop() {
	if payload.released { return }
	payload.released = true
	fixture_drops[payload.number]++
}

fn fixture_reset() {
	fixture_drops = [128]int{}
	fixture_cancels = [128]int{}
	fixture_polls = [128]int{}
	fixture_calls = map[Operation]int{}
	fixture_flags = map[Operation]bool{}
	fixture_next_task = 10
	fixture_warnings = 0
	fixture_metadata_calls = 0
	fixture_metadata_changed = false
}

fn fixture_release(pointer voidptr) { fixture_drops[int(pointer)]++ }

fn fixture_resource(number int) NativeResource {
	return NativeResource{ context: voidptr(number), release: fixture_release }
}

fn fixture_cancel(resource &NativeResource) { fixture_cancels[int(resource.context)]++ }

fn fixture_poll(resource &NativeResource, _ TaskKind) !TaskPoll {
	number := int(resource.context)
	fixture_polls[number]++
	if fixture_polls[number] == 1 { return TaskPoll{} }
	return TaskPoll{ ready: [TaskResolution{ values: [TaskValue(Done{})] }] }
}

fn fixture_query(handle &SharedHandle, operation Operation, request &NativeRequest, _ &App) !NativeReply {
	_ = handle.context().borrow[FixturePayload]()!
	fixture_calls[operation] = (fixture_calls[operation] or { 0 }) + 1
	match operation {
		.agent_id { return NativeReply{ texts: [shared_text('fixture-agent'.clone())] } }
		.telemetry_id { return NativeReply{ texts: [shared_text('fixture-telemetry'.clone())] } }
		.agent_version { return NativeReply{ texts: [shared_text('v2'.clone())] } }
		.description_format, .config_description_format { return NativeReply{ format: .markdown } }
		.auth_status {
			return NativeReply{ receivers: [WatchReceiver{ kind: .auth_status, resource: fixture_resource(80) }] }
		}
		.terminal_auth_task {
			assert request.texts.len == 1
			return NativeReply{ tasks: [ready_resolution(.terminal, TaskResolution{ values: [TaskValue(build_terminal_auth_task('auth'.clone(), 'Sign in'.clone(), 'login'.clone(), []string{}, map[string]string{}))] })] }
		}
		.request_elicitations {
			return NativeReply{ entities: [Entity{ kind: .elicitation_store, resource: fixture_resource(81) }] }
		}
		.client_user_message_ids, .receipt_submissions, .retry, .truncate, .set_title,
		.model_selector, .telemetry, .session_modes, .session_config_options, .session_list {
			return NativeReply{ handles: [handle.clone()] }
		}
		.client_new_id { return NativeReply{ texts: [shared_text('custom-client-id'.clone())] } }
		.current_mode { return NativeReply{ texts: [shared_text('plan'.clone())] } }
		.all_modes {
			return NativeReply{
				modes: [
					SessionConfigSelectOption{ id: shared_text('plan'.clone()), name: shared_text('Plan'.clone()) },
					SessionConfigSelectOption{ id: shared_text('act'.clone()), name: shared_text('Act'.clone()) },
				]
			}
		}
		.config_options {
			return NativeReply{ config_options: [SessionConfigOption{ id: shared_text('mode'.clone()), json: JsonValue{ text: '{"value":"plan"}'.clone() } }] }
		}
		.config_watch {
			return NativeReply{ receivers: [WatchReceiver{ kind: .config_options, resource: fixture_resource(82) }] }
		}
		.list_watch {
			return NativeReply{ receivers: [WatchReceiver{ kind: .session_list, resource: fixture_resource(83) }] }
		}
		.model_watch {
			return NativeReply{ receivers: [WatchReceiver{ kind: .models, resource: fixture_resource(84) }] }
		}
		.favorite_model_ids {
			return NativeReply{ model_ids: [agent_model_id_from_string('model-a'.clone())] }
		}
		else { return NativeReply{ flag: fixture_flags[operation] or { false } } }
	}
}

fn fixture_task_kind(operation Operation) TaskKind {
	return match operation {
		.new_session, .load_session, .resume_session { TaskKind.thread }
		.prompt, .client_prompt, .retry_run { TaskKind.prompt }
		.receipt_submit, .receipt_retry { TaskKind.receipt }
		.thread_data { TaskKind.json }
		.set_config_option { TaskKind.config_options }
		.list_sessions { TaskKind.session_list }
		.list_models { TaskKind.model_list }
		.selected_model { TaskKind.model }
		else { TaskKind.unit }
	}
}

fn fixture_task(handle SharedHandle, operation Operation, request NativeRequest, _ &App) !Task {
	defer { drop_owned(request) }
	_ = handle.context().borrow[FixturePayload]()!
	fixture_calls[operation] = (fixture_calls[operation] or { 0 }) + 1
	if operation == .prompt {
		assert request.prompts.len == 1
	}
	if operation == .client_prompt {
		assert request.client_ids.len == 1 && request.prompts.len == 1
	}
	if operation == .set_config_option {
		assert request.texts.len == 1 && request.json.len == 1
	}
	if operation == .receipt_submit {
		assert request.content.len == 1 && request.thread_context == voidptr(99)
	}
	number := fixture_next_task
	fixture_next_task++
	return pending_task(fixture_task_kind(operation), fixture_resource(number), [handle], fixture_poll, fixture_cancel)
}

fn fixture_notify(handle &SharedHandle, operation Operation, request &NativeRequest, _ &App) ! {
	_ = handle.context().borrow[FixturePayload]()!
	fixture_calls[operation] = (fixture_calls[operation] or { 0 }) + 1
	if operation == .validate_prompt_content && request.content.len > 1 {
		return error('fixture preflight rejection')
	}
	if operation == .cancel {
		assert request.texts.len == 1
	}
	if operation == .toggle_favorite_model {
		assert request.model_ids.len == 1 && request.flag
	}
}

fn fixture_hooks(overrides []Operation) AgentHooks {
	mut table := map[Operation]bool{}
	for operation in overrides { table[operation] = true }
	return AgentHooks{ overrides: table, auth_methods_installed: true, auth_methods: [AuthMethod{ id: shared_text('terminal'.clone()), name: shared_text('Terminal'.clone()) }], query: fixture_query, task: fixture_task, notify: fixture_notify }
}

fn fixture_assert_error(mut task Task, expected string) {
	assert task.poll() or { panic(err) }
	result := task.take_result() or { panic(err) }
	message := result.error_message() or { panic('missing error') }
	assert *message == expected
	drop_owned(result)
	task.drop()
}

fn fixture_done(mut task Task) {
	assert !task.poll() or { panic(err) }
	assert task.poll() or { panic(err) }
	result := task.take_result() or { panic(err) }
	assert result.succeeded()
	drop_owned(result)
	task.drop()
}

fn fixture_prompt() PromptRequest {
	return PromptRequest{ session_id: shared_text('session'.clone()), content: [ContentBlock{ json: JsonValue{ text: '{"text":"hi"}'.clone() } }] }
}

fn test_identifiers_uuid_shared_values_and_explicit_borrows() {
	fixture_reset()
	id := new_client_user_message_id()
	text := id.value.as_str()
	assert text.len == 36 && (*text)[14] == `4` && (*text)[19] in [`8`, `9`, `a`, `b`]
	message := id.message_id()
	assert message.equals(&id.value)
	assert id.value.strong_count() == 1
	copied := id.clone()
	assert id.value.strong_count() == 2
	drop_owned(copied)
	assert id.value.strong_count() == 1
	model := agent_model_id_from_shared(message)
	copy := model.clone()
	assert *model.as_ref() == *copy.as_str()
	source := 'external'
	from_ref := agent_model_id_from_str(&source)
	from_string := agent_model_id_from_string(source.clone())
	assert from_ref.equals(&from_string)
	moved := new_agent_model_id(from_string)
	assert moved.str() == 'external'
	drop_owned(moved)
	drop_owned(from_ref)
	drop_owned(copy)
	drop_owned(model)
	drop_owned(id)
}

fn test_terminal_auth_preserves_arguments_and_defaults() {
	terminal := build_terminal_auth_task('id'.clone(), 'Sign in'.clone(), '/bin/agent'.clone(), [
		'login'.clone(),
		'--interactive'.clone(),
	], {
		'TOKEN': 'secret'.clone()
	})
	assert terminal.id == 'id'
	assert terminal.label == 'Sign in' && terminal.full_label == 'Sign in' && terminal.command_label == 'Sign in'
	assert terminal.command == ['/bin/agent'] && terminal.args == ['login', '--interactive']
	assert terminal.env['TOKEN'] == 'secret'
	assert terminal.use_new_terminal && terminal.allow_concurrent_runs && terminal.hide == .always
	assert terminal.defaults.use_imported_defaults
	drop_owned(terminal)
}

fn test_connection_default_flags_optional_capabilities_and_noop_notifications() {
	fixture_reset()
	connection := new_agent_connection(FixturePayload{ number: 1 }, fixture_hooks([]Operation{}))
	app := App{}
	session := shared_text('s'.clone())
	assert !connection.supports_load_session() && !connection.supports_resume_session()
	assert !connection.supports_session_history() && !connection.supports_close_session()
	assert !connection.should_close_sessions_on_release() && !connection.announces_subagents()
	assert connection.answers_permission_requests_on_cancel()
	assert !connection.supports_session_additional_directories() && !connection.supports_logout()
	assert connection.description_format() == .plain_text
	assert connection.auth_methods().len == 1
	versions := connection.agent_version()
	assert versions.len == 0
	drop_owned(versions)
	status := connection.auth_status()
	assert status.len == 0
	drop_owned(status)
	terminal := connection.terminal_auth_task(&session, &app)
	assert terminal.len == 0
	drop_owned(terminal)
	mut ids := connection.client_user_message_ids(&app)
	assert ids.len == 0
	fixture_release_ids(mut ids)
	mut receipts := connection.receipt_submissions(&session, &app)
	assert receipts.len == 0
	fixture_release_receipts(mut receipts)
	mut retries := connection.retry(&session, &app)
	assert retries.len == 0
	fixture_release_retries(mut retries)
	mut truncates := connection.truncate(&session, &app)
	assert truncates.len == 0
	fixture_release_truncates(mut truncates)
	mut titles := connection.set_title(&session, &app)
	assert titles.len == 0
	fixture_release_titles(mut titles)
	mut models := connection.model_selector(&session)
	assert models.len == 0
	fixture_release_models(mut models)
	mut telemetry := connection.telemetry()
	assert telemetry.len == 0
	fixture_release_telemetry(mut telemetry)
	mut modes := connection.session_modes(&session, &app)
	assert modes.len == 0
	fixture_release_modes(mut modes)
	mut configs := connection.session_config_options(&session, &app)
	assert configs.len == 0
	fixture_release_configs(mut configs)
	mut lists := connection.session_list(&app)
	assert lists.len == 0
	fixture_release_lists(mut lists)
	elicitations := connection.request_elicitations()
	assert elicitations.len == 0
	drop_owned(elicitations)
	connection.shutdown()
	connection.refresh_auth_status(&app)
	content := []ContentBlock{}
	connection.validate_prompt_content(&content) or { panic(err) }
	drop_owned(content)
	assert fixture_calls.len == 0
	drop_owned(session)
	drop_owned(connection)
	assert fixture_drops[1] == 1
}

fn test_unsupported_tasks_consume_inputs_without_starting_transport() {
	fixture_reset()
	connection := new_agent_connection(FixturePayload{ number: 1 }, fixture_hooks([]Operation{}))
	app := App{}
	session := shared_text('s'.clone())
	mut load := connection.clone().load_session(session.clone(), Entity{ resource: fixture_resource(2) }, PathList{ paths: ['/cwd'.clone()] }, [shared_text('title'.clone())], &app)
	fixture_assert_error(mut load, 'Loading sessions is not supported')
	assert fixture_drops[2] == 1
	assert connection.strong_count() == 1
	mut resume := connection.clone().resume_session(session.clone(), Entity{ resource: fixture_resource(3) }, PathList{}, []SharedText{}, &app)
	fixture_assert_error(mut resume, 'Resuming sessions is not supported')
	assert fixture_drops[3] == 1 && connection.strong_count() == 1
	mut close := connection.clone().close_session(&session, &app)
	fixture_assert_error(mut close, 'Closing sessions is not supported')
	mut logout := connection.logout(&app)
	fixture_assert_error(mut logout, 'Logout is not supported')
	mut prompt := connection.prompt(fixture_prompt(), &app)
	fixture_assert_error(mut prompt, 'This agent does not support completion-based prompts')
	mut tool := connection.cancel_tool_call(&session, &session, &app)
	fixture_assert_error(mut tool, 'Cancelling tool calls is not supported')
	mut terminal := connection.cancel_terminal(&session, &session, &app)
	fixture_assert_error(mut terminal, 'Cancelling terminals is not supported')
	assert fixture_calls.len == 0
	assert session.strong_count() == 1
	drop_owned(connection)
	drop_owned(session)
	assert fixture_drops[1] == 1
}

fn test_override_composition_short_circuit_and_preflight_are_local() {
	fixture_reset()
	fixture_flags[.supports_load_session] = true
	fixture_flags[.supports_resume_session] = true
	fixture_flags[.supports_close_session] = true
	connection := new_agent_connection(FixturePayload{ number: 1 }, fixture_hooks([
		Operation.supports_load_session,
		.supports_resume_session,
		.supports_close_session,
		.description_format,
		.agent_version,
		.shutdown,
		.refresh_auth_status,
		.validate_prompt_content,
	]))
	app := App{}
	assert connection.supports_session_history()
	assert fixture_calls[.supports_load_session] == 1
	assert (fixture_calls[.supports_resume_session] or { 0 }) == 0
	assert connection.should_close_sessions_on_release()
	assert fixture_calls[.supports_close_session] == 1
	assert connection.description_format() == .markdown
	versions := connection.agent_version()
	assert *versions[0].as_str() == 'v2'
	drop_owned(versions)
	agent_id := connection.agent_id()
	assert *agent_id.as_str() == 'fixture-agent'
	drop_owned(agent_id)
	telemetry_id := connection.telemetry_id()
	assert *telemetry_id.as_str() == 'fixture-telemetry'
	drop_owned(telemetry_id)
	connection.shutdown()
	connection.refresh_auth_status(&app)
	content := [ContentBlock{ json: JsonValue{ text: '1'.clone() } },
		ContentBlock{ json: JsonValue{ text: '2'.clone() } }]
	mut rejected := false
	connection.validate_prompt_content(&content) or {
		assert err.msg() == 'fixture preflight rejection'
		rejected = true
	}
	assert rejected && (fixture_calls[.prompt] or { 0 }) == 0
	assert content[0].json.text == '1'
	drop_owned(content)
	assert fixture_calls[.shutdown] == 1 && fixture_calls[.refresh_auth_status] == 1
	drop_owned(connection)
	assert fixture_drops[1] == 1
}

fn test_pending_task_completion_cancellation_and_weak_release() {
	fixture_reset()
	connection := new_agent_connection(FixturePayload{ number: 1 }, fixture_hooks([]Operation{}))
	weak := connection.downgrade()
	app := App{}
	mut task := connection.authenticate(shared_text('terminal'.clone()), &app)
	assert connection.strong_count() == 2
	assert task.expected == .unit
	drop_owned(connection)
	assert fixture_drops[1] == 0
	fixture_done(mut task)
	assert fixture_drops[10] == 1 && fixture_cancels[10] == 0
	assert fixture_drops[1] == 1
	if owner := weak.upgrade() {
		drop_owned(owner)
		assert false
	}
	drop_owned(weak)
	second := new_agent_connection(FixturePayload{ number: 2 }, fixture_hooks([]Operation{}))
	mut cancelled := second.authenticate(shared_text('terminal'.clone()), &app)
	drop_owned(second)
	cancelled.drop()
	cancelled.drop()
	assert fixture_cancels[11] == 1 && fixture_drops[11] == 1 && fixture_drops[2] == 1
}

fn test_all_capability_handles_watchers_and_entities_release_once() {
	fixture_reset()
	connection := new_agent_connection(FixturePayload{ number: 1 }, fixture_hooks([
		Operation.client_user_message_ids,
		.receipt_submissions,
		.retry,
		.truncate,
		.set_title,
		.model_selector,
		.telemetry,
		.session_modes,
		.session_config_options,
		.session_list,
		.auth_status,
		.request_elicitations,
		.terminal_auth_task,
		.config_watch,
		.list_watch,
		.model_watch,
	]))
	app := App{}
	session := shared_text('s'.clone())
	mut ids := connection.client_user_message_ids(&app)
	mut receipts := connection.receipt_submissions(&session, &app)
	mut retries := connection.retry(&session, &app)
	mut truncates := connection.truncate(&session, &app)
	mut titles := connection.set_title(&session, &app)
	mut models := connection.model_selector(&session)
	mut telemetry := connection.telemetry()
	mut modes := connection.session_modes(&session, &app)
	mut configs := connection.session_config_options(&session, &app)
	mut lists := connection.session_list(&app)
	assert connection.strong_count() == 11
	receivers := connection.auth_status()
	assert receivers.len == 1
	drop_owned(receivers)
	elicitation := connection.request_elicitations()
	assert elicitation[0].kind == .elicitation_store
	drop_owned(elicitation)
	terminal := connection.terminal_auth_task(&session, &app)
	assert terminal.len == 1
	drop_owned(terminal)
	config_watch := configs[0].watch(&app)
	drop_owned(config_watch)
	list_watch := lists[0].watch(&app)
	drop_owned(list_watch)
	model_watch := models[0].watch(&app)
	drop_owned(model_watch)
	for i in 80 .. 85 {
		assert fixture_drops[i] == 1
	}
	fixture_release_ids(mut ids)
	fixture_release_receipts(mut receipts)
	fixture_release_retries(mut retries)
	fixture_release_truncates(mut truncates)
	fixture_release_titles(mut titles)
	fixture_release_models(mut models)
	fixture_release_telemetry(mut telemetry)
	fixture_release_modes(mut modes)
	fixture_release_configs(mut configs)
	fixture_release_lists(mut lists)
	assert connection.strong_count() == 1
	drop_owned(session)
	drop_owned(connection)
	assert fixture_drops[1] == 1
}

fn test_required_capability_methods_forward_owned_requests_and_result_kinds() {
	fixture_reset()
	app := App{}
	context := ThreadContext{ app: app, thread_context: voidptr(99) }
	session := shared_text('s'.clone())
	connection := new_agent_connection(FixturePayload{ number: 1 }, fixture_hooks([
		Operation.prompt,
		.new_session,
		.load_session,
		.resume_session,
		.close_session,
		.logout,
		.cancel_tool_call,
		.cancel_terminal,
	]))
	mut created := connection.clone().new_session(Entity{ resource: fixture_resource(70) }, PathList{}, &app)
	assert created.expected == .thread
	fixture_done(mut created)
	assert fixture_drops[70] == 1
	mut prompt := connection.prompt(fixture_prompt(), &app)
	assert prompt.expected == .prompt
	fixture_done(mut prompt)
	connection.cancel(&session, &app) or { panic(err) }
	assert fixture_calls[.cancel] == 1
	truncate := new_agent_session_truncate(FixturePayload{ number: 2 }, fixture_hooks([]Operation{}))
	mut truncate_task := truncate.run(new_client_user_message_id(), &app)
	fixture_done(mut truncate_task)
	drop_owned(truncate)
	ids := new_agent_session_client_user_message_ids(FixturePayload{ number: 3 }, fixture_hooks([]Operation{}))
	generated := ids.new_id()
	assert generated.value.as_str().len == 36
	drop_owned(generated)
	mut id_prompt := ids.prompt(new_client_user_message_id(), fixture_prompt(), &app)
	fixture_done(mut id_prompt)
	drop_owned(ids)
	receipt := new_receipt_session_submissions(FixturePayload{ number: 4 }, fixture_hooks([Operation.receipt_retry]))
	mut submission := receipt.submit([ContentBlock{ json: JsonValue{ text: '{}'.clone() } }], &context)
	assert submission.task.expected == .receipt
	fixture_done(mut submission.task)
	mut receipt_retry := receipt.retry(&context)
	fixture_done(mut receipt_retry.task)
	drop_owned(receipt)
	retry := new_agent_session_retry(FixturePayload{ number: 5 }, fixture_hooks([]Operation{}))
	mut retry_task := retry.run(&app)
	fixture_done(mut retry_task)
	drop_owned(retry)
	title := new_agent_session_set_title(FixturePayload{ number: 6 }, fixture_hooks([]Operation{}))
	mut title_task := title.run(shared_text('renamed'.clone()), &app)
	fixture_done(mut title_task)
	drop_owned(title)
	telemetry := new_agent_telemetry(FixturePayload{ number: 7 }, fixture_hooks([]Operation{}))
	mut telemetry_task := telemetry.thread_data(&session, &app)
	assert telemetry_task.expected == .json
	fixture_done(mut telemetry_task)
	drop_owned(telemetry)
	modes := new_agent_session_modes(FixturePayload{ number: 8 }, fixture_hooks([]Operation{}))
	current := modes.current_mode()
	assert *current.as_str() == 'plan'
	drop_owned(current)
	all_modes := modes.all_modes()
	assert all_modes.len == 2 && *all_modes[0].id.as_str() == 'plan' && *all_modes[1].id.as_str() == 'act'
	drop_owned(all_modes)
	mut mode_task := modes.set_mode(shared_text('act'.clone()), &app)
	fixture_done(mut mode_task)
	drop_owned(modes)
	config := new_agent_session_config_options(FixturePayload{ number: 9 }, fixture_hooks([]Operation{}))
	options := config.config_options()
	assert options.len == 1
	drop_owned(options)
	mut config_task := config.set_config_option(shared_text('mode'.clone()), JsonValue{ text: '"act"'.clone() }, &app)
	assert config_task.expected == .config_options
	fixture_done(mut config_task)
	drop_owned(config)
	drop_owned(session)
	drop_owned(connection)
	for i in 1 .. 10 {
		assert fixture_drops[i] == 1
	}
	for i in 10 .. fixture_next_task {
		assert fixture_drops[i] == 1 && fixture_cancels[i] == 0
	}
}

fn test_connection_and_list_downcasts_preserve_native_owner_and_type() {
	fixture_reset()
	connection := new_agent_connection(FixturePayload{ number: 1 }, fixture_hooks([]Operation{}))
	weak := connection.downgrade()
	typed := connection_downcast[FixturePayload](connection) or { panic('correct downcast failed') }
	assert typed.get().number == 1 && typed.strong_count() == 1
	drop_owned(typed)
	assert fixture_drops[1] == 1
	if upgraded := weak.upgrade() {
		drop_owned(upgraded)
		assert false
	}
	drop_owned(weak)
	wrong := new_agent_connection(FixturePayload{ number: 2 }, fixture_hooks([]Operation{}))
	if bad := connection_downcast[int](wrong) {
		drop_owned(bad)
		assert false
	}
	assert fixture_drops[2] == 1
	list := new_agent_session_list(FixturePayload{ number: 3 }, fixture_hooks([]Operation{}))
	list_owner := session_list_downcast[FixturePayload](list) or { panic('list downcast failed') }
	assert list_owner.get().number == 3
	drop_owned(list_owner)
	assert fixture_drops[3] == 1
}

fn fixture_parse_timestamp(value &string) !Timestamp {
	return match *value {
		'2026-12-04T01:02:03+01:00', '2026-12-04T00:02:03Z' {
			Timestamp{ seconds: 1796342523, nanoseconds: 0 }
		}
		'2026-12-04T00:02:03.123456789Z' {
			Timestamp{ seconds: 1796342523, nanoseconds: 123456789 }
		}
		else { return error('invalid RFC3339') }
	}
}

fn fixture_metadata(version ProtocolVersion, patch &MetadataPatch, mut _ []Metadata) !bool {
	fixture_metadata_calls++
	fixture_metadata_version = version
	fixture_metadata_state = patch.state
	return fixture_metadata_changed
}

fn fixture_warn(value &string) {
	assert *value == 'Ignoring invalid session information timestamp'
	fixture_warnings++
}

fn fixture_update_adapters() SessionUpdateAdapters {
	return SessionUpdateAdapters{ parse_rfc3339: fixture_parse_timestamp, apply_metadata: fixture_metadata, warn: fixture_warn }
}

fn fixture_patch(value string) TextPatch { return TextPatch{ state: .value, values: [value] } }

fn test_session_updates_distinguish_missing_null_equal_invalid_and_wire_provenance() {
	fixture_reset()
	adapters := fixture_update_adapters()
	mut info := new_agent_session_info(shared_text('session'.clone()))
	first := session_info_update_from_v1(SessionInfoUpdateV1{ title: fixture_patch('Title'.clone()), updated_at: fixture_patch('2026-12-04T01:02:03+01:00'.clone()) })
	assert first.has_title()
	assert info.apply_update(first, &adapters) or { panic(err) }
	assert *info.title[0].as_str() == 'Title' && info.updated_at.value.seconds == 1796342523
	assert fixture_metadata_calls == 1 && fixture_metadata_version == .v1 && fixture_metadata_state == .undefined
	equal := session_info_update_from_v2(SessionInfoUpdateV2{ title: fixture_patch('Title'.clone()), updated_at: fixture_patch('2026-12-04T00:02:03Z'.clone()) })
	assert !info.apply_update(equal, &adapters) or { panic(err) }
	assert fixture_metadata_calls == 2 && fixture_metadata_version == .v2
	invalid := session_info_update_from_v2(SessionInfoUpdateV2{ updated_at: fixture_patch('not a timestamp'.clone()) })
	assert !invalid.has_title()
	assert !info.apply_update(invalid, &adapters) or { panic(err) }
	assert fixture_warnings == 1 && info.updated_at.value.seconds == 1796342523
	assert fixture_metadata_calls == 3
	fixture_metadata_changed = true
	metadata_only := session_info_update_from_v1(SessionInfoUpdateV1{ meta: [Metadata{}] })
	assert info.apply_update(metadata_only, &adapters) or { panic(err) }
	assert fixture_metadata_state == .value
	fixture_metadata_changed = false
	cleared := session_info_update_from_v2(SessionInfoUpdateV2{ title: TextPatch{ state: .null }, updated_at: TextPatch{ state: .null }, meta: MetadataPatch{ state: .null } })
	assert info.apply_update(cleared, &adapters) or { panic(err) }
	assert info.title.len == 0 && !info.updated_at.present
	assert fixture_metadata_state == .null && fixture_metadata_version == .v2
	assert *info.session_id.as_str() == 'session' && info.work_dirs.len == 0 && !info.created_at.present
	assert fixture_metadata_calls == 5
	drop_owned(info)
	response := new_agent_session_list_response([new_agent_session_info(shared_text('one'.clone()))])
	assert response.sessions.len == 1 && response.next_cursor.len == 0 && response.meta.len == 0
	drop_owned(response)
}

fn fixture_protocol_error(kind ErrorKind, message string, code int) AgentError {
	return AgentError{
		frames: [
			ErrorFrame{ kind: .other_context, message: 'transport context'.clone() },
			ErrorFrame{ kind: kind, code: code, message: message, data: [JsonValue{ text: '{"n":9007199254740993}'.clone() }] },
		]
		codes:  ProtocolErrorCodes{ auth_required: -42, auth_required_display: 'SDK auth'.clone() }
	}
}

fn test_protocol_errors_borrow_payload_keep_context_and_obey_sdk_precedence() {
	for kind in [ErrorKind.legacy_protocol, .v1_protocol, .v2_protocol] {
		err := fixture_protocol_error(kind, 'SDK auth'.clone(), -42)
		view := protocol_error_from_error(&err) or { panic('protocol error missing') }
		assert view.is_auth_required() && *view.message == 'SDK auth'
		data := view.data or { panic('data missing') }
		assert data.text == '{"n":9007199254740993}'
		assert err.frames[0].message == 'transport context' && err.frames[1].data[0].text == data.text
		auth := auth_required_from_error(&err) or { panic('auth missing') }
		assert auth.description.len == 0 && auth.str() == 'Authentication required'
		drop_owned(auth)
		drop_owned(err)
	}
	mixed := AgentError{
		frames: [
			ErrorFrame{ kind: .v2_protocol, code: 2, message: 'v2'.clone() },
			ErrorFrame{ kind: .v1_protocol, code: 1, message: 'v1'.clone() },
			ErrorFrame{ kind: .legacy_protocol, code: 0, message: 'legacy'.clone() },
		]
	}
	chosen := protocol_error_from_error(&mixed) or { panic('mixed missing') }
	assert chosen.code == 0 && *chosen.message == 'legacy'
	drop_owned(mixed)
	ordinary := message_error('ordinary'.clone())
	if info := protocol_error_from_error(&ordinary) {
		assert info.code == 123456
		assert false
	}
	drop_owned(ordinary)
}

fn test_auth_required_prefers_direct_error_and_custom_description() {
	direct := AgentError{
		frames: [
			ErrorFrame{ kind: .v2_protocol, code: -42, message: 'other'.clone() },
			ErrorFrame{ kind: .auth_required, description: ['reconnect'.clone()] },
		]
		codes:  ProtocolErrorCodes{ auth_required: -42, auth_required_display: 'SDK auth'.clone() }
	}
	auth := auth_required_from_error(&direct) or { panic('direct missing') }
	assert auth.description == ['reconnect']
	drop_owned(auth)
	assert direct.frames[1].description == ['reconnect']
	drop_owned(direct)
	custom := fixture_protocol_error(.v2_protocol, 'Log in to continue'.clone(), -42)
	custom_auth := auth_required_from_error(&custom) or { panic('custom missing') }
	assert custom_auth.description == ['Log in to continue']
	drop_owned(custom_auth)
	drop_owned(custom)
	not_auth := fixture_protocol_error(.v2_protocol, 'failure'.clone(), -1)
	if auth_value := auth_required_from_error(&not_auth) {
		drop_owned(auth_value)
		assert false
	}
	drop_owned(not_auth)
	initial := new_auth_required()
	described := with_auth_description(initial, 'first'.clone())
	replaced := with_auth_description(described, 'second'.clone())
	assert replaced.description == ['second'] && replaced.str() == 'Authentication required'
	drop_owned(replaced)
}

fn test_model_lists_empty_group_and_selector_defaults_and_overrides() {
	fixture_reset()
	flat := AgentModelList{}
	assert flat.is_empty()
	drop_owned(flat)
	grouped_empty := AgentModelList{ kind: .grouped }
	assert grouped_empty.is_empty()
	drop_owned(grouped_empty)
	group := AgentModelList{ kind: .grouped, groups: [AgentModelGroup{ name: AgentModelGroupName{ value: shared_text('empty group'.clone()) } }] }
	assert !group.is_empty()
	drop_owned(group)
	app := App{}
	defaults := new_agent_model_selector(FixturePayload{ number: 1 }, fixture_hooks([]Operation{}))
	assert !defaults.should_render_footer()
	favorites := defaults.favorite_model_ids(&app)
	assert favorites.values.len == 0
	drop_owned(favorites)
	watchers := defaults.watch(&app)
	assert watchers.len == 0
	drop_owned(watchers)
	defaults.mark_thread_only(&app)
	defaults.toggle_favorite_model(agent_model_id_from_string('model'.clone()), true, &app)
	assert fixture_calls.len == 0
	drop_owned(defaults)
	selector := new_agent_model_selector(FixturePayload{ number: 2 }, fixture_hooks([
		Operation.favorite_model_ids,
		.toggle_favorite_model,
		.mark_thread_only,
		.should_render_footer,
	]))
	fixture_flags[.should_render_footer] = true
	assert selector.should_render_footer()
	selected := agent_model_id_from_string('model-a'.clone())
	favorite_set := selector.favorite_model_ids(&app)
	assert favorite_set.contains(&selected)
	drop_owned(favorite_set)
	selector.toggle_favorite_model(selected, true, &app)
	selector.mark_thread_only(&app)
	mut list_task := selector.list_models(&app)
	assert list_task.expected == .model_list
	fixture_done(mut list_task)
	mut select_task := selector.select_model(agent_model_id_from_string('model-b'.clone()), &app)
	fixture_done(mut select_task)
	mut selected_task := selector.selected_model(&app)
	assert selected_task.expected == .model
	fixture_done(mut selected_task)
	drop_owned(selector)
	assert fixture_drops[1] == 1 && fixture_drops[2] == 1
}

fn test_list_config_and_receipt_defaults_and_required_list_dispatch() {
	fixture_reset()
	app := App{}
	session := shared_text('s'.clone())
	list := new_agent_session_list(FixturePayload{ number: 1 }, fixture_hooks([]Operation{}))
	assert !list.supports_delete()
	mut delete := list.delete_session(&session, &app)
	fixture_assert_error(mut delete, 'delete_session not supported')
	mut delete_all := list.delete_sessions(&app)
	fixture_assert_error(mut delete_all, 'delete_sessions not supported')
	list.notify_refresh()
	watch := list.watch(&app)
	assert watch.len == 0
	drop_owned(watch)
	mut listed := list.list_sessions(AgentSessionListRequest{ cwd: ['/cwd'.clone()], cursor: ['next'.clone()] }, &app)
	assert listed.expected == .session_list
	fixture_done(mut listed)
	drop_owned(list)
	config := new_agent_session_config_options(FixturePayload{ number: 2 }, fixture_hooks([]Operation{}))
	assert config.description_format() == .plain_text && !config.is_read_only()
	config_watch := config.watch(&app)
	assert config_watch.len == 0
	drop_owned(config_watch)
	drop_owned(config)
	receipt := new_receipt_session_submissions(FixturePayload{ number: 3 }, fixture_hooks([]Operation{}))
	assert !receipt.supports_retry()
	mut retried := receipt.retry(&ThreadContext{})
	fixture_assert_error(mut retried.task, 'Receipt-driven retry is not supported')
	drop_owned(receipt)
	drop_owned(session)
	for i in 1 .. 4 {
		assert fixture_drops[i] == 1
	}
}

fn fixture_permission(id string, name string, kind PermissionOptionKind) PermissionOption {
	return PermissionOption{ option_id: shared_text(id), name: shared_text(name), kind: kind }
}

fn fixture_choice(patterns []string) PermissionOptionChoice {
	return PermissionOptionChoice{ allow: fixture_permission('allow'.clone(), 'Allow'.clone(), .allow_always), deny: fixture_permission('deny'.clone(), 'Deny'.clone(), .reject_once), sub_patterns: patterns }
}

fn test_permission_flat_lookup_and_kind_selection_borrow_the_first_option() {
	options := PermissionOptions{
		options: [
			fixture_permission('same'.clone(), 'first'.clone(), .allow_once),
			fixture_permission('same'.clone(), 'second'.clone(), .reject_once),
			fixture_permission('deny'.clone(), 'third'.clone(), .reject_once),
		]
	}
	id := shared_text('same'.clone())
	first := options.option_for_id(&id) or { panic('id missing') }
	assert *first.name.as_str() == 'first'
	denied := options.first_option_of_kind(.reject_once) or { panic('kind missing') }
	assert *denied.name.as_str() == 'second'
	allow_id := options.allow_once_option_id() or { panic('allow missing') }
	assert *allow_id.as_str() == 'same' && options.options[0].option_id.strong_count() == 2
	drop_owned(allow_id)
	deny_id := options.deny_once_option_id() or { panic('deny missing') }
	assert *deny_id.as_str() == 'same'
	drop_owned(deny_id)
	missing := shared_text('missing'.clone())
	if value := options.option_for_id(&missing) {
		assert value.kind == .other
		assert false
	}
	assert !options.is_empty()
	drop_owned(missing)
	drop_owned(id)
	drop_owned(options)
	empty := PermissionOptions{}
	assert empty.is_empty()
	if value := empty.allow_once_option_id() {
		drop_owned(value)
		assert false
	}
	if value := empty.deny_once_option_id() {
		drop_owned(value)
		assert false
	}
	drop_owned(empty)
}

fn test_permission_choices_preserve_subpatterns_and_allow_first_lookup() {
	choice := fixture_choice(['one'.clone(), 'two'.clone()])
	label := choice.label()
	assert *label.as_str() == 'Allow'
	drop_owned(label)
	allowed := choice.build_outcome(true)
	denied := choice.build_outcome(false)
	assert *allowed.option_id.as_str() == 'allow' && allowed.kind == .allow_always
	assert *denied.option_id.as_str() == 'deny' && denied.kind == .reject_once
	assert allowed.terminal[0].patterns == ['one', 'two'] && denied.terminal[0].patterns == [
		'one',
		'two',
	]
	drop_owned(allowed)
	drop_owned(denied)
	drop_owned(choice)
	empty_choice := fixture_choice([]string{})
	empty_outcome := empty_choice.build_outcome(true)
	assert empty_outcome.terminal.len == 0
	drop_owned(empty_outcome)
	drop_owned(empty_choice)
	duplicate := PermissionOptions{ kind: .dropdown, choices: [PermissionOptionChoice{ allow: fixture_permission('same'.clone(), 'allow-first'.clone(), .allow_once), deny: fixture_permission('same'.clone(), 'deny-second'.clone(), .allow_once) }] }
	id := shared_text('same'.clone())
	by_id := duplicate.option_for_id(&id) or { panic('id missing') }
	by_kind := duplicate.first_option_of_kind(.allow_once) or { panic('kind missing') }
	assert *by_id.name.as_str() == 'allow-first' && *by_kind.name.as_str() == 'allow-first'
	assert !duplicate.is_empty()
	drop_owned(id)
	drop_owned(duplicate)
}

fn test_checked_permission_patterns_use_source_order_and_first_choice() {
	options := PermissionOptions{
		kind:      .dropdown_with_patterns
		choices:   [
			fixture_choice([]string{}),
			PermissionOptionChoice{ allow: fixture_permission('ignored'.clone(), 'ignored'.clone(), .allow_once), deny: fixture_permission('ignored-deny'.clone(), 'ignored'.clone(), .reject_always) },
		]
		patterns:  [PermissionPattern{ pattern: 'zero'.clone() },
			PermissionPattern{ pattern: 'one'.clone() }, PermissionPattern{ pattern: 'two'.clone() }]
		tool_name: 'terminal'.clone()
	}
	selected := options.build_outcome_for_checked_patterns([u64(2), 0, 2, 99], true) or { panic('patterns missing') }
	assert *selected.option_id.as_str() == 'allow' && selected.kind == .allow_always
	assert selected.terminal[0].patterns == ['zero', 'two']
	drop_owned(selected)
	denied := options.build_outcome_for_checked_patterns([u64(1)], false) or { panic('deny missing') }
	assert *denied.option_id.as_str() == 'deny' && denied.terminal[0].patterns == ['one']
	drop_owned(denied)
	if empty := options.build_outcome_for_checked_patterns([]u64{}, true) {
		drop_owned(empty)
		assert false
	}
	if out_of_range := options.build_outcome_for_checked_patterns([u64(99)], true) {
		drop_owned(out_of_range)
		assert false
	}
	drop_owned(options)
	no_choices := PermissionOptions{ kind: .dropdown_with_patterns, patterns: [PermissionPattern{ pattern: 'value'.clone() }] }
	assert no_choices.is_empty()
	if missing := no_choices.build_outcome_for_checked_patterns([u64(0)], true) {
		drop_owned(missing)
		assert false
	}
	drop_owned(no_choices)
}

fn fixture_release_ids(mut values []AgentSessionClientUserMessageIds) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}

fn fixture_release_receipts(mut values []ReceiptSessionSubmissions) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}

fn fixture_release_retries(mut values []AgentSessionRetry) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}

fn fixture_release_truncates(mut values []AgentSessionTruncate) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}

fn fixture_release_titles(mut values []AgentSessionSetTitle) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}

fn fixture_release_models(mut values []AgentModelSelector) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}

fn fixture_release_telemetry(mut values []AgentTelemetry) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}

fn fixture_release_modes(mut values []AgentSessionModes) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}

fn fixture_release_configs(mut values []AgentSessionConfigOptions) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}

fn fixture_release_lists(mut values []AgentSessionList) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}

fn test_task_completions_destroy_nested_native_and_shared_payloads() {
	fixture_reset()
	mut entity_task := ready_resolution(.thread, TaskResolution{ values: [TaskValue(Entity{ kind: .thread, resource: fixture_resource(90) })] })
	assert entity_task.poll() or { panic(err) }
	entity_task.drop()
	assert fixture_drops[90] == 1
	text := shared_text('model'.clone())
	mut model_task := ready_resolution(.model, TaskResolution{ values: [TaskValue(AgentModelInfo{ id: agent_model_id_from_shared(text.clone()), name: text.clone() })] })
	assert text.strong_count() == 3
	result := model_task.take_result() or { panic(err) }
	model_task.drop()
	assert text.strong_count() == 3
	drop_owned(result)
	assert text.strong_count() == 1
	drop_owned(text)
	mut receipt := ReceiptSubmission{
		task: ready_resolution(.receipt, TaskResolution{
			errors: [AgentError{
				frames: [
					ErrorFrame{ kind: .other_context, message: 'publishing owner'.clone() },
					ErrorFrame{ kind: .submission_disconnected, message: 'transport lost'.clone() },
				]
			}]
		})
	}
	resolution := receipt.task.take_result() or { panic(err) }
	assert !resolution.succeeded()
	assert resolution.errors[0].contains(.submission_disconnected)
	assert resolution.errors[0].frames[0].message == 'publishing owner'
	drop_owned(resolution)
	receipt.task.drop()
}

fn test_missing_required_adapters_report_dependency_errors_and_release_inputs() {
	fixture_reset()
	connection := new_agent_connection(FixturePayload{ number: 1 }, AgentHooks{})
	mut required := connection.authenticate(shared_text('method'.clone()), &App{})
	fixture_assert_error(mut required, 'Missing dependency: Agent capability task authenticate')
	assert connection.strong_count() == 1
	drop_owned(connection)
	assert fixture_drops[1] == 1
	mut info := new_agent_session_info(shared_text('session'.clone()))
	mut failed := false
	info.apply_update(AgentSessionInfoUpdate{}, &SessionUpdateAdapters{}) or {
		assert err.msg() == 'Missing dependency: acp_thread::MetadataUpdate::apply'
		failed = true
	}
	assert failed
	mut parser_failed := false
	update := session_info_update_from_v2(SessionInfoUpdateV2{ updated_at: fixture_patch('valid-through-external-parser'.clone()) })
	info.apply_update(update, &SessionUpdateAdapters{ apply_metadata: fixture_metadata }) or {
		assert err.msg() == 'Missing dependency: chrono::DateTime::parse_from_rfc3339'
		parser_failed = true
	}
	assert parser_failed && fixture_warnings == 0 && fixture_metadata_calls == 0
	drop_owned(info)
}
