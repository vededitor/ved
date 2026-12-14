// SPDX-License-Identifier: GPL-3.0-or-later
module dapcommand

import encoding.utf8
import json2
import sync.arc

pub fn json_value(text &string) !JsonValue {
	if !utf8.validate_str(*text) { return error('JSON input is not valid UTF-8') }
	value := json2.decode_standard[json2.Any](*text)!
	defer { drop_owned(value) }
	return JsonValue{ text: value.json_str() }
}

fn log_owned_error(err IError) {
	message := err.msg().clone()
	eprintln(message)
	drop_owned(err)
}

pub fn dap_client_capabilities(adapter_id string) InitializeArguments {
	return InitializeArguments{
		client_id:                                 'zed'
		client_name:                               'Zed'
		adapter_id:                                adapter_id
		locale:                                    'en-US'
		path_format:                               'path'
		supports_variable_type:                    true
		supports_variable_paging:                  false
		supports_run_in_terminal_request:          true
		supports_memory_references:                true
		supports_progress_reporting:               false
		supports_invalidated_event:                false
		lines_start_at1:                           true
		columns_start_at1:                         true
		supports_memory_event:                     false
		supports_args_can_be_interpreted_by_shell: false
		supports_start_debugging_request:          true
		supports_ansistyling:                      true
	}
}

pub fn (context &DataBreakpointContext) human_readable_label() string {
	match context {
		VariableDataBreakpoint { return 'Variable: ${context.name}' }
		ExpressionDataBreakpoint { return 'Expression: ${context.expression}' }
		AddressDataBreakpoint {
			mut label := 'Address: ${context.address}'
			if size := context.bytes {
				label += ' (${size} byte${if size == 1 { '' } else { 's' }})'
			}
			return label
		}
	}
}

pub struct DataBreakpointInfoCommand implements Owned, IClone, Drop {
pub:
	context arc.Arc[DataBreakpointContext]
mut:
	mode ?string
}

pub fn data_breakpoint_info(context DataBreakpointContext, mode ?string) DataBreakpointInfoCommand {
	return DataBreakpointInfoCommand{ context: arc.new(context), mode: mode }
}

pub fn (command &DataBreakpointInfoCommand) clone() DataBreakpointInfoCommand {
	return DataBreakpointInfoCommand{ context: command.context.clone(), mode: command.mode }
}

@[markused]
pub fn (mut command DataBreakpointInfoCommand) drop() {
	command.context.drop()
	command.mode = none
}

pub fn (command &'a DataBreakpointInfoCommand) borrowed_context['a]() &'a DataBreakpointContext {
	return command.context.get()
}

pub fn (_ &DataBreakpointInfoCommand) cacheable() bool { return true }

// todo(debugger): We should expand this trait in the future to take a &self
// Depending on this command is_supported could be differentb
pub fn (_ &DataBreakpointInfoCommand) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_data_breakpoints or { false }
}

pub fn (command &DataBreakpointInfoCommand) to_dap() DataBreakpointInfoArguments {
	context := command.borrowed_context()
	match context {
		VariableDataBreakpoint {
			return DataBreakpointInfoArguments{
				variables_reference: context.variables_reference
				name:                context.name.clone()
				frame_id:            none
				as_address:          false
				bytes:               context.bytes
				mode:                command.mode
			}
		}
		ExpressionDataBreakpoint {
			return DataBreakpointInfoArguments{
				variables_reference: none
				name:                context.expression.clone()
				frame_id:            context.frame_id
				as_address:          false
				bytes:               none
				mode:                command.mode
			}
		}
		AddressDataBreakpoint {
			return DataBreakpointInfoArguments{
				variables_reference: none
				name:                context.address.clone()
				frame_id:            none
				as_address:          true
				bytes:               context.bytes
				mode:                command.mode
			}
		}
	}
}

pub fn (_ &DataBreakpointInfoCommand) response_from_dap(message DataBreakpointInfoResponse) !DataBreakpointInfoResponse {
	return message
}

pub fn (_ &SetExceptionBreakpoints) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &SetExceptionBreakpoints) cacheable() bool { return false }

pub fn (command &SetExceptionBreakpoints) to_dap() SetExceptionBreakpointsArguments {
	match command {
		PlainExceptionFilters {
			return SetExceptionBreakpointsArguments{ filters: command.filters.clone(), exception_options: none, filter_options: none }
		}
		ExceptionFiltersWithOptions {
			return SetExceptionBreakpointsArguments{ filters: []string{}, exception_options: none, filter_options: command.filters.clone() }
		}
	}
}

pub fn (_ &SetExceptionBreakpoints) response_from_dap(message ExceptionBreakpointsResponse) ![]Breakpoint {
	return message.breakpoints or { []Breakpoint{} }
}

pub struct ReadMemoryResponse implements Owned, IClone, Drop {
pub:
	address          arc.Arc[string]
	unreadable_bytes ?u64
	content          arc.Arc[[]u8]
}

pub fn (response &ReadMemoryResponse) clone() ReadMemoryResponse {
	return ReadMemoryResponse{ address: response.address.clone(), unreadable_bytes: response.unreadable_bytes, content: response.content.clone() }
}

pub fn (response &'a ReadMemoryResponse) bytes['a]() &'a []u8 { return response.content.get() }

pub fn (response &'a ReadMemoryResponse) address_text['a]() &'a string {
	return response.address.get()
}

@[markused]
pub fn (mut response ReadMemoryResponse) drop() {
	response.address.drop()
	response.content.drop()
}

pub fn (_ &ReadMemory) cacheable() bool { return true }

pub fn (_ &ReadMemory) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_read_memory_request or { false }
}

pub fn (command &ReadMemory) to_dap() ReadMemoryArguments {
	return ReadMemoryArguments{ memory_reference: command.memory_reference.clone(), offset: command.offset, count: command.count }
}

pub fn (_ &ReadMemory) response_from_dap(message DapReadMemoryResponse) !ReadMemoryResponse {
	data := if encoded := message.data {
		decode_standard_base64(&encoded) or {
			text := err.msg().clone()
			log_owned_error(err)
			return error("parsing base64 data from DAP's ReadMemory response: ${text}")
		}
	} else {
		[]u8{}
	}
	return ReadMemoryResponse{ address: arc.new(message.address), content: arc.new(data), unreadable_bytes: message.unreadable_bytes }
}

// The Rust STANDARD engine requires canonical padding and rejects whitespace,
// foreign alphabets and nonzero unused trailing bits. V's permissive decoder
// cannot supply that error contract, so this adapter performs the exact checks.
fn base64_digit(value u8) !u8 {
	if value >= `A` && value <= `Z` { return value - `A` }
	if value >= `a` && value <= `z` { return value - `a` + 26 }
	if value >= `0` && value <= `9` { return value - `0` + 52 }
	if value == `+` { return 62 }
	if value == `/` { return 63 }
	return error('invalid base64 character')
}

pub fn decode_standard_base64(text &string) ![]u8 {
	if text.len % 4 != 0 { return error('invalid base64 padding') }
	mut result := []u8{cap: text.len / 4 * 3}
	for index := 0; index < text.len; index += 4 {
		a := base64_digit((*text)[index])!
		b := base64_digit((*text)[index + 1])!
		c := (*text)[index + 2]
		d := (*text)[index + 3]
		last := index + 4 == text.len
		if c == `=` {
			if !last || d != `=` || b & 15 != 0 {
				return error('invalid base64 padding or trailing bits')
			}
			result << (a << 2) | (b >> 4)
			continue
		}
		third := base64_digit(c)!
		if d == `=` {
			if !last || third & 3 != 0 { return error('invalid base64 padding or trailing bits') }
			result << (a << 2) | (b >> 4)
			result << (b << 4) | (third >> 2)
			continue
		}
		fourth := base64_digit(d)!
		result << (a << 2) | (b >> 4)
		result << (b << 4) | (third >> 2)
		result << (third << 6) | fourth
	}
	return result
}
