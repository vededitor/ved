module dapprotoconversions

#flag -I @VMODROOT/modules/debugger/dapprotoconversions
#include "test_support.h"
fn C.zed_dap_conversion_reset()
fn C.zed_dap_conversion_next() int

fn test_wire_enum_values_unknown_fallbacks_and_all_declared_variants() {
 assert int(ScopePresentationHint.arguments.to_proto()) == 0
 assert int(ScopePresentationHint.locals.to_proto()) == 1
 assert int(ScopePresentationHint.registers.to_proto()) == 2
 assert int(ScopePresentationHint.return_value.to_proto()) == 3
 assert int(ScopePresentationHint.unknown.to_proto()) == 4
 assert scope_presentation_hint_from_number(-1) == none
 assert scope_presentation_hint_from_number(5) == none
 for value in [SourcePresentationHint.normal, .emphasize, .deemphasize, .unknown] {
  assert source_presentation_hint_from_proto(value.to_proto()) == value
 }
 for value in [ChecksumAlgorithm.md5, .sha1, .sha256, .timestamp] {
  assert checksum_algorithm_from_proto(value.to_proto()) == value
 }
 assert int(ChecksumAlgorithm.md5.to_proto()) == 1
 assert int(ChecksumAlgorithm.timestamp.to_proto()) == 4
 assert checksum_algorithm_from_number(0) == none
 assert checksum_algorithm_from_number(99) == none
 for value in [SteppingGranularity.statement, .line, .instruction] {
  assert stepping_granularity_from_proto(value.to_proto()) == value
 }
 for value in [OutputEventCategory.console, .important, .stdout, .stderr, .unknown] {
  assert output_event_category_from_proto(value.to_proto()) == value
 }
 assert OutputEventCategory.telemetry.to_proto() == .unknown
 assert OutputEventCategory.unsupported.to_proto() == .unknown
 for value in [OutputEventGroup.start, .start_collapsed, .end] {
  assert output_event_group_from_proto(value.to_proto()) == value
 }
 for value in [EvaluateArgumentsContext.variables, .watch, .hover, .repl, .clipboard, .unknown] {
  assert evaluate_arguments_context_from_proto(value.to_proto()) == value
 }
 assert int(EvaluateArgumentsContext.repl.to_proto()) == 0
 assert int(EvaluateArgumentsContext.variables.to_proto()) == 4
 assert EvaluateArgumentsContext.unsupported.to_proto() == .evaluate_unknown
 for value in [CompletionItemType.class_type, .color, .constructor, .customcolor, .enum_type,
  .field, .file, .function, .interface_type, .keyword, .method, .module_type, .property,
  .reference, .snippet, .text, .unit, .value, .variable] {
  assert completion_item_type_from_proto(value.to_proto()) == value
 }
 assert int(CompletionItemType.method.to_proto()) == 0
 assert int(CompletionItemType.file.to_proto()) == 16
 assert int(CompletionItemType.customcolor.to_proto()) == 19
 assert completion_item_type_from_number(18) == none
}

fn test_scope_retains_option_presence_and_source_locations() {
 value := Scope{
  name: 'locals'.to_owned(), presentation_hint: ScopePresentationHint.arguments,
  variables_reference: u64(0xffffffffffffffff), named_variables: u64(0), indexed_variables: u64(7),
  expensive: true, source: Source{name: 'main.v'.to_owned(), path: '/tmp/main.v'.to_owned()},
  line: u64(1), end_line: u64(8), column: u64(2), end_column: u64(9)
 }
 result := scope_from_proto(value.to_proto())
 assert result.name == 'locals'
 assert result.presentation_hint or { panic('missing hint') } == .arguments
 assert result.variables_reference == u64(0xffffffffffffffff)
 assert result.named_variables or { panic('missing zero') } == 0
 assert result.indexed_variables or { 0 } == 7
 assert result.expensive
 assert result.line or { 0 } == 1 && result.end_line or { 0 } == 8
 assert result.column or { 0 } == 2 && result.end_column or { 0 } == 9
 source := result.source or { panic('missing source') }
 assert source.path or { '' } == '/tmp/main.v'
 unknown := scope_from_proto(DapScope{presentation_hint: 55})
 assert unknown.presentation_hint == none
 assert unknown.source == none && unknown.named_variables == none
 valid_unknown := scope_from_proto(DapScope{presentation_hint: 4})
 assert valid_unknown.presentation_hint or { panic('missing known unknown') } == .unknown
}

fn test_variable_preserves_wire_fields_and_drops_source_only_metadata() {
 value := Variable{name: 'x'.to_owned(), value: '42'.to_owned(), type_: 'int'.to_owned(),
  evaluate_name: 'scope.x'.to_owned(), variables_reference: 71, named_variables: u64(2),
  indexed_variables: u64(3), memory_reference: '0x123'.to_owned(),
  presentation_hint: VariablePresentationHint{json: '{"lazy":true}'.to_owned()},
  declaration_location_reference: u64(80), value_location_reference: u64(81)}
 result := variable_from_proto(value.to_proto())
 assert result.name == 'x' && result.value == '42'
 assert result.type_ or { '' } == 'int' && result.evaluate_name or { '' } == 'scope.x'
 assert result.variables_reference == 71 && result.named_variables or { 0 } == 2
 assert result.indexed_variables or { 0 } == 3 && result.memory_reference or { '' } == '0x123'
 assert result.presentation_hint == none
 assert result.declaration_location_reference == none && result.value_location_reference == none
}

fn test_recursive_sources_normalize_none_lists_and_preserve_checksums() {
 source := Source{name: 'root'.to_owned(), path: '/root'.to_owned(), source_reference: u64(91),
  presentation_hint: SourcePresentationHint.emphasize, origin: 'adapter'.to_owned(),
  sources: [Source{name: 'child'.to_owned(), path: '/child'.to_owned()}],
  checksums: [Checksum{algorithm: .sha256, checksum: 'abc'.repeat(20)}],
  adapter_data: JsonValue{json: '{"source":true}'.to_owned()}}
 wire := source.to_proto()
 assert wire.adapter_data == none && wire.sources.len == 1 && wire.checksums.len == 1
 result := source_from_proto(wire)
 assert result.name or { '' } == 'root' && result.path or { '' } == '/root'
 assert result.source_reference or { 0 } == 91 && result.origin or { '' } == 'adapter'
 assert result.presentation_hint or { panic('missing') } == .emphasize
 children := result.sources or { panic('missing children') }
 assert children.len == 1 && children[0].name or { '' } == 'child'
 assert (children[0].sources or { panic('nested list must be Some') }).len == 0
 sums := result.checksums or { panic('missing checksums') }
 assert sums[0].algorithm == .sha256 && sums[0].checksum == 'abc'.repeat(20)
 assert result.adapter_data == none
 absent := source_from_proto(DapSource{presentation_hint: 90, adapter_data: [u8(0),255]})
 assert absent.presentation_hint == none && absent.adapter_data == none
 assert (absent.sources or { panic('missing Some(empty)') }).len == 0
 assert (absent.checksums or { panic('missing Some(empty)') }).len == 0
}

fn test_stack_frame_drops_module_and_presentation_metadata_both_directions() {
 frame := StackFrame{id: 19, name: 'entry'.to_owned(), source: Source{path: '/entry'.to_owned()},
  line: 20, column: 21, end_line: u64(22), end_column: u64(23), can_restart: false,
  instruction_pointer_reference: '0xff'.to_owned(),
  module_id: ModuleId(StringId{value: 'module'.to_owned()}), presentation_hint: StackPresentationHint.label}
 wire := frame.to_proto()
 assert wire.module_id == none && wire.presentation_hint == none
 result := stack_frame_from_proto(wire)
 assert result.id == 19 && result.name == 'entry' && result.line == 20 && result.column == 21
 assert result.end_line or { 0 } == 22 && result.end_column or { 0 } == 23
 assert !(result.can_restart or { panic('false presence lost') })
 assert result.instruction_pointer_reference or { '' } == '0xff'
 assert result.module_id == none && result.presentation_hint == none
 dropped := stack_frame_from_proto(DapStackFrame{module_id: DapModuleId{id: DapId(DapStringId{value: 'discard'.to_owned()})}, presentation_hint: 1})
 assert dropped.module_id == none && dropped.presentation_hint == none
}

fn test_module_ids_preserve_payloads_and_report_both_missing_layers() {
 value := Module{id: ModuleId(StringId{value: 'lib.so'.to_owned()}), name: 'library'.to_owned(),
  path: '/lib.so'.to_owned(), is_optimized: false, is_user_code: true, version: '1.2'.to_owned(),
  symbol_status: 'loaded'.to_owned(), symbol_file_path: '/lib.debug'.to_owned(),
  date_time_stamp: '2026-01-01'.to_owned(), address_range: '0x1-0xff'.to_owned()}
 result := module_from_proto(value.to_proto()) or { panic(err) }
 assert result.id is StringId
 if result.id is StringId { assert result.id.value == 'lib.so' }
 assert result.name == 'library' && result.path or { '' } == '/lib.so'
 assert !(result.is_optimized or { true }) && result.is_user_code or { false }
 assert result.version or { '' } == '1.2' && result.symbol_status or { '' } == 'loaded'
 assert result.symbol_file_path or { '' } == '/lib.debug'
 assert result.date_time_stamp or { '' } == '2026-01-01' && result.address_range or { '' } == '0x1-0xff'
 numeric := module_id_from_proto(ModuleId(NumberId{value: u32(0xffffffff)}).to_proto())
 if numeric is NumberId { assert numeric.value == u32(0xffffffff) } else { assert false }
 if _ := module_from_proto(DapModule{name: 'discard'.repeat(5)}) { assert false } else {
  assert err.msg() == 'All DapModule proto messages must have an id'
 }
 if _ := module_from_proto(DapModule{id: DapModuleId{}, name: 'discard'.repeat(5)}) { assert false } else {
  assert err.msg() == 'All DapModuleID proto messages must have an id'
 }
}

fn test_output_truncates_coordinates_and_preserves_unknown_enum_rules() {
 event := OutputEvent{category: OutputEventCategory.telemetry, output: 'hello'.to_owned(),
  variables_reference: u64(5), source: Source{path: '/output'.to_owned()},
  line: u64(0x100000001), column: u64(0xffffffffffffffff), group: OutputEventGroup.start_collapsed,
  data: JsonValue{json: '{"ignored":true}'.to_owned()}, location_reference: u64(33)}
 wire := event.to_proto()
 assert wire.line or { 0 } == 1 && wire.column or { 0 } == u32(0xffffffff)
 result := output_event_from_proto(wire)
 assert result.category or { panic('missing') } == .unknown
 assert result.output == 'hello' && result.variables_reference or { 0 } == 5
 assert result.line or { 0 } == 1 && result.column or { 0 } == u64(0xffffffff)
 assert result.group or { panic('missing') } == .start_collapsed
 assert result.data == none && result.location_reference == none
 invalid := output_event_from_proto(DapOutputEvent{category: 100, group: 100})
 assert invalid.category == none && invalid.group == none && invalid.line == none
}

fn test_completion_preserves_empty_options_and_source_default_method_quirk() {
 value := CompletionItem{label: 'entry'.to_owned(), text: ''.to_owned(), detail: 'details'.to_owned(),
  type_: CompletionItemType.customcolor, start: u64(0), length: u64(4), selection_start: u64(1),
  selection_length: u64(2), sort_text: '000'.to_owned()}
 wire := value.to_proto()
 assert wire.typ or { -1 } == 19
 result := completion_item_from_proto(wire)
 assert result.label == 'entry' && result.text or { panic('empty text lost') } == ''
 assert result.detail or { '' } == 'details' && result.sort_text or { '' } == '000'
 assert result.type_ or { panic('missing type') } == .customcolor
 assert result.start or { 9 } == 0 && result.length or { 0 } == 4
 assert result.selection_start or { 0 } == 1 && result.selection_length or { 0 } == 2
 absent := completion_item_from_proto(DapCompletionItem{})
 invalid := completion_item_from_proto(DapCompletionItem{typ: 18})
 assert absent.type_ or { panic('must default') } == .method
 assert invalid.type_ or { panic('must default') } == .method
 assert absent.text == none && absent.detail == none
}

fn ordered_thread(value Thread) DapThread {
 return DapThread{id: value.id, name: '${C.zed_dap_conversion_next()}:${value.name}'}
}
fn test_vector_conversion_moves_in_forward_order_and_generic_dispatch() {
 C.zed_dap_conversion_reset()
 values := [Thread{id: -3, name: 'first'.to_owned()}, Thread{id: 10, name: 'second'.to_owned()},
  Thread{id: 4, name: 'third'.to_owned()}]
 wire := vec_to_proto[Thread,DapThread](values, ordered_thread)
 assert wire.map(it.name) == ['0:first', '1:second', '2:third']
 result := vec_from_proto[DapThread,Thread](wire, thread_from_proto)
 assert result.map(it.id) == [i64(-3),10,4]
 assert vec_to_proto[Thread,DapThread]([]Thread{}, thread_to_wire).len == 0
 generic := from_proto[DapThread,Thread](to_proto[Thread,DapThread](Thread{id: -5, name: 'generic'.to_owned()}, thread_to_wire), thread_from_proto)
 assert generic.id == -5 && generic.name == 'generic'
}
