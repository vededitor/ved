// vtest vflags: -ownership
module wasmwit

import modules.extensions.wasmhostv080 as api
import sync.arc
import json2

#include "@VMODROOT/modules/extensions/wasmhostv080/runtime_fixture.h"
#include "@VMODROOT/modules/extensions/wasmwit/store_fixture.h"
fn C.wit_store_busy(u64) int
fn C.wit_store_job(u64, int) u64
fn C.wit_store_job_release(u64)
fn release_store_job(id u64) { C.wit_store_job_release(id) }

fn C.runtime_test_reset()
fn C.runtime_test_allocate(int, int, uint) u64
fn C.runtime_test_poll(u64) int
fn C.runtime_test_release(u64)
fn C.runtime_test_live() u32
fn C.runtime_test_cancelled() u32
fn C.runtime_test_released() u32
fn C.runtime_test_allocated() u32

fn release_fixture_handle(id u64) { C.runtime_test_release(id) }

fn fixture_handle(kind api.NativeKind, outcome int) api.Handle {
	return api.handle(C.runtime_test_allocate(int(kind == .future), outcome, 0), kind, release_fixture_handle)
}

fn poll_test_instance(native &api.Handle) api.NativePoll[api.Handle] {
	return match C.runtime_test_poll(native.id()) {
		0 { api.native_pending[api.Handle]() }
		2 { api.native_failed[api.Handle](api.failure('instantiate native cause')) }
		else { api.native_ready[api.Handle](fixture_handle(.state, 0)) }
	}
}

fn poll_test_reply(native &api.Handle) api.NativePoll[GuestReply] {
	return match C.runtime_test_poll(native.id()) {
		0 { api.native_pending[GuestReply]() }
		2 { api.native_failed[GuestReply](api.failure('outer trap')) }
		3 { api.native_ready[GuestReply](guest_error('guest "failure"')) }
		4 {
			api.native_ready[GuestReply](reply(GuestScenarioValue{ value: api.DebugScenario{ adapter: 'a', label: 'test', config: '{}' } }))
		}
		5 { api.native_ready[GuestReply](reply(GuestOptionalScenarioValue{})) }
		6 {
			api.native_ready[GuestReply](reply(GuestDebugRequestValue{ value: api.AttachRequest{ process_id: 42 } }))
		}
		7 {
			api.native_ready[GuestReply](reply(GuestScenarioValue{ value: api.DebugScenario{ config: 'invalid' } }))
		}
		else { api.native_ready[GuestReply](reply(api.Unit{})) }
	}
}

struct TestBindings {
mut:
	operations []Operation
	levels     []ApiLevel
	requests   []Request
	events     []string
	outcome    int = 1
	bad_json   bool
}

fn (mut host TestBindings) new_linker(executor api.Handle) api.Handle {
	host.events << 'engine/linker'
	_ = executor.id()
	drop_owned(executor)
	return fixture_handle(.linker, 0)
}

fn (mut host TestBindings) add_wasi(linker &api.Handle) ! {
	host.events << 'wasi'
	assert linker.kind() == .linker
}

fn (mut host TestBindings) configure_linker(linker &api.Handle, level ApiLevel) ! {
	host.events << 'extension'
	_ = linker.id()
	host.levels << level
}

fn (mut host TestBindings) linker_for(level ApiLevel, executor &api.Handle) api.Handle {
	_ = executor.id()
	host.levels << level
	return fixture_handle(.linker, 0)
}

fn (mut host TestBindings) begin_instantiate(level ApiLevel, store api.Handle, component api.Handle, linker api.Handle) api.Job[api.Handle] {
	host.levels << level
	assert store.kind() == .state && component.kind() == .state && linker.kind() == .linker
	job_id := C.wit_store_job(store.id(), host.outcome)
	drop_owned(store)
	drop_owned(component)
	drop_owned(linker)
	return api.job[api.Handle](api.handle(job_id, .future, release_store_job), poll_test_instance)
}

fn (mut host TestBindings) begin_call(level ApiLevel, operation Operation, instance api.Handle, store api.Handle, request Request) api.Job[GuestReply] {
	assert instance.kind() == .state && store.kind() == .state
	host.operations << operation
	host.levels << level
	host.requests << request
	job_id := C.wit_store_job(store.id(), host.outcome)
	drop_owned(instance)
	drop_owned(store)
	return api.job[GuestReply](api.handle(job_id, .future, release_store_job), poll_test_reply)
}

fn (mut host TestBindings) stringify_value(value &api.JsonValue) !string {
	if host.bad_json { return error('encode failed') }
	return value.encoded.clone()
}

fn (_ &TestBindings) debug_string(value &string) string { return json2.encode(*value) }

fn (_ &TestBindings) parse_json(text &string) !api.JsonValue {
	if *text == 'invalid' { return error('invalid JSON') }
	return api.JsonValue{ encoded: text.clone() }
}

fn (_ &TestBindings) stringify_json(value &api.JsonValue) string { return value.encoded.clone() }

fn (_ &TestBindings) with_error_context(failure api.Failure, context string) api.Failure {
	return api.failure('${context}: ${failure.debug}')
}

struct TestSetup {}

fn (_ &TestSetup) configure(linker &api.Handle) ! {
	assert linker.kind() == .linker
}

fn extension(level ApiLevel) Extension {
	return Extension{ level: level, native: fixture_handle(.state, 0) }
}

fn state() api.WasmState { return api.WasmState{ native: fixture_handle(.state, 0) } }

fn resource() api.Resource { return api.Resource{ id: 7, ownership: .borrowed } }

fn test_supported_ranges_and_semver_precedence() {
	assert is_supported_wasm_api_version(.stable, Version{ patch: 1 })
	assert !is_supported_wasm_api_version(.stable, Version{})
	assert is_supported_wasm_api_version(.preview, Version{ minor: 7 })
	assert !is_supported_wasm_api_version(.stable, Version{ minor: 7, patch: 1 })
	assert is_supported_wasm_api_version(.nightly, Version{ minor: 8 })
	assert !is_supported_wasm_api_version(.dev, Version{ minor: 8, patch: 1 })
	assert version_compare(&Version{ prerelease: 'alpha.9' }, &Version{ prerelease: 'alpha.10' }) < 0
	assert version_compare(&Version{ prerelease: 'alpha.1' }, &Version{ prerelease: 'alpha.beta' }) < 0
	assert version_compare(&Version{ prerelease: 'alpha' }, &Version{ prerelease: 'alpha.1' }) < 0
	assert select_api_level(&Version{ minor: 8, prerelease: 'rc.1' }) == .v0_6_0
}

fn test_all_ten_version_dispatch_boundaries() {
	versions := [Version{ patch: 1 }, Version{ patch: 4 }, Version{ patch: 6 }, Version{ minor: 1 },
		Version{ minor: 2 }, Version{ minor: 3 }, Version{ minor: 4 }, Version{ minor: 5 },
		Version{ minor: 6 }, Version{ minor: 8 }]
	for i, version in versions {
		assert int(select_api_level(&version)) == i
	}
	assert select_api_level(&Version{ minor: 7 }) == .v0_6_0
	assert select_api_level(&Version{ major: 1 }) == .v0_8_0
}

fn test_linker_and_async_instantiation_keep_native_owners_alive() {
	C.runtime_test_reset()
	mut host := TestBindings{}
	executor := fixture_handle(.executor, 0)
	linked := new_linker(&executor, TestSetup{}, mut host)
	assert linked.kind() == .linker && host.events == ['engine/linker', 'wasi']
	mut store := state()
	component := fixture_handle(.state, 0)
	mut task := instantiate_async(&executor, mut store, .dev, Version{ minor: 8 }, &component, mut host)
	assert task.poll(mut host).state == .pending
	mut ready := task.poll(mut host)
	assert ready.state == .ready
	instance := ready.take()
	assert instance.level == .v0_8_0
	assert host.levels == [.v0_8_0, .v0_8_0]
}

fn test_instantiation_failure_adds_context() {
	C.runtime_test_reset()
	mut host := TestBindings{ outcome: 2 }
	executor := fixture_handle(.executor, 0)
	mut store := state()
	component := fixture_handle(.state, 0)
	mut task := instantiate_async(&executor, mut store, .stable, Version{ minor: 6 }, &component, mut host)
	assert task.poll(mut host).state == .pending
	mut failed := task.poll(mut host)
	assert failed.state == .failed
	error := failed.take_error()
	assert error.debug == 'failed to instantiate wasm extension: instantiate native cause'
}

fn test_old_language_server_uses_config_and_preserves_borrowed_text() {
	C.runtime_test_reset()
	mut host := TestBindings{}
	ext := extension(.v0_0_4)
	mut store := state()
	server := 'rust-analyzer'.to_owned()
	language := 'Rust'.to_owned()
	mut call := ext.call_language_server_command(mut store, &server, &language, resource(), mut host)
	assert call.poll(mut host).state == .pending
	assert call.poll(mut host).state == .ready
	request := &host.requests[0]
	if request is LanguageRequest {
		assert request.legacy_config && request.server == server && request.language == language
	} else {
		assert false
	}
}

fn test_absent_optional_features_do_not_invoke_guest() {
	C.runtime_test_reset()
	mut host := TestBindings{}
	ext := extension(.v0_0_4)
	mut store := state()
	server := 's'
	mut workspace := ext.call_language_server_workspace_configuration(mut store, &server, resource(), mut host)
	mut schemas := ext.call_language_server_initialization_options_schema(mut store, &server, resource(), mut host)
	mut additional := ext.call_language_server_additional_workspace_configuration(mut store, &server, &server, resource(), mut host)
	mut labels := ext.call_labels_for_completions(mut store, &server, [], mut host)
	assert workspace.poll(mut host).state == .ready
	assert schemas.poll(mut host).state == .ready
	assert additional.poll(mut host).state == .ready
	mut output := labels.poll(mut host)
	value := output.take()
	if value is LabelsValue {
		assert value.values.len == 0
	} else {
		assert false
	}
	assert host.operations.len == 0
}

fn test_feature_thresholds_dispatch_additional_configuration_and_schema() {
	C.runtime_test_reset()
	mut host := TestBindings{}
	mut store := state()
	server := 's'
	ext := extension(.v0_4_0)
	mut additional := ext.call_language_server_additional_initialization_options(mut store, &server, &server, resource(), mut host)
	assert additional.poll(mut host).state == .pending
	assert additional.poll(mut host).state == .ready
	newest := extension(.v0_8_0)
	mut schema := newest.call_language_server_workspace_configuration_schema(mut store, &server, resource(), mut host)
	assert schema.poll(mut host).state == .pending
	assert schema.poll(mut host).state == .ready
	assert host.operations == [.additional_initialization_options, .workspace_configuration_schema]
}

fn test_unsupported_calls_keep_distinct_error_messages() {
	C.runtime_test_reset()
	mut host := TestBindings{}
	ext := extension(.v0_0_6)
	mut store := state()
	command := api.SlashCommand{ name: 'x' }
	arguments := ['a']
	mut slash := ext.call_run_slash_command(mut store, &command, &arguments, [], mut host)
	mut result := slash.poll(mut host)
	assert result.state == .trap && result.message == '`run_slash_command` not available prior to v0.1.0'
	mut docs := ext.call_suggest_docs_packages(mut store, &arguments[0], mut host)
	assert docs.poll(mut host).message == '`suggest_docs_packages` not available prior to v0.1.0'
	mut context := ext.call_context_server_configuration(mut store, arc.new('c'.to_owned()), resource(), mut host)
	assert context.poll(mut host).message == '`context_server_configuration` not available prior to v0.5.0'
	assert host.operations.len == 0
}

fn test_guest_failure_remains_inner_but_dap_failure_becomes_trap() {
	C.runtime_test_reset()
	mut host := TestBindings{ outcome: 3 }
	ext := extension(.v0_6_0)
	mut store := state()
	server := 'server'
	mut ordinary := ext.call_language_server_command(mut store, &server, &server, resource(), mut host)
	assert ordinary.poll(mut host).state == .pending
	assert ordinary.poll(mut host).state == .failed
	mut dap := ext.call_dap_request_kind(mut store, arc.new('adapter'.to_owned()), api.JsonValue{ encoded: '{}' }, mut host)
	assert dap.poll(mut host).state == .pending
	result := dap.poll(mut host)
	assert result.state == .trap && result.message == '"guest \\"failure\\""'.replace('\\\\', '\\')
}

fn test_outer_trap_is_not_demoted_to_guest_failure() {
	C.runtime_test_reset()
	mut host := TestBindings{ outcome: 2 }
	ext := extension(.v0_1_0)
	mut store := state()
	mut call := ext.call_init_extension(mut store, mut host)
	assert call.poll(mut host).state == .pending
	result := call.poll(mut host)
	assert result.state == .trap && result.message == 'outer trap'
}

fn test_dap_invalid_json_and_missing_resolved_command_fail_before_guest_call() {
	C.runtime_test_reset()
	mut host := TestBindings{ bad_json: true }
	ext := extension(.v0_6_0)
	mut store := state()
	mut invalid := ext.call_dap_request_kind(mut store, arc.new('a'.to_owned()), api.JsonValue{}, mut host)
	assert invalid.poll(mut host).message == 'Adapter config is not a valid JSON: encode failed'
	mut command := ext.call_run_dap_locator(mut store, 'locator', api.SpawnInTerminal{}, mut host)
	assert command.poll(mut host).message == 'missing command'
	assert host.operations.len == 0
}

fn test_dap_scenario_conversion_and_optional_none() {
	C.runtime_test_reset()
	mut host := TestBindings{ outcome: 4 }
	ext := extension(.v0_8_0)
	mut store := state()
	mut task := ext.call_dap_config_to_scenario(mut store, api.ZedDebugConfig{ request: api.NativeAttachRequest{} }, mut host)
	assert task.poll(mut host).state == .pending
	mut response := task.poll(mut host)
	value := response.take()
	if value is ScenarioValue {
		assert value.value.config.encoded == '{}' && value.value.label == 'test'
	} else {
		assert false
	}
	host.outcome = 5
	mut locator := ext.call_dap_locator_create_scenario(mut store, 'l', api.NativeBuildTaskTemplate{}, 'resolved', 'a', mut host)
	assert locator.poll(mut host).state == .pending
	mut empty := locator.poll(mut host)
	optional := empty.take()
	if optional is OptionalScenarioValue {
		assert optional.values.len == 0
	} else {
		assert false
	}
}

fn test_dap_scenario_parse_failure_and_request_conversion() {
	C.runtime_test_reset()
	mut host := TestBindings{ outcome: 7 }
	ext := extension(.v0_6_0)
	mut store := state()
	mut task := ext.call_dap_config_to_scenario(mut store, api.ZedDebugConfig{ request: api.NativeAttachRequest{} }, mut host)
	assert task.poll(mut host).state == .pending
	assert task.poll(mut host).state == .trap
	host.outcome = 6
	mut locator := ext.call_run_dap_locator(mut store, 'l', api.SpawnInTerminal{ command: 'build' }, mut host)
	assert locator.poll(mut host).state == .pending
	mut result := locator.poll(mut host)
	value := result.take()
	if value is DebugRequestValue {
		if value.value is api.NativeAttachRequest {
			assert value.value.process_id or { 0 } == 42
		} else {
			assert false
		}
	} else {
		assert false
	}
}

fn test_cancel_pending_call_releases_native_future() {
	C.runtime_test_reset()
	mut host := TestBindings{ outcome: 0 }
	ext := extension(.v0_8_0)
	mut store := state()
	mut call := ext.call_init_extension(mut store, mut host)
	assert call.poll(mut host).state == .pending
	drop_owned(call)
	assert C.runtime_test_cancelled() == 1
	assert C.runtime_test_live() == 2
}

fn test_shared_name_capture_lives_until_completion_or_cancellation() {
 C.runtime_test_reset()
 mut host := TestBindings{}
 ext := extension(.v0_8_0)
 mut store := state()
 name := arc.new('context-server'.to_owned())
 weak := name.downgrade()
 mut call := ext.call_context_server_command(mut store, name, resource(), mut host)
 assert shared_text_alive(&weak)
 assert C.wit_store_busy(store.native.id()) == 1
 assert call.poll(mut host).state == .pending
 assert shared_text_alive(&weak)
 assert C.wit_store_busy(store.native.id()) == 1
 assert call.poll(mut host).state == .ready
 assert !shared_text_alive(&weak)
 assert C.wit_store_busy(store.native.id()) == 0
 host.outcome = 0
 adapter := arc.new('debug-adapter'.to_owned())
 adapter_weak := adapter.downgrade()
 mut pending := ext.call_dap_request_kind(mut store, adapter, api.JsonValue{encoded: '{}'}, mut host)
 assert pending.poll(mut host).state == .pending
 assert shared_text_alive(&adapter_weak)
 assert C.wit_store_busy(store.native.id()) == 1
 drop_owned(pending)
 assert !shared_text_alive(&adapter_weak)
 assert C.wit_store_busy(store.native.id()) == 0
}

fn shared_text_alive(weak &arc.Weak[string]) bool {
 mut value := weak.upgrade() or { return false }
 value.drop()
 return true
}
