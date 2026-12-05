// SPDX-License-Identifier: GPL-3.0-or-later
// Complete From/TryFrom conversions from since_v0_8_0.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb.
module wasmhostv080

pub fn range_to_native(value Range) NativeRange {
	return NativeRange{ start: u64(value.start), end: u64(value.end) }
}

pub fn command_to_native(value Command) NativeCommand {
	return NativeCommand{ command: native_path(value.command), args: value.args, env: value.env }
}

pub fn start_debug_request_to_native(value StartDebugRequest) NativeStartDebugRequest {
	return match value {
		.launch { NativeStartDebugRequest.launch }
		.attach { NativeStartDebugRequest.attach }
	}
}

pub fn start_debug_arguments_to_native(value StartDebuggingRequestArguments, mut codec JsonCodec) !NativeStartDebuggingRequestArguments {
	return start_debug_arguments_from_borrowed(&value, mut codec)
}

fn start_debug_arguments_from_borrowed(value &StartDebuggingRequestArguments, mut codec JsonCodec) !NativeStartDebuggingRequestArguments {
	configuration := codec.parse_json(&value.configuration)!
	return NativeStartDebuggingRequestArguments{ configuration: configuration, request: start_debug_request_to_native(value.request) }
}

pub fn ip_to_native(value IpAddress) NativeIpAddress {
	return match value.family {
		.ipv4 { NativeIpAddress{ family: .ipv4, ipv4: value.ipv4 } }
		.ipv6 { NativeIpAddress{ family: .ipv6, ipv6: value.ipv6 } }
	}
}

pub fn ip_from_native(value NativeIpAddress) IpAddress {
	return match value.family {
		.ipv4 { IpAddress{ family: .ipv4, ipv4: value.ipv4 } }
		.ipv6 { IpAddress{ family: .ipv6, ipv6: value.ipv6 } }
	}
}

pub fn tcp_arguments_to_native(value TcpArguments) NativeTcpArguments {
	return NativeTcpArguments{ host: ip_to_native(value.host), port: value.port, timeout: value.timeout, stdio_proxy: none }
}

// The host's resolve-tcp-template method constructs this inverse projection.
pub fn tcp_arguments_from_native(value NativeTcpArguments) TcpArguments {
	return TcpArguments{ host: ip_from_native(value.host), port: value.port, timeout: value.timeout }
}

pub fn tcp_template_from_native(value NativeTcpArgumentsTemplate) TcpArgumentsTemplate {
	mut host := ?IpAddress(none)
	if native := value.host { host = ip_from_native(native) }
	return TcpArgumentsTemplate{ host: host, port: value.port, timeout: value.timeout }
}

pub fn tcp_template_to_native(value TcpArgumentsTemplate) NativeTcpArgumentsTemplate {
	mut host := ?NativeIpAddress(none)
	if ip := value.host { host = ip_to_native(ip) }
	return NativeTcpArgumentsTemplate{ host: host, port: value.port, timeout: value.timeout }
}

pub fn debug_task_definition_from_native(value NativeDebugTaskDefinition, mut codec JsonCodec) !DebugTaskDefinition {
	return debug_task_definition_from_borrowed(&value, mut codec)
}

fn debug_task_definition_from_borrowed(value &NativeDebugTaskDefinition, mut codec JsonCodec) !DebugTaskDefinition {
	mut tcp := ?TcpArgumentsTemplate(none)
	if connection := value.tcp_connection { tcp = tcp_template_from_native(connection) }
	config := codec.stringify_json(&value.config)
	return DebugTaskDefinition{ label: value.label.clone(), adapter: value.adapter.clone(), config: config, tcp_connection: tcp }
}

pub fn debug_request_from_native(value NativeDebugRequest) DebugRequest {
	return debug_request_from_borrowed(&value)
}

fn debug_request_from_borrowed(value &NativeDebugRequest) DebugRequest {
	return match value {
		NativeLaunchRequest { launch_request_from_borrowed(value) }
		NativeAttachRequest { attach_request_from_native(value) }
	}
}

pub fn debug_request_to_native(value DebugRequest) NativeDebugRequest {
	return debug_request_to_native_borrowed(&value)
}

fn debug_request_to_native_borrowed(value &DebugRequest) NativeDebugRequest {
	return match value {
		LaunchRequest { launch_request_to_native_borrowed(value) }
		AttachRequest { attach_request_to_native(value) }
	}
}

pub fn launch_request_from_native(value NativeLaunchRequest) LaunchRequest {
	return launch_request_from_borrowed(&value)
}

fn launch_request_from_borrowed(value &NativeLaunchRequest) LaunchRequest {
	mut cwd := ?string(none)
	if path := value.cwd { cwd = path.to_string_lossy() }
	return LaunchRequest{ program: value.program.clone(), cwd: cwd, args: value.args.clone(), envs: environment_to_list(&value.env) }
}

pub fn attach_request_from_native(value NativeAttachRequest) AttachRequest {
	return AttachRequest{ process_id: value.process_id }
}

pub fn launch_request_to_native(value LaunchRequest) NativeLaunchRequest {
	return launch_request_to_native_borrowed(&value)
}

fn launch_request_to_native_borrowed(value &LaunchRequest) NativeLaunchRequest {
	mut cwd := ?NativePath(none)
	if path := value.cwd { cwd = native_path(path.clone()) }
	return NativeLaunchRequest{ program: value.program.clone(), cwd: cwd, args: value.args.clone(), env: environment_to_map(&value.envs) }
}

pub fn attach_request_to_native(value AttachRequest) NativeAttachRequest {
	return NativeAttachRequest{ process_id: value.process_id }
}

pub fn debug_config_from_native(value ZedDebugConfig) DebugConfig {
	return debug_config_from_borrowed(&value)
}

fn debug_config_from_borrowed(value &ZedDebugConfig) DebugConfig {
	return DebugConfig{ label: value.label.clone(), adapter: value.adapter.clone(), request: debug_request_from_borrowed(&value.request), stop_on_entry: value.stop_on_entry }
}

pub fn debug_adapter_binary_to_native(value DebugAdapterBinary, mut codec JsonCodec) !NativeDebugAdapterBinary {
	return debug_adapter_binary_from_borrowed(&value, mut codec)
}

fn debug_adapter_binary_from_borrowed(value &DebugAdapterBinary, mut codec JsonCodec) !NativeDebugAdapterBinary {
	mut cwd := ?NativePath(none)
	if path := value.cwd { cwd = native_path(path.clone()) }
	mut connection := ?NativeTcpArguments(none)
	if tcp := value.connection { connection = tcp_arguments_to_native(tcp) }
	mut command := ?string(none)
	if text := value.command { command = text.clone() }
	request := start_debug_arguments_from_borrowed(&value.request_args, mut codec)!
	return NativeDebugAdapterBinary{ command: command, arguments: value.arguments.clone(), envs: environment_to_map(&value.envs), cwd: cwd, connection: connection, request_args: request }
}

pub fn build_definition_to_native(value BuildTaskDefinition) NativeBuildTaskDefinition {
	return build_definition_to_native_borrowed(&value)
}

fn build_definition_to_native_borrowed(value &BuildTaskDefinition) NativeBuildTaskDefinition {
	return match value {
		BuildTaskByName { NativeBuildTaskByName{ name: value.name.clone() } }
		BuildTaskTemplatePayload { build_payload_to_native_borrowed(value) }
	}
}

fn build_payload_to_native_borrowed(value &BuildTaskTemplatePayload) NativeBuildTaskTemplatePayload {
	mut locator := ?string(none)
	if text := value.locator_name { locator = text.clone() }
	return NativeBuildTaskTemplatePayload{ task_template: build_template_to_native_borrowed(&value.template), locator_name: locator }
}

pub fn build_definition_from_native(value NativeBuildTaskDefinition) BuildTaskDefinition {
	return build_definition_from_borrowed(&value)
}

fn build_definition_from_borrowed(value &NativeBuildTaskDefinition) BuildTaskDefinition {
	return match value {
		NativeBuildTaskByName { BuildTaskByName{ name: value.name.clone() } }
		NativeBuildTaskTemplatePayload { build_payload_from_borrowed(value) }
	}
}

fn build_payload_from_borrowed(value &NativeBuildTaskTemplatePayload) BuildTaskTemplatePayload {
	mut locator := ?string(none)
	if text := value.locator_name { locator = text.clone() }
	return BuildTaskTemplatePayload{ template: build_template_from_borrowed(&value.task_template), locator_name: locator }
}

pub fn build_template_to_native(value BuildTaskTemplate) NativeBuildTaskTemplate {
	return build_template_to_native_borrowed(&value)
}

fn build_template_to_native_borrowed(value &BuildTaskTemplate) NativeBuildTaskTemplate {
	mut cwd := ?string(none)
	if text := value.cwd { cwd = text.clone() }
	return NativeBuildTaskTemplate{ label: value.label.clone(), command: value.command.clone(), args: value.args.clone(), env: environment_to_map(&value.env), cwd: cwd }
}

pub fn build_template_from_native(value NativeBuildTaskTemplate) BuildTaskTemplate {
	return build_template_from_borrowed(&value)
}

fn build_template_from_borrowed(value &NativeBuildTaskTemplate) BuildTaskTemplate {
	mut cwd := ?string(none)
	if text := value.cwd { cwd = text.clone() }
	return BuildTaskTemplate{ label: value.label.clone(), command: value.command.clone(), args: value.args.clone(), env: environment_to_list(&value.env), cwd: cwd }
}

pub fn debug_scenario_to_native(value DebugScenario, mut codec JsonCodec) !NativeDebugScenario {
	return debug_scenario_to_native_borrowed(&value, mut codec)
}

fn debug_scenario_to_native_borrowed(value &DebugScenario, mut codec JsonCodec) !NativeDebugScenario {
	mut build := ?NativeBuildTaskDefinition(none)
	if definition := value.build { build = build_definition_to_native_borrowed(&definition) }
	config := codec.parse_json(&value.config)!
	mut tcp := ?NativeTcpArgumentsTemplate(none)
	if connection := value.tcp_connection { tcp = tcp_template_to_native(connection) }
	return NativeDebugScenario{ adapter: value.adapter.clone(), label: value.label.clone(), build: build, config: config, tcp_connection: tcp }
}

pub fn debug_scenario_from_native(value NativeDebugScenario, mut codec JsonCodec) DebugScenario {
	return debug_scenario_from_borrowed(&value, mut codec)
}

fn debug_scenario_from_borrowed(value &NativeDebugScenario, mut codec JsonCodec) DebugScenario {
	mut build := ?BuildTaskDefinition(none)
	if definition := value.build { build = build_definition_from_borrowed(&definition) }
	mut tcp := ?TcpArgumentsTemplate(none)
	if connection := value.tcp_connection { tcp = tcp_template_from_native(connection) }
	config := codec.stringify_json(&value.config)
	return DebugScenario{ adapter: value.adapter.clone(), label: value.label.clone(), build: build, config: config, tcp_connection: tcp }
}

pub fn resolved_task_from_native(value SpawnInTerminal) !ResolvedTask {
	return resolved_task_from_borrowed(&value)
}

fn resolved_task_from_borrowed(value &SpawnInTerminal) !ResolvedTask {
	command := value.command or { return error('missing command') }
	mut cwd := ?string(none)
	if path := value.cwd {
		text := path.to_string_lossy()
		$if windows {
			cwd = text.replace('\\', '/')
		} $else {
			cwd = text
		}
	}
	return ResolvedTask{ label: value.label.clone(), command: command.clone(), args: value.args.clone(), env: environment_to_list(&value.env), cwd: cwd }
}

pub fn code_label_to_native(value CodeLabel) NativeCodeLabel {
	return code_label_from_borrowed(&value)
}

fn code_label_from_borrowed(value &CodeLabel) NativeCodeLabel {
	mut converted := []NativeCodeLabelSpan{}
	for i in 0 .. value.spans.len { converted << code_label_span_from_borrowed(&value.spans[i]) }
	return NativeCodeLabel{ code: value.code.clone(), spans: converted, filter_range: range_to_native(value.filter_range) }
}

pub fn code_label_span_to_native(value CodeLabelSpan) NativeCodeLabelSpan {
	return code_label_span_from_borrowed(&value)
}

fn code_label_span_from_borrowed(value &CodeLabelSpan) NativeCodeLabelSpan {
	return match value {
		CodeRangeSpan { NativeCodeRangeSpan{ range: range_to_native(value.range) } }
		CodeLabelSpanLiteral { code_label_literal_from_borrowed(value) }
	}
}

pub fn code_label_literal_to_native(value CodeLabelSpanLiteral) NativeCodeLabelSpanLiteral {
	return code_label_literal_from_borrowed(&value)
}

fn code_label_literal_from_borrowed(value &CodeLabelSpanLiteral) NativeCodeLabelSpanLiteral {
	mut highlight := ?string(none)
	if text := value.highlight_name { highlight = text.clone() }
	return NativeCodeLabelSpanLiteral{ text: value.text.clone(), highlight_name: highlight }
}

pub fn completion_from_native(value NativeCompletion) Completion {
	return completion_from_borrowed(&value)
}

fn completion_from_borrowed(value &NativeCompletion) Completion {
	mut details := ?CompletionLabelDetails(none)
	if label_details := value.label_details {
		details = completion_label_details_from_borrowed(&label_details)
	}
	mut kind := ?CompletionKind(none)
	if item_kind := value.kind { kind = completion_kind_from_native(item_kind) }
	mut format := ?InsertTextFormat(none)
	if insert_text := value.insert_text_format {
		format = insert_text_format_from_native(insert_text)
	}
	mut detail := ?string(none)
	if text := value.detail { detail = text.clone() }
	return Completion{ label: value.label.clone(), label_details: details, detail: detail, kind: kind, insert_text_format: format }
}

pub fn completion_label_details_from_native(value NativeCompletionLabelDetails) CompletionLabelDetails {
	return completion_label_details_from_borrowed(&value)
}

fn completion_label_details_from_borrowed(value &NativeCompletionLabelDetails) CompletionLabelDetails {
	mut detail := ?string(none)
	if text := value.detail { detail = text.clone() }
	mut description := ?string(none)
	if text := value.description { description = text.clone() }
	return CompletionLabelDetails{ detail: detail, description: description }
}

pub fn completion_kind_from_native(value NativeCompletionKind) CompletionKind {
	tag := match value.tag {
		.text { CompletionTag.text }
		.method { CompletionTag.method }
		.function_ { CompletionTag.function_ }
		.constructor { CompletionTag.constructor }
		.field { CompletionTag.field }
		.variable { CompletionTag.variable }
		.class_ { CompletionTag.class_ }
		.interface_ { CompletionTag.interface_ }
		.module_ { CompletionTag.module_ }
		.property { CompletionTag.property }
		.unit { CompletionTag.unit }
		.value { CompletionTag.value }
		.enum_ { CompletionTag.enum_ }
		.keyword { CompletionTag.keyword }
		.snippet { CompletionTag.snippet }
		.color { CompletionTag.color }
		.file { CompletionTag.file }
		.reference { CompletionTag.reference }
		.folder { CompletionTag.folder }
		.enum_member { CompletionTag.enum_member }
		.constant { CompletionTag.constant }
		.struct_ { CompletionTag.struct_ }
		.event { CompletionTag.event }
		.operator_ { CompletionTag.operator_ }
		.type_parameter { CompletionTag.type_parameter }
		.other { CompletionTag.other }
	}
	return CompletionKind{ tag: tag, other: if value.tag == .other { value.other } else { 0 } }
}

pub fn insert_text_format_from_native(value NativeInsertTextFormat) InsertTextFormat {
	return match value.tag {
		.plain_text { InsertTextFormat{ tag: .plain_text } }
		.snippet { InsertTextFormat{ tag: .snippet } }
		.other { InsertTextFormat{ tag: .other, other: value.other } }
	}
}

pub fn symbol_from_native(value NativeSymbol) Symbol {
	return symbol_from_borrowed(&value)
}

fn symbol_from_borrowed(value &NativeSymbol) Symbol {
	mut container := ?string(none)
	if text := value.container_name { container = text.clone() }
	return Symbol{ kind: symbol_kind_from_native(value.kind), name: value.name.clone(), container_name: container }
}

pub fn symbol_kind_from_native(value NativeSymbolKind) SymbolKind {
	tag := match value.tag {
		.file { SymbolTag.file }
		.module_ { SymbolTag.module_ }
		.namespace { SymbolTag.namespace }
		.package_ { SymbolTag.package_ }
		.class_ { SymbolTag.class_ }
		.method { SymbolTag.method }
		.property { SymbolTag.property }
		.field { SymbolTag.field }
		.constructor { SymbolTag.constructor }
		.enum_ { SymbolTag.enum_ }
		.interface_ { SymbolTag.interface_ }
		.function_ { SymbolTag.function_ }
		.variable { SymbolTag.variable }
		.constant { SymbolTag.constant }
		.string_ { SymbolTag.string_ }
		.number { SymbolTag.number }
		.boolean { SymbolTag.boolean }
		.array { SymbolTag.array }
		.object { SymbolTag.object }
		.key { SymbolTag.key }
		.null_ { SymbolTag.null_ }
		.enum_member { SymbolTag.enum_member }
		.struct_ { SymbolTag.struct_ }
		.event { SymbolTag.event }
		.operator_ { SymbolTag.operator_ }
		.type_parameter { SymbolTag.type_parameter }
		.other { SymbolTag.other }
	}
	return SymbolKind{ tag: tag, other: if value.tag == .other { value.other } else { 0 } }
}

pub fn slash_command_from_native(value NativeSlashCommand) SlashCommand {
	return SlashCommand{ name: value.name, description: value.description, tooltip_text: value.tooltip_text, requires_argument: value.requires_argument }
}

pub fn slash_output_to_native(value SlashCommandOutput) NativeSlashCommandOutput {
	mut sections := OwnedSlashSections{ values: value.sections }
	defer { sections.drop() }
	mut output := []NativeSlashCommandOutputSection{}
	for sections.values.len > 0 { output << slash_section_to_native(sections.values.pop_left()) }
	return NativeSlashCommandOutput{ text: value.text, sections: output }
}

struct OwnedSlashSections implements Owned, Drop {
mut:
	values []SlashCommandOutputSection
}

fn (mut owner OwnedSlashSections) drop() { owner.values = []SlashCommandOutputSection{} }

pub fn slash_section_to_native(value SlashCommandOutputSection) NativeSlashCommandOutputSection {
	return NativeSlashCommandOutputSection{ range: range_to_native(value.range), label: value.label }
}

pub fn slash_argument_to_native(value SlashCommandArgumentCompletion) NativeSlashCommandArgumentCompletion {
	return NativeSlashCommandArgumentCompletion{ label: value.label, new_text: value.new_text, run_command: value.run_command }
}

pub fn context_server_configuration_to_native(value ContextServerConfiguration, mut codec JsonCodec) !NativeContextServerConfiguration {
	return context_server_configuration_from_borrowed(&value, mut codec)
}

fn context_server_configuration_from_borrowed(value &ContextServerConfiguration, mut codec JsonCodec) !NativeContextServerConfiguration {
	schema := codec.parse_json(&value.settings_schema) or {
		return codec.with_error_context(failure_from(err), 'Failed to parse settings_schema')
	}
	return NativeContextServerConfiguration{ installation_instructions: value.installation_instructions.clone(), default_settings: value.default_settings.clone(), settings_schema: schema }
}

pub fn method_name(value HttpMethod) string {
	return match value {
		.get { 'GET' }
		.post { 'POST' }
		.put { 'PUT' }
		.delete { 'DELETE' }
		.head { 'HEAD' }
		.options { 'OPTIONS' }
		.patch { 'PATCH' }
	}
}

pub fn github_release_from_native(value NativeGithubRelease) GithubRelease {
	return github_release_from_borrowed(&value)
}

fn github_release_from_borrowed(value &NativeGithubRelease) GithubRelease {
	mut output := []GithubReleaseAsset{cap: value.assets.len}
	for i in 0 .. value.assets.len {
		output << github_asset_from_borrowed(&value.assets[i])
	}
	return GithubRelease{ version: value.tag_name.clone(), assets: output }
}

pub fn github_asset_from_native(value NativeGithubReleaseAsset) GithubReleaseAsset {
	return github_asset_from_borrowed(&value)
}

fn github_asset_from_borrowed(value &NativeGithubReleaseAsset) GithubReleaseAsset {
	mut digest := ?string(none)
	if text := value.digest { digest = text.clone() }
	return GithubReleaseAsset{ name: value.name.clone(), download_url: value.browser_download_url.clone(), digest: digest }
}

pub fn process_output_from_native(value NativeProcessOutput) ProcessOutput {
	return process_output_from_borrowed(&value)
}

fn process_output_from_borrowed(value &NativeProcessOutput) ProcessOutput {
	return ProcessOutput{ status: value.status, stdout: value.stdout.clone(), stderr: value.stderr.clone() }
}

fn environment_to_map(values &[]EnvVar) map[string]string {
	mut output := map[string]string{}
	for i in 0 .. values.len {
		output[values[i].key] = values[i].value.clone()
	}
	return output
}

fn environment_to_list(values &map[string]string) []EnvVar {
	mut output := []EnvVar{}
	for key, value in *values { output << EnvVar{ key: key.clone(), value: value.clone() } }
	return output
}

pub fn native_path(text string) NativePath { return NativePath{ bytes: text.bytes() } }

pub fn (path &NativePath) to_string_lossy() string {
	mut output := []u8{}
	mut offset := 0
	for offset < path.bytes.len {
		first := path.bytes[offset]
		if first < 0x80 {
			output << first
			offset++
			continue
		}
		$if windows {
			if offset + 2 < path.bytes.len && first == 0xed && path.bytes[offset + 1] >= 0xa0 && path.bytes[offset + 1] <= 0xbf && path.bytes[offset + 2] >= 0x80 && path.bytes[offset + 2] <= 0xbf {
				output << [u8(0xef), 0xbf, 0xbd]
				offset += 3
				continue
			}
		}
		width := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			0
		}
		if width == 0 {
			output << [u8(0xef), 0xbf, 0xbd]
			offset++
			continue
		}
		mut valid := 1
		for valid < width && offset + valid < path.bytes.len {
			byte := path.bytes[offset + valid]
			mut lower := u8(0x80)
			mut upper := u8(0xbf)
			if valid == 1 {
				if first == 0xe0 {
					lower = 0xa0
				} else if first == 0xed {
					upper = 0x9f
				} else if first == 0xf0 {
					lower = 0x90
				} else if first == 0xf4 {
					upper = 0x8f
				}
			}
			if byte < lower || byte > upper { break }
			valid++
		}
		if valid == width {
			for i in 0 .. width { output << path.bytes[offset + i] }
		} else {
			output << [u8(0xef), 0xbf, 0xbd]
		}
		offset += valid
	}
	return output.bytestr()
}
