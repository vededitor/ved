// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhost

import modules.extensions.wasmhostv080 as api
import modules.extensions.wasmwit as wit

fn command_result(value &wit.Value, mut _ wit.Bindings) !api.NativeCommand {
	if value is wit.CommandValue { return api.command_to_native(value.value.clone()) }
	return error('unexpected command result from WIT')
}

fn text_result(value &wit.Value, mut _ wit.Bindings) !OptionalText {
	if value is wit.TextValue {
		if text := value.value { return OptionalText{ values: [text.clone()] } }
		return OptionalText{}
	}
	return error('unexpected optional text result from WIT')
}

fn labels_result(value &wit.Value, mut _ wit.Bindings) ![]OptionalCodeLabel {
	if value is wit.LabelsValue {
		mut labels := []OptionalCodeLabel{}
		for i in 0 .. value.values.len {
			assert value.values[i].values.len <= 1
			mut present := []api.NativeCodeLabel{}
			if value.values[i].values.len == 1 {
				present << label_from_borrowed(&value.values[i].values[0])
			}
			labels << OptionalCodeLabel{ values: present }
		}
		return labels
	}
	return error('unexpected label results from WIT')
}

fn label_from_borrowed(value &api.CodeLabel) api.NativeCodeLabel {
	mut spans := []api.NativeCodeLabelSpan{}
	for i in 0 .. value.spans.len { spans << label_span_from_borrowed(&value.spans[i]) }
	return api.NativeCodeLabel{ code: value.code.clone(), spans: spans, filter_range: api.range_to_native(value.filter_range) }
}

fn label_span_from_borrowed(value &api.CodeLabelSpan) api.NativeCodeLabelSpan {
	match value {
		api.CodeRangeSpan {
			return api.NativeCodeRangeSpan{ range: api.range_to_native(value.range) }
		}
		api.CodeLabelSpanLiteral {
			mut highlight := ?string(none)
			if name := value.highlight_name { highlight = name.clone() }
			return api.NativeCodeLabelSpanLiteral{ text: value.text.clone(), highlight_name: highlight }
		}
	}
}

fn arguments_result(value &wit.Value, mut _ wit.Bindings) ![]api.NativeSlashCommandArgumentCompletion {
	if value is wit.ArgumentsValue {
		mut values := []api.NativeSlashCommandArgumentCompletion{}
		for i in 0 .. value.values.len {
			item := &value.values[i]
			values << api.NativeSlashCommandArgumentCompletion{ label: item.label.clone(), new_text: item.new_text.clone(), run_command: item.run_command }
		}
		return values
	}
	return error('unexpected slash argument results from WIT')
}

fn slash_result(value &wit.Value, mut _ wit.Bindings) !api.NativeSlashCommandOutput {
	if value is wit.SlashValue {
		mut sections := []api.NativeSlashCommandOutputSection{}
		for i in 0 .. value.value.sections.len {
			section := &value.value.sections[i]
			sections << api.NativeSlashCommandOutputSection{ range: api.range_to_native(section.range), label: section.label.clone() }
		}
		return api.NativeSlashCommandOutput{ text: value.value.text.clone(), sections: sections }
	}
	return error('unexpected slash command result from WIT')
}

fn configuration_result(value &wit.Value, mut bindings wit.Bindings) !OptionalConfiguration {
	if value is wit.ContextValue {
		assert value.values.len <= 1
		if value.values.len == 0 { return OptionalConfiguration{} }
		item := &value.values[0]
		configuration := api.context_server_configuration_to_native(api.ContextServerConfiguration{
			installation_instructions: item.installation_instructions.clone()
			settings_schema:           item.settings_schema.clone()
			default_settings:          item.default_settings.clone()
		}, mut bindings)!
		return OptionalConfiguration{ values: [configuration] }
	}
	return error('unexpected context-server configuration from WIT')
}

fn packages_result(value &wit.Value, mut _ wit.Bindings) ![]string {
	if value is wit.PackagesValue { return value.values.clone() }
	return error('unexpected documentation packages from WIT')
}

fn unit_result(value &wit.Value, mut _ wit.Bindings) !api.Unit {
	if value is api.Unit { return api.Unit{} }
	return error('unexpected unit result from WIT')
}

fn debug_binary_result(value &wit.Value, mut bindings wit.Bindings) !api.NativeDebugAdapterBinary {
	if value is wit.DebugBinaryValue {
		return api.debug_adapter_binary_to_native(copy_debug_binary(&value.value), mut bindings)
	}
	return error('unexpected debug-adapter binary from WIT')
}

fn copy_debug_binary(value &api.DebugAdapterBinary) api.DebugAdapterBinary {
	mut command := ?string(none)
	if text := value.command { command = text.clone() }
	mut cwd := ?string(none)
	if text := value.cwd { cwd = text.clone() }
	return api.DebugAdapterBinary{
		command:      command
		arguments:    value.arguments.clone()
		envs:         value.envs.clone()
		cwd:          cwd
		connection:   value.connection
		request_args: api.StartDebuggingRequestArguments{ configuration: value.request_args.configuration.clone(), request: value.request_args.request }
	}
}

fn debug_kind_result(value &wit.Value, mut _ wit.Bindings) !api.NativeStartDebugRequest {
	if value is wit.DebugKindValue { return api.start_debug_request_to_native(value.value) }
	return error('unexpected debug request kind from WIT')
}

fn scenario_result(value &wit.Value, mut _ wit.Bindings) !api.NativeDebugScenario {
	if value is wit.ScenarioValue { return copy_native_scenario(&value.value) }
	return error('unexpected debug scenario from WIT')
}

fn optional_scenario_result(value &wit.Value, mut _ wit.Bindings) !OptionalScenario {
	if value is wit.OptionalScenarioValue {
		assert value.values.len <= 1
		if value.values.len == 0 { return OptionalScenario{} }
		return OptionalScenario{ values: [copy_native_scenario(&value.values[0])] }
	}
	return error('unexpected optional debug scenario from WIT')
}

fn copy_native_scenario(value &api.NativeDebugScenario) api.NativeDebugScenario {
	mut build := ?api.NativeBuildTaskDefinition(none)
	if definition := value.build { build = copy_native_build(&definition) }
	return api.NativeDebugScenario{ adapter: value.adapter.clone(), label: value.label.clone(), build: build, config: value.config.clone(), tcp_connection: value.tcp_connection }
}

fn copy_native_build(value &api.NativeBuildTaskDefinition) api.NativeBuildTaskDefinition {
	match value {
		api.NativeBuildTaskByName { return api.NativeBuildTaskByName{ name: value.name.clone() } }
		api.NativeBuildTaskTemplatePayload {
			mut locator := ?string(none)
			if name := value.locator_name { locator = name.clone() }
			return api.NativeBuildTaskTemplatePayload{ task_template: copy_native_template(&value.task_template), locator_name: locator }
		}
	}
}

fn copy_native_template(value &api.NativeBuildTaskTemplate) api.NativeBuildTaskTemplate {
	mut cwd := ?string(none)
	if text := value.cwd { cwd = text.clone() }
	return api.NativeBuildTaskTemplate{
		label:                 value.label.clone()
		command:               value.command.clone()
		args:                  value.args.clone()
		env:                   value.env.clone()
		cwd:                   cwd
		use_new_terminal:      value.use_new_terminal
		allow_concurrent_runs: value.allow_concurrent_runs
		reveal:                value.reveal
		reveal_target:         value.reveal_target
		hide:                  value.hide
		tags:                  value.tags.clone()
		shell:                 api.TaskShell{ kind: value.shell.kind, program: value.shell.program.clone(), arguments: value.shell.arguments.clone(), title_override: copy_shell_title(&value.shell) }
		show_summary:          value.show_summary
		show_command:          value.show_command
		save:                  value.save
		hooks:                 value.hooks.clone()
	}
}

fn debug_request_result(value &wit.Value, mut _ wit.Bindings) !api.NativeDebugRequest {
	if value is wit.DebugRequestValue { return copy_native_debug_request(&value.value) }
	return error('unexpected debug request from WIT')
}

fn copy_native_debug_request(value &api.NativeDebugRequest) api.NativeDebugRequest {
	match value {
		api.NativeAttachRequest { return api.NativeAttachRequest{ process_id: value.process_id } }
		api.NativeLaunchRequest {
			mut cwd := ?api.NativePath(none)
			if path := value.cwd { cwd = path.clone() }
			return api.NativeLaunchRequest{ program: value.program.clone(), cwd: cwd, args: value.args.clone(), env: value.env.clone() }
		}
	}
}

fn copy_shell_title(value &api.TaskShell) ?string {
	if text := value.title_override { return text.clone() }
	return none
}
