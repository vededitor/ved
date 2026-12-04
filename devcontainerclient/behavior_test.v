module devcontainerclient

__global (
	fixture_created                  [2048]int
	fixture_dropped                  [2048]int
	fixture_cancelled                [2048]int
	fixture_next_id                  u64
	fixture_core                     []Object
	fixture_jobs                     []Job
	fixture_actions                  []InitializeAction
	fixture_workspace_actions        []WorkspaceAction
	fixture_modals                   []Modal
	fixture_picker_callbacks         []PickerCallbacks
	fixture_calls                    []FixtureCall
	fixture_delayed                  map[NativeOp]bool
	fixture_pending                  map[u64]NativeOp
	fixture_poll_counts              map[u64]int
	fixture_failed                   map[NativeOp]bool
	fixture_directory_present        bool
	fixture_environment_present      bool
	fixture_directory_worktree       bool
	fixture_config_exists            bool
	fixture_write_config             bool
	fixture_open_context_gone        bool
	fixture_environment_context_gone bool
	fixture_focus                    u64
)

struct FixtureCall implements Owned {
	op         NativeOp
	registry   string
	repository string
	token      string
	digest     string
	path       string
	text       string
	flag       bool
	tree_id    u64
}

fn fixture_release(context voidptr, id u64) { fixture_dropped[int(id)]++ }

fn fixture_resource(id u64) NativeResource {
	fixture_created[int(id)]++
	return NativeResource{ id: id, release: fixture_release }
}

fn fixture_object(kind ObjectKind, text string) Object {
	id := fixture_next_id
	fixture_next_id++
	return new_object(kind, fixture_resource(id), text)
}

fn fixture_core_object(kind ObjectKind) !Object {
	for i in 0 .. fixture_core.len {
		if fixture_core[i].kind() == kind { return fixture_core[i].clone() }
	}
	return error('fixture object unavailable')
}

fn fixture_new() Host {
	fixture_created = [2048]int{}
	fixture_dropped = [2048]int{}
	fixture_cancelled = [2048]int{}
	fixture_next_id = 100
	fixture_calls = []FixtureCall{}
	assert fixture_jobs.len == 0
	assert fixture_actions.len == 0
	assert fixture_workspace_actions.len == 0
	assert fixture_modals.len == 0
	assert fixture_picker_callbacks.len == 0
	fixture_delayed = map[NativeOp]bool{}
	fixture_pending = map[u64]NativeOp{}
	fixture_poll_counts = map[u64]int{}
	fixture_failed = map[NativeOp]bool{}
	fixture_directory_present = true
	fixture_environment_present = true
	fixture_directory_worktree = true
	fixture_config_exists = false
	fixture_write_config = true
	fixture_open_context_gone = false
	fixture_environment_context_gone = false
	fixture_focus = 0
	assert fixture_core.len == 0
	fixture_core << fixture_object(.workspace, ''.clone())
	fixture_core << fixture_object(.project_environment, ''.clone())
	fixture_core << fixture_object(.filesystem, ''.clone())
	fixture_core << fixture_object(.http_client, ''.clone())
	fixture_core << fixture_object(.worktree, 'missing root'.clone())
	fixture_core << fixture_object(.worktree, 'file root'.clone())
	fixture_core << fixture_object(.worktree, 'directory root'.clone())
	fixture_core << fixture_object(.path, '/project'.clone())
	return new_host(Backend{ resource: fixture_resource(1), request: fixture_request, spawn: fixture_spawn, install: fixture_install, active_workspace: fixture_active_workspace, toggle_modal: fixture_toggle })
}

fn fixture_spawn(resource &NativeResource, job Job) ! { fixture_jobs << job }

fn fixture_install(resource &NativeResource, action InitializeAction) ! {
	assert action.action_name() == 'projects::InitializeDevContainer' && action.denies_unknown_fields()
	fixture_actions << action
}

fn fixture_active_workspace(resource &NativeResource, action WorkspaceAction) ! {
	fixture_workspace_actions << action
}

fn fixture_toggle(resource &NativeResource, workspace Object, factory ModalFactory) ! {
	defer { drop_owned(workspace) }
	if fixture_modals.len > 0 {
		mut old := fixture_modals.pop()
		old.drop()
		drop_owned(factory)
	} else {
		fixture_modals << create_modal(factory)!
	}
}

fn fixture_count(op NativeOp) int {
	mut result := 0
	for i in 0 .. fixture_calls.len { if fixture_calls[i].op == op { result++ } }
	return result
}

fn fixture_finish(host Host) {
	for fixture_jobs.len > 0 {
		mut job := fixture_jobs.pop()
		job.drop()
	}
	for fixture_modals.len > 0 {
		mut modal := fixture_modals.pop()
		modal.drop()
	}
	for fixture_actions.len > 0 {
		value := fixture_actions.pop()
		drop_owned(value)
	}
	for fixture_workspace_actions.len > 0 {
		value := fixture_workspace_actions.pop()
		drop_owned(value)
	}
	for fixture_picker_callbacks.len > 0 {
		value := fixture_picker_callbacks.pop()
		drop_owned(value)
	}
	for fixture_core.len > 0 {
		mut value := fixture_core.pop()
		value.drop()
	}
	drop_owned(host)
	for i in 0 .. fixture_created.len {
		assert fixture_dropped[i] == fixture_created[i], 'native owner ${i}: created ${fixture_created[i]}, dropped ${fixture_dropped[i]}'
		assert fixture_cancelled[i] <= 1
	}
	for fixture_calls.len > 0 {
		value := fixture_calls.pop()
		drop_owned(value)
	}
}

fn fixture_request(resource &NativeResource, request &NativeRequest) !NativeReply {
	fixture_calls << FixtureCall{ op: request.op, registry: request.registry.clone(), repository: request.repository.clone(), token: request.token.clone(), digest: request.digest.clone(), path: request.path.clone(), text: request.text.clone(), flag: request.flag, tree_id: request.tree_id }
	if request.op == .poll_operation {
		id := request.objects[0].id()
		count := fixture_poll_counts[id] or { 0 }
		fixture_poll_counts[id] = count + 1
		if count == 0 { return NativeReply{ pending: [request.objects[0].clone()] } }
		return fixture_complete(fixture_pending[id] or { panic('missing pending operation') }, request)
	}
	if request.op == .cancel_operation {
		fixture_cancelled[int(request.objects[0].id())]++
		return NativeReply{}
	}
	if request.op == .open_path && fixture_open_context_gone { return error('window disappeared') }
	if request.op == .local_directory_environment {
		assert request.shell_system && request.objects.len == 2 && *request.objects[1].text() == '/project'
		if fixture_environment_context_gone { return error('project environment disappeared') }
	}
	if fixture_delayed[request.op] or { false } {
		pending := fixture_object(.pending_operation, ''.clone())
		fixture_pending[pending.id()] = request.op
		return NativeReply{ pending: [pending] }
	}
	return fixture_complete(request.op, request)
}

fn fixture_complete(op NativeOp, request &NativeRequest) !NativeReply {
	if fixture_failed[op] or { false } { return NativeReply{ errors: ['fixture ${op} failure'] } }
	return match op {
		.active_project_directory {
			if fixture_directory_present {
				NativeReply{ objects: [fixture_core_object(.path)!] }
			} else {
				NativeReply{}
			}
		}
		.settings {
			NativeReply{ settings: SettingsContent{ use_podman: OptionalBool{ present: true, value: true }, use_buildkit: OptionalBool{ present: true, value: false } } }
		}
		.http_client { NativeReply{ objects: [fixture_core_object(.http_client)!] } }
		.workspace_fs { NativeReply{ objects: [fixture_core_object(.filesystem)!] } }
		.project_environment {
			NativeReply{ objects: [fixture_core_object(.project_environment)!] }
		}
		.local_directory_environment {
			NativeReply{ environment_present: fixture_environment_present, environment: if fixture_environment_present {
				{
					'SAME':    'project'.clone()
					'PROJECT': 'yes'.clone()
				}
			} else {
				map[string]string{}
			} }
		}
		.process_environment {
			NativeReply{ process_environment: [
				RawEnvironmentEntry{ name: 'PATH'.clone(), value: '/bin'.clone() },
				RawEnvironmentEntry{ name: 'SAME'.clone(), value: 'process'.clone() },
				RawEnvironmentEntry{ name: [u8(0xff)].bytestr(), value: 'invalid name'.clone() },
				RawEnvironmentEntry{ name: 'INVALID_VALUE'.clone(), value: [u8(0xff)].bytestr() },
			] }
		}
		.new_focus { NativeReply{ objects: [fixture_object(.focus, ''.clone())] } }
		.new_navigable_entry {
			NativeReply{ objects: [fixture_object(.navigable_entry, ''.clone())] }
		}
		.new_picker {
			assert request.flag
			NativeReply{ objects: [fixture_object(.picker, request.text.clone())] }
		}
		.bind_picker {
			fixture_picker_callbacks << request.picker_callbacks[0].clone()
			NativeReply{}
		}
		.focus {
			fixture_focus = request.objects[0].id()
			NativeReply{}
		}
		.contains_focused { NativeReply{ flag: request.objects[0].id() == fixture_focus } }
		.key_binding {
			NativeReply{ strings: [if request.flag {
				'Shift-Enter'.clone()
			} else {
				'Enter'.clone()
			}] }
		}
		.notify, .dismiss_event, .dispatch_confirm, .dispatch_secondary_confirm, .log_error {
			NativeReply{}
		}
		.visible_worktrees {
			NativeReply{ worktrees: [WorktreeInfo{ object: fixture_core[4].clone() },
				WorktreeInfo{ object: fixture_core[5].clone(), root_present: true },
				WorktreeInfo{ object: fixture_core[6].clone(), root_present: true, root_is_directory: fixture_directory_worktree }] }
		}
		.worktree_for_id {
			assert request.tree_id == fixture_core[6].id()
			NativeReply{ objects: [fixture_core[6].clone()] }
		}
		.read_default_configuration {
			if fixture_config_exists {
				NativeReply{}
			} else {
				NativeReply{ errors: ['configuration absent'.clone()] }
			}
		}
		.apply_template {
			NativeReply{ project_files: if fixture_write_config {
				['README'.clone(), '.devcontainer/devcontainer.json'.clone()]
			} else {
				['README'.clone()]
			} }
		}
		.open_path { NativeReply{} }
		.oci_token { NativeReply{ strings: ['fixture-token'.clone()] } }
		.oci_manifest { NativeReply{ layers: ['sha256:fixture'.clone()] } }
		.oci_templates_blob {
			NativeReply{ templates: [fixture_template(false),
				DevContainerTemplate{ id: 'rust'.clone(), name: 'Rust'.clone(), source_repository: ['old'.clone()] }] }
		}
		.oci_features_blob {
			NativeReply{ features: [fixture_feature('node'.clone(), '1.2'.clone()),
				fixture_feature('git'.clone(), '2.0'.clone())] }
		}
		.format_devcontainer_error {
			assert request.errors[0].kind == .template_apply_failed
			NativeReply{ strings: ['apply failed: ${request.errors[0].detail}'] }
		}
		.poll_operation, .cancel_operation { return error('unexpected fixture operation') }
	}
}

fn fixture_template(options bool) DevContainerTemplate {
	mut values := []OptionMap{}
	if options {
		values << OptionMap{ entries: [
			NamedOption{ name: 'first'.clone(), option: TemplateOptions{ option_type: 'string'.clone(), description: ['first description'.clone()], enum_values: [[
				'a'.clone(),
				'b'.clone(),
			]], default_value: 'a'.clone() } },
			NamedOption{ name: 'second'.clone(), option: TemplateOptions{ option_type: 'boolean'.clone(), default_value: 'true'.clone() } },
		] }
	}
	return DevContainerTemplate{ id: 'node'.clone(), name: 'Node Example'.clone(), options: values, source_repository: ['old'.clone()] }
}

fn fixture_feature(id string, version string) DevContainerFeature {
	return DevContainerFeature{ id: id.clone(), name: id, version: version, source_repository: ['old'.clone()] }
}

fn fixture_modal(host &Host) Modal {
	return new_modal(fixture_core[0].downgrade(), host.clone()) or { panic(err) }
}

fn fixture_run_jobs() {
	mut limit := 0
	for fixture_jobs.len > 0 {
		assert limit < 100
		limit++
		mut job := fixture_jobs.pop()
		complete := job.poll() or { panic(err) }
		if complete { job.drop() } else { fixture_jobs << job }
	}
}

fn fixture_state_kind(modal &Modal) StateKind {
	state := modal.state()
	kind := state.kind
	drop_owned(state)
	return kind
}

fn fixture_node['a](element &'a Element, id string) &'a Element {
	return element.find(&id) or { panic('node ${id} missing') }
}

fn fixture_drive_registry(mut task RegistryTask) RegistryResult {
	for _ in 0 .. 20 { if task.poll() or { panic(err) } { return task.take() or { panic(err) } } }
	panic('registry did not complete')
}

fn fixture_drive_environment(mut task EnvironmentTask) EnvironmentResult {
	for _ in 0 .. 20 { if task.poll() or { panic(err) } { return task.take() or { panic(err) } } }
	panic('environment did not complete')
}

fn test_unicode_safe_ids_settings_and_scalar_deserialization() {
	for input, expected in {
		'1__foo-bar': '_FOO_BAR'
		'___123':     '_'
		'１２３abc':  '１２３ABC'
		'😀ß':        '_SS'
		'Straße':     'STRASSE'
	} {
		upper := safe_id_upper(&input)
		assert upper == expected
		drop_owned(upper)
	}
	greek := 'ΟΣ'
	lower := safe_id_lower(&greek)
	assert lower == 'ος'
	drop_owned(lower)
	normal := 'Hello-world'
	safe := safe_id_lower(&normal)
	assert safe == 'hello_world'
	drop_owned(safe)
	defaults := settings_from_content(&SettingsContent{})
	assert !defaults.use_podman && !defaults.use_buildkit.present
	configured := settings_from_content(&SettingsContent{ use_podman: OptionalBool{ present: true, value: true }, use_buildkit: OptionalBool{ present: true, value: false } })
	assert configured.use_podman && configured.use_buildkit.present && !configured.use_buildkit.value
	text := deserialize_string_or_bool(DeserializedScalar{ text: 'value'.clone() }) or { panic(err) }
	assert text == 'value'
	drop_owned(text)
	truth := deserialize_string_or_bool(DeserializedScalar{ kind: .boolean, boolean: true }) or { panic(err) }
	assert truth == 'true'
	drop_owned(truth)
	falsity := deserialize_string_or_bool(DeserializedScalar{ kind: .boolean }) or { panic(err) }
	assert falsity == 'false'
	drop_owned(falsity)
	mut rejected := false
	deserialize_string_or_bool(DeserializedScalar{ kind: .other }) or { rejected = true }
	assert rejected
}

fn test_option_precedence_feature_byte_versions_and_entry_equality() {
	explicit_empty := TemplateOptions{ option_type: 'string'.clone(), enum_values: [[]string{}], proposals: [['proposal'.clone()]], default_value: 'default'.clone() }
	empty := explicit_empty.possible_values()
	assert empty.len == 0
	drop_owned(empty)
	drop_owned(explicit_empty)
	proposal := TemplateOptions{ option_type: 'string'.clone(), proposals: [['p'.clone()]], default_value: 'd'.clone() }
	proposed := proposal.possible_values()
	assert proposed == ['p']
	drop_owned(proposed)
	drop_owned(proposal)
	fallback := TemplateOptions{ option_type: 'string'.clone(), default_value: 'd'.clone() }
	values := fallback.possible_values()
	assert values == ['d']
	drop_owned(values)
	drop_owned(fallback)
	bool_true := TemplateOptions{ default_value: 'true'.clone() }
	true_first := bool_true.possible_values()
	assert true_first == ['true', 'false']
	drop_owned(true_first)
	drop_owned(bool_true)
	bool_other := TemplateOptions{ option_type: 'unknown'.clone(), default_value: 'TRUE'.clone() }
	false_first := bool_other.possible_values()
	assert false_first == ['false', 'true']
	drop_owned(false_first)
	drop_owned(bool_other)
	for version, expected in {
		'1.2':  '1'
		'10.0': '1'
		'':     ''
		'é1':   ''
	} {
		feature := fixture_feature('id'.clone(), version.clone())
		major := feature.major_version()
		assert major == expected
		drop_owned(major)
		drop_owned(feature)
	}
	left := new_template_entry(fixture_template(true))
	mut right := left.clone()
	right.current_option_index = 99
	right.options_selected['first'.clone()] = 'changed'.clone()
	assert left.equals(&right)
	display := right.str()
	assert display.starts_with('TemplateEntry { template:')
	assert !display.contains('changed')
	drop_owned(display)
	drop_owned(left)
	drop_owned(right)
	first := FeatureEntry{ feature: fixture_feature('feature'.clone(), '1'.clone()) }
	second := FeatureEntry{ feature: first.feature.clone(), toggle_state: .selected }
	assert first.equals(&second)
	drop_owned(first)
	drop_owned(second)
}

fn test_context_settings_and_layered_environment_preserve_utf8_and_project_overrides() {
	host := fixture_new()
	assert use_podman(&host) or { panic(err) }
	mut contexts := context_from_workspace(fixture_object_at(&fixture_core, 0), &host) or { panic(err) }
	assert contexts.len == 1
	context := fixture_take_context(mut contexts)
	drop_owned(contexts)
	assert context.use_podman && context.use_buildkit.present && !context.use_buildkit.value
	assert *context.project_directory.text() == '/project'
	fixture_delayed[.local_directory_environment] = true
	mut task := context.environment(&host)
	result := fixture_drive_environment(mut task)
	assert result.values['PATH'] == '/bin' && result.values['SAME'] == 'project' && result.values['PROJECT'] == 'yes'
	assert 'INVALID_VALUE' !in result.values && result.values.len == 3
	drop_owned(result)
	task.drop()
	drop_owned(context)
	fixture_finish(host)
}

fn test_environment_missing_weak_entity_or_failed_update_keeps_process_environment() {
	host := fixture_new()
	fixture_directory_present = false
	missing := context_from_workspace(fixture_object_at(&fixture_core, 0), &host) or { panic(err) }
	assert missing.len == 0 && fixture_count(.settings) == 0
	drop_owned(missing)
	fixture_directory_present = true
	mut contexts := context_from_workspace(fixture_object_at(&fixture_core, 0), &host) or { panic(err) }
	context := fixture_take_context(mut contexts)
	drop_owned(contexts)
	fixture_environment_context_gone = true
	mut failed := context.environment(&host)
	fallback := fixture_drive_environment(mut failed)
	assert fallback.values['SAME'] == 'process' && fallback.values.len == 2
	drop_owned(fallback)
	failed.drop()
	fixture_environment_context_gone = false
	mut environment := fixture_core[1].clone()
	environment.drop()
	// Remove the actual outside owner, leaving only the context's WeakEntity.
	mut kept := []Object{}
	for fixture_core.len > 0 {
		object := fixture_core.pop()
		if object.kind() == .project_environment { drop_owned(object) } else { kept << object }
	}
	for kept.len > 0 { fixture_core << fixture_take_object(mut kept) }
	drop_owned(kept)
	before := fixture_count(.local_directory_environment)
	mut absent := context.environment(&host)
	process := fixture_drive_environment(mut absent)
	assert process.values['SAME'] == 'process' && fixture_count(.local_directory_environment) == before
	drop_owned(process)
	absent.drop()
	drop_owned(context)
	fixture_finish(host)
}

fn test_registry_request_order_source_repositories_and_error_short_circuit() {
	host := fixture_new()
	mut templates := get_ghcr_templates(fixture_core_object(.http_client) or { panic(err) }, &host)
	result := fixture_drive_registry(mut templates)
	assert result.templates.len == 2 && result.templates[0].id == 'node' && result.templates[1].id == 'rust'
	assert result.templates[0].source_repository == ['ghcr.io/devcontainers/templates']
	assert result.templates[1].source_repository == ['ghcr.io/devcontainers/templates']
	drop_owned(result)
	templates.drop()
	assert fixture_calls[0].op == .oci_token && fixture_calls[0].repository == 'devcontainers/templates'
	assert fixture_calls[1].op == .oci_manifest && fixture_calls[1].token == 'fixture-token'
	assert fixture_calls[2].op == .oci_templates_blob && fixture_calls[2].digest == 'sha256:fixture'
	start := fixture_calls.len
	mut features := get_ghcr_features(fixture_core_object(.http_client) or { panic(err) }, &host)
	feature_result := fixture_drive_registry(mut features)
	assert feature_result.features[0].source_repository == ['ghcr.io/devcontainers/features']
	assert fixture_calls[start].repository == 'devcontainers/templates'
	assert fixture_calls[start + 1].repository == 'devcontainers/features' && fixture_calls[start + 2].repository == 'devcontainers/features'
	drop_owned(feature_result)
	features.drop()
	fixture_failed[.oci_token] = true
	manifests := fixture_count(.oci_manifest)
	mut failed := get_ghcr_templates(fixture_core_object(.http_client) or { panic(err) }, &host)
	failure := fixture_drive_registry(mut failed)
	assert failure.errors == ['fixture oci_token failure'] && fixture_count(.oci_manifest) == manifests
	drop_owned(failure)
	failed.drop()
	fixture_finish(host)
}

fn test_pending_registry_and_environment_cancel_native_operations_once() {
	host := fixture_new()
	fixture_delayed[.oci_token] = true
	mut registry := get_ghcr_templates(fixture_core_object(.http_client) or { panic(err) }, &host)
	assert !(registry.poll() or { panic(err) })
	ticket := registry.operations[0].pending[0].id()
	registry.drop()
	registry.drop()
	assert fixture_cancelled[int(ticket)] == 1 && fixture_dropped[int(ticket)] == 1
	mut contexts := context_from_workspace(fixture_object_at(&fixture_core, 0), &host) or { panic(err) }
	context := fixture_take_context(mut contexts)
	drop_owned(contexts)
	fixture_delayed[.local_directory_environment] = true
	mut environment := context.environment(&host)
	assert !(environment.poll() or { panic(err) })
	env_ticket := environment.operations[0].pending[0].id()
	environment.drop()
	assert fixture_cancelled[int(env_ticket)] == 1 && fixture_dropped[int(env_ticket)] == 1
	drop_owned(context)
	fixture_finish(host)
}

fn test_action_registration_and_modal_toggle_own_closures_without_cycles() {
	host := fixture_new()
	init(&host) or { panic(err) }
	assert fixture_actions.len == 1
	run_initialize_action(fixture_action_at(&fixture_actions, 0)) or { panic(err) }
	assert fixture_workspace_actions.len == 1
	action := fixture_workspace_actions.pop()
	run_workspace_action(action, fixture_core[0].clone()) or { panic(err) }
	assert fixture_modals.len == 1 && fixture_count(.new_focus) == 1 && fixture_count(.new_navigable_entry) == 2
	run_initialize_action(fixture_action_at(&fixture_actions, 0)) or { panic(err) }
	second := fixture_workspace_actions.pop()
	run_workspace_action(second, fixture_core[0].clone()) or { panic(err) }
	assert fixture_modals.len == 0 && fixture_count(.new_focus) == 1
	fixture_finish(host)
}

fn test_modal_stale_success_is_ignored_but_error_and_feature_states_match_source() {
	host := fixture_new()
	mut modal := fixture_modal(&host)
	modal.accept_message(Message{ kind: .search_templates }) or { panic(err) }
	assert fixture_state_kind(&modal) == .querying_templates && fixture_jobs.len == 1
	modal.accept_message(Message{ kind: .go_back }) or { panic(err) }
	assert fixture_state_kind(&modal) == .initial
	fixture_run_jobs()
	assert fixture_state_kind(&modal) == .initial && fixture_count(.new_picker) == 0
	modal.accept_message(Message{ kind: .error_retrieving_templates, errors: ['late error'.clone()] }) or { panic(err) }
	state := modal.state()
	assert state.kind == .template_query_returned && state.query_errors == ['late error']
	drop_owned(state)
	modal.accept_message(Message{ kind: .template_options_completed, entries: [new_template_entry(fixture_template(false))] }) or { panic(err) }
	fixture_failed[.oci_features_blob] = true
	fixture_run_jobs()
	assert fixture_state_kind(&modal) == .querying_features && fixture_count(.log_error) == 1
	modal.drop()
	fixture_finish(host)
}

fn test_template_picker_matching_clamps_selection_and_confirms_only_valid_entries() {
	host := fixture_new()
	mut modal := fixture_modal(&host)
	modal.accept_message(Message{ kind: .search_templates }) or { panic(err) }
	fixture_run_jobs()
	picker := modal.template_picker() or { panic('picker missing') }
	assert picker.match_count() == 2
	picker.set_selected_index(999)
	picker.update_matches('RUST'.clone())
	assert picker.match_count() == 1
	snapshot := picker.template_snapshot() or { panic(err) }
	assert snapshot.selected_index() == 0 && snapshot.match_count() == 1
	placeholder := snapshot.placeholder_text()
	assert *placeholder.text() == 'Select a template'
	drop_owned(placeholder)
	mut rows := snapshot.render_match(0, true)
	assert rows.len == 1 && rows[0].selected == .selected && rows[0].children[1].text == 'Rust'
	fixture_release_elements(mut rows)
	drop_owned(snapshot)
	picker.set_selected_index(99)
	picker.confirm(false) or { panic(err) }
	assert fixture_count(.log_error) == 1
	picker.update_matches('none'.clone())
	picker.confirm(false) or { panic(err) }
	assert fixture_count(.log_error) == 1
	picker.update_matches('node'.clone())
	picker.confirm(true) or { panic(err) }
	assert fixture_state_kind(&modal) == .querying_features
	drop_owned(picker)
	modal.drop()
	fixture_finish(host)
}

fn fixture_object_at['a](values &'a []Object, index int) &'a Object { return &(*values)[index] }

fn fixture_action_at['a](values &'a []InitializeAction, index int) &'a InitializeAction {
	return &(*values)[index]
}

fn fixture_take_context(mut values []DevContainerContext) DevContainerContext {
	return values.pop()
}

fn fixture_take_object(mut values []Object) Object { return values.pop() }

fn fixture_trigger(element &Element, id string, trigger Trigger) bool {
	child := fixture_node(element, id)
	return child.trigger(trigger) or { panic(err) }
}

fn fixture_assert_option(modal &Modal, index int, name string, expected_selection string) {
	state := modal.state()
	assert state.kind == .user_options_specifying
	assert state.entries[0].current_option_index == index
	assert state.entries[0].current_option[0].option_name == name
	if expected_selection.len > 0 {
		assert state.entries[0].options_selected['first'] == expected_selection
	}
	drop_owned(state)
}

fn fixture_last_call(op NativeOp) FixtureCall {
	for i := fixture_calls.len - 1; i >= 0; i-- {
		if fixture_calls[i].op == op {
			call := fixture_call_at(&fixture_calls, i)
			return FixtureCall{ op: call.op, registry: call.registry.clone(), repository: call.repository.clone(), token: call.token.clone(), digest: call.digest.clone(), path: call.path.clone(), text: call.text.clone(), flag: call.flag, tree_id: call.tree_id }
		}
	}
	panic('no ${op} call')
}

fn fixture_drop_workspace() {
	mut retained := []Object{}
	for fixture_core.len > 0 {
		value := fixture_core.pop()
		if value.kind() == .workspace { drop_owned(value) } else { retained << value }
	}
	for retained.len > 0 { fixture_core << fixture_take_object(mut retained) }
	drop_owned(retained)
}

fn test_option_navigation_clicks_preserve_captured_selections_and_backtracking() {
	host := fixture_new()
	mut modal := fixture_modal(&host)
	modal.accept_message(Message{ kind: .template_selected, entries: [new_template_entry(fixture_template(true))] }) or { panic(err) }
	fixture_assert_option(&modal, 1, 'first', '')
	rendered := modal.render() or { panic(err) }
	assert rendered.style.width_rem == 34 && rendered.style.elevation == 3 && rendered.key_context == 'ContainerModal'
	assert rendered.children[0].entries.len == 3
	assert fixture_node(&rendered, 'title').tooltip == ['first description']
	before := fixture_count(.notify)
	assert fixture_trigger(&rendered, 'li-option-b', .click)
	assert fixture_count(.notify) == before + 2
	fixture_assert_option(&modal, 2, 'second', 'b')
	drop_owned(rendered)
	before_back := fixture_count(.notify)
	modal.accept_message(Message{ kind: .go_back }) or { panic(err) }
	fixture_assert_option(&modal, 1, 'first', 'b')
	assert fixture_count(.notify) == before_back + 2
	modal.accept_message(Message{ kind: .go_back }) or { panic(err) }
	assert fixture_state_kind(&modal) == .querying_templates && fixture_jobs.len == 1
	modal.drop()
	fixture_finish(host)
}

fn test_render_initial_querying_errors_and_confirmation_keep_source_actions() {
	host := fixture_new()
	mut modal := fixture_modal(&host)
	initial := modal.render() or { panic(err) }
	assert initial.children[0].kind == .navigable && initial.children[0].entries.len == 1
	assert fixture_node(&initial, 'li-search-containers').children[0].icon == .magnifying_glass
	assert fixture_trigger(&initial, 'li-search-containers', .click)
	assert fixture_count(.notify) == 2
	assert initial.trigger(.cancel) or { panic(err) }
	assert fixture_count(.dismiss_event) == 1 && fixture_count(.notify) == 2
	drop_owned(initial)
	querying := modal.render() or { panic(err) }
	assert fixture_node(&querying, 'li-querying').children[0].style.rotation_argument == 2
	assert fixture_node(&querying, 'li-querying').children[1].text == 'Querying template registry...'
	assert fixture_node(&querying, 'li-goback').children[0].icon == .pencil
	drop_owned(querying)
	modal.accept_message(Message{ kind: .error_retrieving_templates, errors: ['network unavailable'.clone()] }) or { panic(err) }
	failure := modal.render() or { panic(err) }
	assert failure.children[0].children[2].style.whitespace_normal
	assert failure.children[0].children[2].children[0].text == 'network unavailable'
	drop_owned(failure)
	modal.accept_message(Message{ kind: .need_confirm_write_dev_container, entries: [new_template_entry(fixture_template(false))] }) or { panic(err) }
	confirmation := modal.render() or { panic(err) }
	assert confirmation.children[0].entries.len == 2
	assert confirmation.children[0].children[0].children[0].children[0].children[0].icon == .warning
	assert fixture_node(&confirmation, 'li-search-containers').children[1].text == 'Overwrite'
	assert fixture_node(&confirmation, 'li-goback').children[0].icon == .x_circle
	assert fixture_trigger(&confirmation, 'li-goback', .click)
	assert fixture_count(.dismiss_event) == 2
	drop_owned(confirmation)
	modal.drop()
	fixture_finish(host)
}

fn test_feature_toggle_set_equality_secondary_confirmation_and_footers() {
	host := fixture_new()
	mut modal := fixture_modal(&host)
	first := fixture_feature('same'.clone(), '1'.clone())
	mut delegate := new_feature_picker_delegate('features'.clone(), modal.downgrade(), [
		FeatureEntry{ feature: first.clone() },
		FeatureEntry{ feature: first.clone() },
		FeatureEntry{ feature: fixture_feature('same'.clone(), '2'.clone()) },
	], new_template_entry(fixture_template(false)), .features_selected)
	drop_owned(first)
	delegate.update_matches('SAME'.clone())
	delegate.confirm(false, &host) or { panic(err) }
	assert delegate.template_entry.features_selected.len == 1 && delegate.candidates[0].toggle_state == .selected
	delegate.set_selected_index(1)
	delegate.confirm(false, &host) or { panic(err) }
	assert delegate.template_entry.features_selected.len == 1
	delegate.set_selected_index(2)
	delegate.confirm(false, &host) or { panic(err) }
	assert delegate.template_entry.features_selected.len == 2
	delegate.set_selected_index(0)
	delegate.confirm(false, &host) or { panic(err) }
	assert delegate.template_entry.features_selected.len == 1 && delegate.template_entry.features_selected[0].version == '2'
	mut rows := delegate.render_match(2, true)
	fixture_assert_feature_rows(&rows)
	fixture_release_elements(mut rows)
	footer := delegate.render_footer(&host) or { panic(err) }
	assert footer.style.border_top == 1 && footer.style.border_variant && footer.style.padding_scale == 1.5
	assert fixture_node(&footer, 'run-action-secondary').text == 'Confirm Selections'
	assert fixture_node(&footer, 'run-action').key_binding == ['Enter']
	assert fixture_node(&footer, 'run-action-secondary').key_binding == ['Shift-Enter']
	assert fixture_node(&footer, 'run-action').style.keybinding_size_px == 12
	assert fixture_trigger(&footer, 'run-action', .click)
	assert fixture_trigger(&footer, 'run-action-secondary', .click)
	assert fixture_count(.dispatch_confirm) == 1 && fixture_count(.dispatch_secondary_confirm) == 1
	drop_owned(footer)
	delegate.set_selected_index(99)
	delegate.confirm(false, &host) or { panic(err) }
	assert fixture_count(.log_error) == 1
	delegate.update_matches('not found'.clone())
	delegate.confirm(false, &host) or { panic(err) }
	assert fixture_count(.log_error) == 1
	delegate.confirm(true, &host) or { panic(err) }
	assert fixture_jobs.len == 1
	drop_owned(delegate)
	modal.drop()
	fixture_finish(host)
}

fn test_apply_selects_directory_worktree_checks_environment_then_confirms_overwrite() {
	host := fixture_new()
	mut modal := fixture_modal(&host)
	fixture_config_exists = true
	fixture_delayed[.local_directory_environment] = true
	fixture_delayed[.read_default_configuration] = true
	modal.accept_message(Message{ kind: .features_selected, entries: [new_template_entry(fixture_template(false))] }) or { panic(err) }
	fixture_run_jobs()
	assert fixture_state_kind(&modal) == .confirming_write_dev_container
	assert fixture_count(.apply_template) == 0 && fixture_count(.read_default_configuration) == 1
	assert fixture_count(.local_directory_environment) == 1
	confirmation := modal.render() or { panic(err) }
	assert fixture_trigger(&confirmation, 'li-search-containers', .click)
	drop_owned(confirmation)
	fixture_run_jobs()
	assert fixture_count(.read_default_configuration) == 1 && fixture_count(.local_directory_environment) == 2
	assert fixture_count(.apply_template) == 1 && fixture_count(.open_path) == 1 && fixture_count(.dismiss_event) == 1
	opened := fixture_last_call(.open_path)
	assert opened.path == '.devcontainer/devcontainer.json' && opened.tree_id == 106 && opened.flag
	drop_owned(opened)
	modal.drop()
	fixture_finish(host)
}

fn test_apply_error_wraps_template_error_and_keeps_modal_open() {
	host := fixture_new()
	mut modal := fixture_modal(&host)
	fixture_failed[.apply_template] = true
	modal.accept_message(Message{ kind: .features_selected, entries: [new_template_entry(fixture_template(false))] }) or { panic(err) }
	fixture_run_jobs()
	state := modal.state()
	assert state.kind == .template_write_failed && state.write_errors[0].kind == .template_apply_failed
	assert state.write_errors[0].detail == 'fixture apply_template failure'
	drop_owned(state)
	assert fixture_count(.open_path) == 0 && fixture_count(.dismiss_event) == 0
	element := modal.render() or { panic(err) }
	assert element.children[0].children[2].children[0].text == 'apply failed: fixture apply_template failure'
	assert fixture_count(.format_devcontainer_error) == 1
	drop_owned(element)
	modal.drop()
	fixture_finish(host)
}

fn test_apply_open_failure_logs_then_dismisses_and_no_config_skips_open() {
	host := fixture_new()
	mut modal := fixture_modal(&host)
	fixture_failed[.open_path] = true
	fixture_delayed[.open_path] = true
	dispatch_apply_templates(new_template_entry(fixture_template(false)), fixture_core[0].clone(), false, &modal) or { panic(err) }
	fixture_run_jobs()
	assert fixture_count(.log_error) == 1 && fixture_count(.dismiss_event) == 1
	assert fixture_count(.read_default_configuration) == 0
	fixture_write_config = false
	dispatch_apply_templates(new_template_entry(fixture_template(false)), fixture_core[0].clone(), false, &modal) or { panic(err) }
	fixture_run_jobs()
	assert fixture_count(.open_path) == 1 && fixture_count(.dismiss_event) == 2
	modal.drop()
	fixture_finish(host)
}

fn test_apply_context_loss_or_no_directory_returns_without_dismissing() {
	host := fixture_new()
	mut modal := fixture_modal(&host)
	fixture_directory_worktree = false
	dispatch_apply_templates(new_template_entry(fixture_template(false)), fixture_core[0].clone(), true, &modal) or { panic(err) }
	fixture_run_jobs()
	assert fixture_count(.active_project_directory) == 0 && fixture_count(.apply_template) == 0
	fixture_directory_worktree = true
	fixture_directory_present = false
	dispatch_apply_templates(new_template_entry(fixture_template(false)), fixture_core[0].clone(), true, &modal) or { panic(err) }
	fixture_run_jobs()
	assert fixture_count(.local_directory_environment) == 0 && fixture_count(.apply_template) == 0
	fixture_directory_present = true
	fixture_open_context_gone = true
	dispatch_apply_templates(new_template_entry(fixture_template(false)), fixture_core[0].clone(), false, &modal) or { panic(err) }
	fixture_run_jobs()
	assert fixture_count(.apply_template) == 1 && fixture_count(.open_path) == 1 && fixture_count(.dismiss_event) == 0
	modal.drop()
	fixture_finish(host)
}

fn test_detached_registry_survives_modal_drop_and_cancellation_releases_captures() {
	host := fixture_new()
	mut modal := fixture_modal(&host)
	fixture_delayed[.oci_token] = true
	modal.accept_message(Message{ kind: .search_templates }) or { panic(err) }
	modal.drop()
	fixture_run_jobs()
	assert fixture_count(.oci_templates_blob) == 1 && fixture_count(.new_picker) == 0
	second := fixture_modal(&host)
	second.accept_message(Message{ kind: .search_templates }) or { panic(err) }
	mut pending := fixture_jobs.pop()
	assert !(pending.poll() or { panic(err) })
	ticket := pending.registry_tasks[0].operations[0].pending[0].id()
	drop_owned(second)
	pending.drop()
	assert fixture_cancelled[int(ticket)] == 1 && fixture_dropped[int(ticket)] == 1
	fixture_finish(host)
}

fn test_weak_workspace_blocks_apply_and_rendered_picker_retains_native_entity() {
	host := fixture_new()
	mut modal := fixture_modal(&host)
	modal.accept_message(Message{ kind: .template_options_completed, entries: [new_template_entry(fixture_template(false))] }) or { panic(err) }
	fixture_run_jobs()
	picker := modal.feature_picker() or { panic('feature picker missing') }
	weak := picker.downgrade()
	id := fixture_picker_focus_id(&picker)
	tree := modal.render() or { panic(err) }
	assert fixture_focus == id && tree.children[0].children[0].kind == .picker
	fixture_drop_workspace()
	picker.confirm(true) or { panic(err) }
	assert fixture_jobs.len == 0
	drop_owned(picker)
	modal.drop()
	assert fixture_dropped[int(id)] == 0
	retained := weak.upgrade() or { panic('render tree must retain picker') }
	retained.update_matches('none'.clone())
	retained.confirm(true) or { panic(err) }
	assert fixture_jobs.len == 0
	drop_owned(retained)
	drop_owned(tree)
	assert fixture_dropped[int(id)] == 1
	drop_owned(weak)
	fixture_finish(host)
}

fn fixture_call_at['a](values &'a []FixtureCall, index int) &'a FixtureCall {
	return &(*values)[index]
}

fn fixture_assert_feature_rows(rows &[]Element) {
	assert (*rows)[0].selected == .selected
	assert (*rows)[0].children[0].kind == .switch_control
	assert (*rows)[0].children[0].selected == .selected
}

fn fixture_picker_focus_id(picker &Picker) u64 {
	mut focus := picker.focus_handle()
	id := focus.id()
	focus.drop()
	return id
}

fn fixture_reject_modal(host &Host) {
	created := new_modal(fixture_core[0].downgrade(), host.clone()) or {
		assert err.code() == 9001 && err.msg().contains('new_focus')
		return
	}
	drop_owned(created)
	assert false, 'missing native adapter unexpectedly created a modal'
}

fn test_missing_native_adapters_report_dependencies_and_destroy_owned_captures() {
	host := fixture_new()
	absent := new_host(Backend{ resource: fixture_resource(500) })
	mut rejected := false
	init(&absent) or { rejected = err.msg().contains('App::on_action') }
	assert rejected
	fixture_reject_modal(&absent)
	drop_owned(absent)
	assert fixture_dropped[500] == 1
	fixture_finish(host)
}

fn fixture_release_elements(mut values []Element) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}
