// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/extension_host/src/wasm_host/wit/since_v0_6_0.rs.
module wasmhostv060


pub fn code_label_span_literal_to_latest(value CodeLabelSpanLiteral) LatestCodeLabelSpanLiteral {
 return LatestCodeLabelSpanLiteral{
  text: value.text.clone()
  highlight_name: if text:=value.highlight_name { ?string(text.clone()) } else { none }
 }
}

pub fn code_label_span_literal_from_latest(value LatestCodeLabelSpanLiteral) CodeLabelSpanLiteral {
 return CodeLabelSpanLiteral{
  text: value.text.clone()
  highlight_name: if text:=value.highlight_name { ?string(text.clone()) } else { none }
 }
}

pub fn code_range_span_to_latest(value CodeRangeSpan) LatestCodeRangeSpan {
 return LatestCodeRangeSpan{
  range: value.range
 }
}

pub fn code_range_span_from_latest(value LatestCodeRangeSpan) CodeRangeSpan {
 return CodeRangeSpan{
  range: value.range
 }
}

pub fn code_label_to_latest(value CodeLabel) LatestCodeLabel {
 return LatestCodeLabel{
  code: value.code.clone()
  spans: value.spans.map(code_label_span_to_latest(it.clone()))
  filter_range: value.filter_range
 }
}

pub fn code_label_from_latest(value LatestCodeLabel) CodeLabel {
 return CodeLabel{
  code: value.code.clone()
  spans: value.spans.map(code_label_span_from_latest(it.clone()))
  filter_range: value.filter_range
 }
}

pub fn settings_location_to_latest(value SettingsLocation) LatestSettingsLocation {
 return LatestSettingsLocation{
  worktree_id: value.worktree_id
  path: value.path.clone()
 }
}

pub fn settings_location_from_latest(value LatestSettingsLocation) SettingsLocation {
 return SettingsLocation{
  worktree_id: value.worktree_id
  path: value.path.clone()
 }
}

pub fn github_release_asset_to_latest(value GithubReleaseAsset) LatestGithubReleaseAsset {
 return LatestGithubReleaseAsset{
  name: value.name.clone()
  download_url: value.download_url.clone()
 }
}

pub fn github_release_asset_from_latest(value LatestGithubReleaseAsset) GithubReleaseAsset {
 return GithubReleaseAsset{
  name: value.name.clone()
  download_url: value.download_url.clone()
 }
}

pub fn github_release_to_latest(value GithubRelease) LatestGithubRelease {
 return LatestGithubRelease{
  version: value.version.clone()
  assets: value.assets.map(github_release_asset_to_latest(it.clone()))
 }
}

pub fn github_release_from_latest(value LatestGithubRelease) GithubRelease {
 return GithubRelease{
  version: value.version.clone()
  assets: value.assets.map(github_release_asset_from_latest(it.clone()))
 }
}

pub fn completion_label_details_to_latest(value CompletionLabelDetails) LatestCompletionLabelDetails {
 return LatestCompletionLabelDetails{
  detail: if text:=value.detail { ?string(text.clone()) } else { none }
  description: if text:=value.description { ?string(text.clone()) } else { none }
 }
}

pub fn completion_label_details_from_latest(value LatestCompletionLabelDetails) CompletionLabelDetails {
 return CompletionLabelDetails{
  detail: if text:=value.detail { ?string(text.clone()) } else { none }
  description: if text:=value.description { ?string(text.clone()) } else { none }
 }
}

pub fn completion_to_latest(value Completion) LatestCompletion {
 return LatestCompletion{
  label: value.label.clone()
  label_details: if item:=value.label_details { ?LatestCompletionLabelDetails(completion_label_details_to_latest(item.clone())) } else { none }
  detail: if text:=value.detail { ?string(text.clone()) } else { none }
  kind: value.kind
  insert_text_format: value.insert_text_format
 }
}

pub fn completion_from_latest(value LatestCompletion) Completion {
 return Completion{
  label: value.label.clone()
  label_details: if item:=value.label_details { ?CompletionLabelDetails(completion_label_details_from_latest(item.clone())) } else { none }
  detail: if text:=value.detail { ?string(text.clone()) } else { none }
  kind: value.kind
  insert_text_format: value.insert_text_format
 }
}

pub fn symbol_to_latest(value Symbol) LatestSymbol {
 return LatestSymbol{
  name: value.name.clone()
  kind: value.kind
 }
}

pub fn symbol_from_latest(value LatestSymbol) Symbol {
 return Symbol{
  name: value.name.clone()
  kind: value.kind
 }
}

pub fn launch_request_to_latest(value LaunchRequest) LatestLaunchRequest {
 return LatestLaunchRequest{
  program: value.program.clone()
  cwd: if text:=value.cwd { ?string(text.clone()) } else { none }
  args: value.args.clone()
  envs: value.envs.clone()
 }
}

pub fn launch_request_from_latest(value LatestLaunchRequest) LaunchRequest {
 return LaunchRequest{
  program: value.program.clone()
  cwd: if text:=value.cwd { ?string(text.clone()) } else { none }
  args: value.args.clone()
  envs: value.envs.clone()
 }
}

pub fn attach_request_to_latest(value AttachRequest) LatestAttachRequest {
 return LatestAttachRequest{
  process_id: value.process_id
 }
}

pub fn attach_request_from_latest(value LatestAttachRequest) AttachRequest {
 return AttachRequest{
  process_id: value.process_id
 }
}

pub fn debug_config_to_latest(value DebugConfig) LatestDebugConfig {
 return LatestDebugConfig{
  label: value.label.clone()
  adapter: value.adapter.clone()
  request: debug_request_to_latest(value.request.clone())
  stop_on_entry: value.stop_on_entry
 }
}

pub fn debug_config_from_latest(value LatestDebugConfig) DebugConfig {
 return DebugConfig{
  label: value.label.clone()
  adapter: value.adapter.clone()
  request: debug_request_from_latest(value.request.clone())
  stop_on_entry: value.stop_on_entry
 }
}

pub fn task_template_to_latest(value TaskTemplate) LatestTaskTemplate {
 return LatestTaskTemplate{
  label: value.label.clone()
  command: value.command.clone()
  args: value.args.clone()
  env: value.env.clone()
  cwd: if text:=value.cwd { ?string(text.clone()) } else { none }
 }
}

pub fn task_template_from_latest(value LatestTaskTemplate) TaskTemplate {
 return TaskTemplate{
  label: value.label.clone()
  command: value.command.clone()
  args: value.args.clone()
  env: value.env.clone()
  cwd: if text:=value.cwd { ?string(text.clone()) } else { none }
 }
}

pub fn build_task_by_name_to_latest(value BuildTaskByName) LatestBuildTaskByName {
 return LatestBuildTaskByName{
  name: value.name.clone()
 }
}

pub fn build_task_by_name_from_latest(value LatestBuildTaskByName) BuildTaskByName {
 return BuildTaskByName{
  name: value.name.clone()
 }
}

pub fn build_task_template_payload_to_latest(value BuildTaskTemplatePayload) LatestBuildTaskTemplatePayload {
 return LatestBuildTaskTemplatePayload{
  locator_name: if text:=value.locator_name { ?string(text.clone()) } else { none }
  template: task_template_to_latest(value.template.clone())
 }
}

pub fn build_task_template_payload_from_latest(value LatestBuildTaskTemplatePayload) BuildTaskTemplatePayload {
 return BuildTaskTemplatePayload{
  locator_name: if text:=value.locator_name { ?string(text.clone()) } else { none }
  template: task_template_from_latest(value.template.clone())
 }
}

pub fn debug_scenario_to_latest(value DebugScenario) LatestDebugScenario {
 return LatestDebugScenario{
  label: value.label.clone()
  adapter: value.adapter.clone()
  build: if item:=value.build { ?LatestBuildTaskDefinition(build_task_definition_to_latest(item.clone())) } else { none }
  config: value.config.clone()
  tcp_connection: if item:=value.tcp_connection { ?LatestTcpArgumentsTemplate(tcp_arguments_template_to_latest(item)) } else { none }
 }
}

pub fn debug_scenario_from_latest(value LatestDebugScenario) DebugScenario {
 return DebugScenario{
  label: value.label.clone()
  adapter: value.adapter.clone()
  build: if item:=value.build { ?BuildTaskDefinition(build_task_definition_from_latest(item.clone())) } else { none }
  config: value.config.clone()
  tcp_connection: if item:=value.tcp_connection { ?TcpArgumentsTemplate(tcp_arguments_template_from_latest(item)) } else { none }
 }
}

pub fn debug_task_definition_to_latest(value DebugTaskDefinition) LatestDebugTaskDefinition {
 return LatestDebugTaskDefinition{
  label: value.label.clone()
  adapter: value.adapter.clone()
  config: value.config.clone()
  tcp_connection: if item:=value.tcp_connection { ?LatestTcpArgumentsTemplate(tcp_arguments_template_to_latest(item)) } else { none }
 }
}

pub fn debug_task_definition_from_latest(value LatestDebugTaskDefinition) DebugTaskDefinition {
 return DebugTaskDefinition{
  label: value.label.clone()
  adapter: value.adapter.clone()
  config: value.config.clone()
  tcp_connection: if item:=value.tcp_connection { ?TcpArgumentsTemplate(tcp_arguments_template_from_latest(item)) } else { none }
 }
}

pub fn start_debugging_request_arguments_to_latest(value StartDebuggingRequestArguments) LatestStartDebuggingRequestArguments {
 return LatestStartDebuggingRequestArguments{
  configuration: value.configuration.clone()
  request: value.request
 }
}

pub fn start_debugging_request_arguments_from_latest(value LatestStartDebuggingRequestArguments) StartDebuggingRequestArguments {
 return StartDebuggingRequestArguments{
  configuration: value.configuration.clone()
  request: value.request
 }
}

pub fn debug_adapter_binary_to_latest(value DebugAdapterBinary) LatestDebugAdapterBinary {
 return LatestDebugAdapterBinary{
  command: if text:=value.command { ?string(text.clone()) } else { none }
  arguments: value.arguments.clone()
  envs: value.envs.clone()
  cwd: if text:=value.cwd { ?string(text.clone()) } else { none }
  connection: if item:=value.connection { ?LatestTcpArguments(tcp_arguments_to_latest(item)) } else { none }
  request_args: start_debugging_request_arguments_to_latest(value.request_args.clone())
 }
}

pub fn code_label_span_to_latest(value CodeLabelSpan) LatestCodeLabelSpan {
 return match value {
  CodeLabelSpanLiteral { code_label_span_literal_to_latest((CodeLabelSpanLiteral(value)).clone()) }
  CodeRangeSpan { code_range_span_to_latest((CodeRangeSpan(value)).clone()) }
 }
}

pub fn code_label_span_from_latest(value LatestCodeLabelSpan) CodeLabelSpan {
 return match value {
  LatestCodeLabelSpanLiteral { code_label_span_literal_from_latest((LatestCodeLabelSpanLiteral(value)).clone()) }
  LatestCodeRangeSpan { code_range_span_from_latest((LatestCodeRangeSpan(value)).clone()) }
 }
}

pub fn debug_request_to_latest(value DebugRequest) LatestDebugRequest {
 return match value {
  LaunchRequest { launch_request_to_latest((LaunchRequest(value)).clone()) }
  AttachRequest { attach_request_to_latest((AttachRequest(value)).clone()) }
 }
}

pub fn debug_request_from_latest(value LatestDebugRequest) DebugRequest {
 return match value {
  LatestLaunchRequest { launch_request_from_latest((LatestLaunchRequest(value)).clone()) }
  LatestAttachRequest { attach_request_from_latest((LatestAttachRequest(value)).clone()) }
 }
}

pub fn build_task_definition_to_latest(value BuildTaskDefinition) LatestBuildTaskDefinition {
 return match value {
  BuildTaskByName { build_task_by_name_to_latest((BuildTaskByName(value)).clone()) }
  BuildTaskTemplatePayload { build_task_template_payload_to_latest((BuildTaskTemplatePayload(value)).clone()) }
 }
}

pub fn build_task_definition_from_latest(value LatestBuildTaskDefinition) BuildTaskDefinition {
 return match value {
  LatestBuildTaskByName { build_task_by_name_from_latest((LatestBuildTaskByName(value)).clone()) }
  LatestBuildTaskTemplatePayload { build_task_template_payload_from_latest((LatestBuildTaskTemplatePayload(value)).clone()) }
 }
}

pub fn installation_status_to_latest(value InstallationStatus) LatestInstallationStatus {return LatestInstallationStatus{kind:value.kind,message:value.message}}
pub fn downloaded_file_type_to_latest(value DownloadedFileType) DownloadedFileType { return match value{.gzip{DownloadedFileType.gzip}.gzip_tar{DownloadedFileType.gzip_tar}.zip{DownloadedFileType.zip}.uncompressed{DownloadedFileType.uncompressed}} }
pub fn github_release_options_to_latest(value GithubReleaseOptions) GithubReleaseOptions{return value}
pub fn completion_kind_from_latest(value CompletionKind) CompletionKind { return CompletionKind{tag:value.tag,other:value.other} }
pub fn symbol_kind_from_latest(value SymbolKind) SymbolKind { return SymbolKind{tag:value.tag,other:value.other} }
pub fn insert_text_format_from_latest(value InsertTextFormat) InsertTextFormat { return InsertTextFormat{tag:value.tag,other:value.other} }
pub fn architecture_from_latest(value Architecture) Architecture {return match value{.aarch64{Architecture.aarch64}.x8664{Architecture.x8664}}}
pub fn os_from_latest(value Os) Os {return match value{.linux{Os.linux}.mac{Os.mac}.windows{Os.windows}}}
pub fn start_debug_request_to_latest(value StartDebugRequest) StartDebugRequest {return match value{.launch{StartDebugRequest.launch}.attach{StartDebugRequest.attach}}}
pub fn start_debug_request_from_latest(value StartDebugRequest) StartDebugRequest {return start_debug_request_to_latest(value)}
pub fn ipv4_from_bits(bits u32) IpAddress {return IpAddress{kind:.ipv4,ipv4:[u8(bits>>24),u8(bits>>16),u8(bits>>8),u8(bits)]!}}
pub fn ipv4_to_bits(ip IpAddress) u32 {return (u32(ip.ipv4[0])<<24)|(u32(ip.ipv4[1])<<16)|(u32(ip.ipv4[2])<<8)|u32(ip.ipv4[3])}
pub fn (ip IpAddress) text() string {
 if ip.kind==.ipv4{return '${ip.ipv4[0]}.${ip.ipv4[1]}.${ip.ipv4[2]}.${ip.ipv4[3]}'}
 mut parts:=[]string{}
 for n in ip.ipv6 {parts<<n.hex().trim_left('0')}
 // Canonical IPv6 formatting compresses the first longest run of zero words.
 mut start:=-1;mut length:=0;mut i:=0
 for i<8 {if ip.ipv6[i]!=0{i++;continue};begin:=i;for i<8 && ip.ipv6[i]==0{i++};if i-begin>length{start=begin;length=i-begin}}
 if length<2{return parts.map(if it.len==0{'0'}else{it}).join(':')}
 left:=parts[..start].join(':');right:=parts[start+length..].join(':')
 return left+'::'+right
}
pub fn tcp_arguments_to_latest(value TcpArguments) LatestTcpArguments {return LatestTcpArguments{host:ipv4_from_bits(value.host),port:value.port,timeout:value.timeout}}
pub fn tcp_arguments_from_latest(value LatestTcpArguments) !TcpArguments {
 if value.host.kind==.ipv6 {return error('DAP returned IPv6 host ${value.host.text()}, which the v0.6.0 extension API cannot represent; the extension must be updated to v0.8.0 or later')}
 return TcpArguments{host:ipv4_to_bits(value.host),port:value.port,timeout:value.timeout}
}
pub fn tcp_arguments_template_to_latest(value TcpArgumentsTemplate) LatestTcpArgumentsTemplate {return LatestTcpArgumentsTemplate{host:if ip:=value.host{?IpAddress(ipv4_from_bits(ip))}else{none},port:value.port,timeout:value.timeout}}
pub fn tcp_arguments_template_from_latest(value LatestTcpArgumentsTemplate) TcpArgumentsTemplate {
 mut host:=?u32(none)
 if ip:=value.host {if ip.kind==.ipv4{host=ipv4_to_bits(ip)}else{eprintln('Dropping IPv6 host ${ip.text()} when handing TCP arguments back to a v0.6.0 extension; update the extension to v0.8.0 or later for IPv6 support')}}
 return TcpArgumentsTemplate{host:host,port:value.port,timeout:value.timeout}
}
pub fn debug_adapter_binary_from_latest(value LatestDebugAdapterBinary) !DebugAdapterBinary {
 mut tcp:=?TcpArguments(none)
 if connection:=value.connection {tcp=tcp_arguments_from_latest(connection)!}
 return DebugAdapterBinary{command:if x:=value.command{?string(x.clone())}else{none},arguments:value.arguments.clone(),envs:value.envs.clone(),cwd:if x:=value.cwd{?string(x.clone())}else{none},connection:tcp,request_args:start_debugging_request_arguments_from_latest(value.request_args.clone())}
}
