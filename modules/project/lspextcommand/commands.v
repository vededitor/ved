// SPDX-License-Identifier: GPL-3.0-or-later
module lspextcommand

import modules.project.lspcommand
import modules.tasks.tasktemplate
import modules.foundation.shellutil
import json2

pub enum Kind { expand_macro open_docs switch_source_header parent_module runnables }

// Rust command structs are not Copy, even when their payload is scalar.
pub struct Command implements Owned {
pub:
	kind Kind
	position lspcommand.Point
	server_id u64
	buffer_id u64
	anchor ?lspcommand.Anchor
}
pub struct ExpandedMacro { pub: name string expansion string }
pub fn (m &ExpandedMacro) is_empty() bool { return m.name.len == 0 && m.expansion.len == 0 }
pub struct DocsUrls {
pub:
 web ?string @[json_null]
 local ?string @[json_null]
}
pub fn (u &DocsUrls) is_empty() bool { return u.web == none && u.local == none }
pub struct SourceHeader { pub: target_file string }
pub struct ParentLocations { pub: links []lspcommand.LspLocationLink }
pub struct ParentModules { pub: links []lspcommand.LocationLink }
pub struct MissingResponse {}
pub struct RawRunnables { pub: runnables []Runnable }
pub struct RunnableTask { pub: location ?lspcommand.LocationLink task tasktemplate.TaskTemplate }
pub struct LspRunnables { pub: runnables []RunnableTask }
pub type Response = DocsUrls | ExpandedMacro | LspRunnables | ParentModules | SourceHeader
pub type LspResponse = DocsUrls | ExpandedMacro | MissingResponse | ParentLocations | RawRunnables | SourceHeader

pub struct ProtoRequest {
pub:
	kind Kind
	project_id u64
	buffer_id u64
	position ?lspcommand.Anchor
	server_id u64
}
pub struct ProtoRunnable { pub: location ?lspcommand.ProtoLocationLink task_template []u8 }
pub struct ProtoRunnables { pub: runnables []ProtoRunnable }
pub struct ProtoParentModules { pub: links []lspcommand.ProtoLocationLink }
pub type ProtoResponse = DocsUrls | ExpandedMacro | ProtoParentModules | ProtoRunnables | SourceHeader

pub struct Position { pub: line u32 character u32 }
pub struct TextDocument { pub: uri string }
pub struct PositionParams {
pub:
	text_document TextDocument @[json: 'textDocument']
	position Position
}
pub struct RunnablesParams {
pub:
	text_document TextDocument @[json: 'textDocument']
	position ?Position @[json_null]
}
pub struct LspRequest { pub: method string params string }

pub fn (c &Command) display_name() string {
	return match c.kind { .expand_macro {'Expand macro'} .open_docs {'Open docs'} .switch_source_header {'Switch source header'} .parent_module {'Go to parent module'} .runnables {'LSP Runnables'} }
}
pub fn (c &Command) check_capabilities() bool { return true }
pub fn (c &Command) language_server_to_query() u64 { return c.server_id }
pub fn (c &Command) method() string {
	return match c.kind { .expand_macro {'rust-analyzer/expandMacro'} .open_docs {'experimental/externalDocs'} .switch_source_header {'textDocument/switchSourceHeader'} .parent_module {'experimental/parentModule'} .runnables {'experimental/runnables'} }
}
pub fn (c &Command) to_lsp(path &string,buffer &lspcommand.BufferHandle) !LspRequest {
	uri := lspcommand.make_text_document_identifier(path)!
	if c.kind == .switch_source_header {
		return LspRequest{method:c.method(),params:json2.encode(TextDocument{uri})}
	}
	if c.kind == .runnables {
		mut position := ?Position(none)
		if anchor := c.anchor {
			p := buffer.view().snapshot.anchor_point(anchor)!
			position = Position{p.row,p.column}
		}
		return LspRequest{method:c.method(),params:json2.encode(RunnablesParams{TextDocument{uri},position})}
	}
	return LspRequest{method:c.method(),params:json2.encode(PositionParams{TextDocument{uri},Position{c.position.row,c.position.column}})}
}
pub fn (c &Command) to_proto(project_id u64,buffer &lspcommand.BufferHandle) ProtoRequest {
	mut position := ?lspcommand.Anchor(none)
	if c.kind == .runnables { position=c.anchor }
	else if c.kind != .switch_source_header { position=buffer.view().snapshot.anchor_before(c.position) }
	return ProtoRequest{kind:c.kind,project_id:project_id,buffer_id:buffer.id(),position:position,server_id:c.server_id}
}
pub fn from_proto(message ProtoRequest,buffer &lspcommand.BufferHandle) !Command {
	if message.kind == .runnables {
		id := buffer_id_from_proto(&message)!
		mut anchor := ?lspcommand.Anchor(none)
		if candidate := message.position {
			if valid := lspcommand.required_anchor(candidate,'invalid position') {anchor=valid}
		}
		return Command{kind:.runnables,buffer_id:id,anchor:anchor,server_id:message.server_id}
	}
	if message.kind == .switch_source_header { return Command{kind:message.kind,server_id:message.server_id} }
	error_message := if message.kind == .parent_module {'bad request with bad position'} else {'invalid position'}
	anchor := lspcommand.required_anchor(message.position,error_message)!
	return Command{kind:message.kind,position:buffer.view().snapshot.anchor_point(anchor)!,server_id:message.server_id}
}
pub fn buffer_id_from_proto(message &ProtoRequest) !u64 {
	if message.buffer_id == 0 {return error('invalid buffer id')}
	return message.buffer_id
}

pub fn (c Command) response_from_lsp(message LspResponse,host &lspcommand.Host,buffer &lspcommand.BufferHandle,server_id u64) !Response {
	match message {
		MissingResponse {
			match c.kind {
				.expand_macro {return ExpandedMacro{}}
				.open_docs {return DocsUrls{}}
				.switch_source_header {return SourceHeader{}}
				.parent_module {return ParentModules{links:lspcommand.location_links_from_lsp(none,host,buffer,server_id)!}}
				.runnables {return error('runnables response must be an array')}
			}
		}
		ExpandedMacro {if c.kind != .expand_macro {return error('mismatched macro response')};return message}
		DocsUrls {if c.kind != .open_docs {return error('mismatched docs response')};return message}
		SourceHeader {if c.kind != .switch_source_header {return error('mismatched header response')};return message}
		ParentLocations {
			if c.kind != .parent_module {return error('mismatched parent response')}
			response := lspcommand.LspDefinitionResponse{kind:.links,links:message.links}
			return ParentModules{links:lspcommand.location_links_from_lsp(response,host,buffer,server_id)!}
		}
		RawRunnables {
			if c.kind != .runnables {return error('mismatched runnables response')}
			mut runnables := []RunnableTask{cap:message.runnables.len}
			for runnable in message.runnables {
				mut location := ?lspcommand.LocationLink(none)
				if link := runnable.location {location=lspcommand.location_link_from_lsp(link,host,buffer,server_id)!}
				template := runnable_to_task_template(runnable.label,runnable.args)
				runnables << RunnableTask{location:location,task:template}
			}
			return LspRunnables{runnables:runnables}
		}
	}
}
pub fn response_to_proto(response Response,host &lspcommand.Host,peer_id u64) ProtoResponse {
	match response {
		ExpandedMacro {return response}
		DocsUrls {return response}
		SourceHeader {return response}
		ParentModules {return ProtoParentModules{links:lspcommand.location_links_to_proto(response.links,host,peer_id)}}
		LspRunnables {
			mut items := []ProtoRunnable{cap:response.runnables.len}
			for item in response.runnables {
				mut location := ?lspcommand.ProtoLocationLink(none)
				if link := item.location {location=lspcommand.location_link_to_proto(link,host,peer_id)}
				items << ProtoRunnable{location:location,task_template:item.task.to_json().bytes()}
			}
			return ProtoRunnables{runnables:items}
		}
	}
}
pub fn (c Command) response_from_proto(message ProtoResponse,host &lspcommand.Host) !Response {
	match message {
		ExpandedMacro {if c.kind != .expand_macro {return error('mismatched macro response')};return message}
		DocsUrls {if c.kind != .open_docs {return error('mismatched docs response')};return message}
		SourceHeader {if c.kind != .switch_source_header {return error('mismatched header response')};return message}
		ProtoParentModules {
			if c.kind != .parent_module {return error('mismatched parent response')}
			return ParentModules{links:lspcommand.location_links_from_proto(message.links,host)!}
		}
		ProtoRunnables {
			if c.kind != .runnables {return error('mismatched runnables response')}
			mut items := []RunnableTask{cap:message.runnables.len}
			for item in message.runnables {
				mut location := ?lspcommand.LocationLink(none)
				if link := item.location {location=lspcommand.location_link_from_proto(link,host)!}
				text := item.task_template.bytestr()
				template := tasktemplate.parse_task_template(&text) or {return error('deserializing task template from proto: ${err.msg()}')}
				items << RunnableTask{location:location,task:template}
			}
			return LspRunnables{runnables:items}
		}
	}
}

// These owners retain the Arc-backed store and buffer across host scheduling.
// A host consumes the job once when its async native operation has completed.
pub struct Execution {
	command Command
	host lspcommand.Host
	buffer lspcommand.BufferHandle
	server_id u64
}
pub fn execution(command Command,host lspcommand.Host,buffer lspcommand.BufferHandle,server_id u64) Execution {
	return Execution{command,host,buffer,server_id}
}
pub fn (e Execution) finish(message LspResponse) !Response {return e.command.response_from_lsp(message,&e.host,&e.buffer,e.server_id)!}
pub fn (e Execution) finish_proto(message ProtoResponse) !Response {return e.command.response_from_proto(message,&e.host)!}
pub fn (e &'a Execution) buffer_view['a]() lspcommand.BufferView['a] {return e.buffer.view()}

pub struct CargoRunnableArgs {
pub:
	environment map[string]string @[omitempty]
	cwd string
	override_cargo ?string @[json:'overrideCargo'; json_null]
	workspace_root ?string @[json:'workspaceRoot']
	cargo_args []string @[json:'cargoArgs']
	executable_args []string @[json:'executableArgs']
}
pub struct ShellRunnableArgs {
pub:
	environment map[string]string @[omitempty]
	cwd string
	program string
	args []string
}
pub type RunnableArgs = CargoRunnableArgs | ShellRunnableArgs
pub struct Runnable {pub: label string location ?lspcommand.LspLocationLink args RunnableArgs}

pub fn runnable_to_task_template(label string,args RunnableArgs) tasktemplate.TaskTemplate {
	runtime := shellutil.native_runtime()
	return runnable_to_task_template_with_shell(label,args,shellutil.system(&runtime))
}
pub fn runnable_to_task_template_with_shell(label string,args RunnableArgs,kind shellutil.ShellKind) tasktemplate.TaskTemplate {
	match args {
		ShellRunnableArgs {return tasktemplate.TaskTemplate{label:label,command:args.program,args:args.args,env:args.environment,cwd:args.cwd}}
		CargoRunnableArgs {
			mut command := 'cargo'.to_owned()
			mut command_args := []string{}
			if override := args.override_cargo {
				parts := override.split(' ')
				command=if parts.len>0 {parts[0].clone()} else {override.clone()}
				for index in 1..parts.len {command_args << parts[index].clone()}
			}
			command_args << args.cargo_args
			if args.executable_args.len>0 {
				command_args << '--'
				for extra in args.executable_args {if quoted := kind.try_quote(&extra) {command_args << shellutil.into_owned(quoted)}}
			}
			cwd := args.workspace_root or {args.cwd}
			return tasktemplate.TaskTemplate{label:label,command:command,args:command_args,env:args.environment,cwd:cwd}
		}
	}
}

struct WirePosition {
	line u32 @[required]
	character u32 @[required]
}
struct WireRange {
	start WirePosition @[required]
	end WirePosition @[required]
}
struct WireLink {
	origin_selection_range ?WireRange @[json:'originSelectionRange']
	target_uri string @[json:'targetUri'; required]
	target_range WireRange @[json:'targetRange'; required]
	target_selection_range WireRange @[json:'targetSelectionRange'; required]
}
struct RunnableWire {
	label string @[required]
	location ?WireLink
	kind string @[required]
	args string @[raw; required]
}
struct RunnableArgsWire {
	kind string
	args string @[raw]
}
fn wire_range(r WireRange) lspcommand.PointRange {return lspcommand.PointRange{start:lspcommand.Point{r.start.line,r.start.character},end:lspcommand.Point{r.end.line,r.end.character}}}
fn range_to_wire(r lspcommand.PointRange) WireRange {
	return WireRange{start: WirePosition{line: r.start.row, character: r.start.column}, end: WirePosition{line: r.end.row, character: r.end.column}}
}
fn link_to_wire(link &lspcommand.LspLocationLink) WireLink {
	mut origin := ?WireRange(none)
	if range := link.origin_selection_range { origin = range_to_wire(range) }
	return WireLink{origin_selection_range: origin, target_uri: link.target_uri.clone(), target_range: range_to_wire(link.target_range), target_selection_range: range_to_wire(link.target_selection_range)}
}
fn runnable_args_wire(args &RunnableArgs) RunnableArgsWire {
	return match args {
		CargoRunnableArgs { RunnableArgsWire{kind: 'cargo', args: json2.encode(args)} }
		ShellRunnableArgs { RunnableArgsWire{kind: 'shell', args: json2.encode(args)} }
	}
}

// Rust derives an adjacently tagged enum, then flattens it into Runnable.
// Encode the concrete payload explicitly so V's sum-type _type never leaks.
pub fn (args &RunnableArgs) to_json() string {
	wire := runnable_args_wire(args)
	return '{"kind":${json2.encode(wire.kind)},"args":${wire.args}}'
}
pub fn (runnable &Runnable) to_json() string {
	args := runnable_args_wire(&runnable.args)
	mut output := '{"label":${json2.encode(runnable.label)}'
	if link := runnable.location { output += ',"location":${json2.encode(link_to_wire(&link))}' }
	output += ',"kind":${json2.encode(args.kind)},"args":${args.args}}'
	return output
}

// serde(default) accepts absence, not JSON null. json2 strict mode checks
// present values but still permits some null defaults, so validate these
// shapes explicitly before constructing the typed payload.
fn required_json_string(object &map[string]json2.Any, name string) ! {
	value := object[name] or { return error('missing required field `${name}`') }
	if value !is string { return error('field `${name}` must be a string') }
}
fn validate_runnable_args(text &string, kind &string) ! {
	if !text.trim_space().starts_with('{') { return error('runnable args must be an object') }
	object := json2.decode[map[string]json2.Any](*text, strict: true)!
	required_json_string(&object, 'cwd')!
	if *kind == 'shell' { required_json_string(&object, 'program')! }
	if environment := object['environment'] {
		if environment is map[string]json2.Any {
			for _, value in environment {
				if value !is string { return error('environment values must be strings') }
			}
		} else { return error('environment must be an object') }
	}
	fields := if *kind == 'cargo' { ['cargoArgs', 'executableArgs'] } else { ['args'] }
	for field in fields {
		if values := object[field] {
			if values is []json2.Any {
				for value in values {
					if value !is string { return error('`${field}` entries must be strings') }
				}
			} else { return error('`${field}` must be an array') }
		}
	}
}
pub fn runnable_from_json(text &string) !Runnable {
	wire := json2.decode[RunnableWire](*text,strict:true)!
	validate_runnable_args(&wire.args, &wire.kind)!
	mut location := ?lspcommand.LspLocationLink(none)
	if link := wire.location {
		mut origin := ?lspcommand.PointRange(none)
		if source := link.origin_selection_range {origin=wire_range(source)}
		location=lspcommand.LspLocationLink{origin_selection_range:origin,target_uri:link.target_uri,target_range:wire_range(link.target_range),target_selection_range:wire_range(link.target_selection_range)}
	}
	args := match wire.kind {
		'cargo' {RunnableArgs(json2.decode[CargoRunnableArgs](wire.args,strict:true)!)}
		'shell' {RunnableArgs(json2.decode[ShellRunnableArgs](wire.args,strict:true)!)}
		else {return error('unknown runnable kind: ${wire.kind}')}
	}
	return Runnable{label:wire.label,location:location,args:args}
}

pub const cancel_flycheck_method = 'rust-analyzer/cancelFlycheck'
pub const run_flycheck_method = 'rust-analyzer/runFlycheck'
pub const clear_flycheck_method = 'rust-analyzer/clearFlycheck'
pub struct RunFlycheckParams {pub: text_document ?TextDocument @[json:'textDocument'; json_null]}
