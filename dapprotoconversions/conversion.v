module dapprotoconversions

// Rust's associated ProtoType/Output become explicit V type parameters. The
// converter is borrowed for this call and is never retained by this module.
pub fn to_proto[T, P](value T, convert fn (T) P) P { return convert(value) }
pub fn from_proto[P, T](payload P, convert fn (P) T) T { return convert(payload) }

// Reverse the consumed storage once, then pop its elements in original order.
// This moves each payload once without a quadratic series of pop_left shifts.
pub fn vec_to_proto[T, P](values []T, convert fn (T) P) []P {
 mut input := values
 input.reverse_in_place()
 mut result := []P{cap: input.len}
 for input.len > 0 { result << convert(input.pop()) }
 return result
}
pub fn vec_from_proto[P, T](values []P, convert fn (P) T) []T {
 mut input := values
 input.reverse_in_place()
 mut result := []T{cap: input.len}
 for input.len > 0 { result << convert(input.pop()) }
 return result
}

pub fn thread_to_wire(value Thread) DapThread { return value.to_proto() }
pub fn scope_to_wire(value Scope) DapScope { return value.to_proto() }

fn source_option_to_proto(value ?Source) ?DapSource {
 if source := value { return source_to_proto(source) }
 return none
}
fn source_option_from_proto(value ?DapSource) ?Source {
 if source := value { return source_from_proto(source) }
 return none
}
fn clone_name[T](value &T) ?string {
 if text := value.name { return text.clone() }
 return none
}
fn clone_path[T](value &T) ?string {
 if text := value.path { return text.clone() }
 return none
}
fn clone_origin[T](value &T) ?string {
 if text := value.origin { return text.clone() }
 return none
}
fn clone_text[T](value &T) ?string {
 if text := value.text { return text.clone() }
 return none
}
fn clone_detail[T](value &T) ?string {
 if text := value.detail { return text.clone() }
 return none
}

fn optional_u32(value ?u64) ?u32 {
 if scalar := value { return u32(scalar) }
 return none
}
fn optional_u64(value ?u32) ?u64 {
 if scalar := value { return u64(scalar) }
 return none
}

fn scope_to_number(value ?ScopePresentationHint) ?int {
 if item := value { return int(item.to_proto()) }
 return none
}
fn scope_from_number(value ?int) ?ScopePresentationHint {
 if number := value {
  if item := scope_presentation_hint_from_number(number) { return scope_presentation_hint_from_proto(item) }
 }
 return none
}

fn source_to_number(value ?SourcePresentationHint) ?int {
 if item := value { return int(item.to_proto()) }
 return none
}
fn source_from_number(value ?int) ?SourcePresentationHint {
 if number := value {
  if item := source_presentation_hint_from_number(number) { return source_presentation_hint_from_proto(item) }
 }
 return none
}

fn category_to_number(value ?OutputEventCategory) ?int {
 if item := value { return int(item.to_proto()) }
 return none
}
fn category_from_number(value ?int) ?OutputEventCategory {
 if number := value {
  if item := output_event_category_from_number(number) { return output_event_category_from_proto(item) }
 }
 return none
}

fn group_to_number(value ?OutputEventGroup) ?int {
 if item := value { return int(item.to_proto()) }
 return none
}
fn group_from_number(value ?int) ?OutputEventGroup {
 if number := value {
  if item := output_event_group_from_number(number) { return output_event_group_from_proto(item) }
 }
 return none
}

fn completion_to_number(value ?CompletionItemType) ?int {
 if item := value { return int(item.to_proto()) }
 return none
}
fn completion_from_number(value ?int) ?CompletionItemType {
 if number := value {
  if item := completion_item_type_from_number(number) { return completion_item_type_from_proto(item) }
 }
 return none
}

pub fn (self Scope) to_proto() DapScope {
 return DapScope{
  name: self.name
  variables_reference: self.variables_reference
  named_variables: self.named_variables
  indexed_variables: self.indexed_variables
  expensive: self.expensive
  line: self.line
  end_line: self.end_line
  column: self.column
  end_column: self.end_column
  presentation_hint: scope_to_number(self.presentation_hint)
  source: source_option_to_proto(self.source)
 }
}

pub fn scope_from_proto(payload DapScope) Scope {
 return Scope{
  name: payload.name
  variables_reference: payload.variables_reference
  named_variables: payload.named_variables
  indexed_variables: payload.indexed_variables
  expensive: payload.expensive
  line: payload.line
  end_line: payload.end_line
  column: payload.column
  end_column: payload.end_column
  presentation_hint: scope_from_number(payload.presentation_hint)
  source: source_option_from_proto(payload.source)
 }
}

pub fn (self Variable) to_proto() DapVariable {
 return DapVariable{
  name: self.name
  value: self.value
  evaluate_name: self.evaluate_name
  variables_reference: self.variables_reference
  named_variables: self.named_variables
  indexed_variables: self.indexed_variables
  memory_reference: self.memory_reference
  typ: self.type_
 }
}

pub fn variable_from_proto(payload DapVariable) Variable {
 return Variable{
  name: payload.name
  value: payload.value
  evaluate_name: payload.evaluate_name
  variables_reference: payload.variables_reference
  named_variables: payload.named_variables
  indexed_variables: payload.indexed_variables
  memory_reference: payload.memory_reference
  type_: payload.typ
  presentation_hint: none // TODO Debugger Collab Add this
  declaration_location_reference: none // TODO
  value_location_reference: none // TODO
 }
}

pub fn (self Checksum) to_proto() DapChecksum {
 return DapChecksum{
  algorithm: int(self.algorithm.to_proto())
  checksum: self.checksum
 }
}

pub fn checksum_from_proto(payload DapChecksum) Checksum {
 algorithm := checksum_algorithm_from_number(payload.algorithm) or { DapChecksumAlgorithm.unspecified }
 return Checksum{
  algorithm: checksum_algorithm_from_proto(algorithm)
  checksum: payload.checksum
 }
}

pub fn (self Source) to_proto() DapSource { return source_to_proto(self) }

pub fn source_to_proto(self Source) DapSource {
 result := source_borrow_to_proto(&self)
 drop_owned(self)
 return result
}

// Recursive input records remain owned by the outer consuming call. Build the
// independent result through scoped borrows; no borrowed storage is returned.
// This avoids the current checker's duplicate moved-child diagnostics for a
// direct transfer from Option<Vec<Source>> while retaining a consuming API.
fn source_borrow_to_proto(value &Source) DapSource {
 mut children := []DapSource{}
 if values := value.sources {
  children = []DapSource{cap: values.len}
  for child in values { children << source_borrow_to_proto(&child) }
 }
 mut checksums := []DapChecksum{}
 if values := value.checksums {
  checksums = []DapChecksum{cap: values.len}
  for item in values { checksums << DapChecksum{algorithm: int(item.algorithm.to_proto()), checksum: item.checksum.clone()} }
 }
 return DapSource{
  name: clone_name(&value)
  path: clone_path(&value)
  source_reference: value.source_reference
  presentation_hint: source_to_number(value.presentation_hint)
  origin: clone_origin(&value)
  sources: children
  adapter_data: none // TODO Debugger Collab
  checksums: checksums
 }
}

pub fn source_from_proto(payload DapSource) Source {
 result := source_borrow_from_proto(&payload)
 drop_owned(payload)
 return result
}

fn source_borrow_from_proto(value &DapSource) Source {
 mut children := []Source{cap: value.sources.len}
 for child in value.sources { children << source_borrow_from_proto(&child) }
 mut checksums := []Checksum{cap: value.checksums.len}
 for item in value.checksums {
  algorithm := checksum_algorithm_from_number(item.algorithm) or { DapChecksumAlgorithm.unspecified }
  checksums << Checksum{algorithm: checksum_algorithm_from_proto(algorithm), checksum: item.checksum.clone()}
 }
 return Source{
  name: clone_name(&value)
  path: clone_path(&value)
  source_reference: value.source_reference
  presentation_hint: source_from_number(value.presentation_hint)
  origin: clone_origin(&value)
  sources: children
  checksums: checksums
  adapter_data: none // TODO Debugger Collab
 }
}

pub fn (self StackFrame) to_proto() DapStackFrame {
 return DapStackFrame{
  id: self.id
  line: self.line
  column: self.column
  end_line: self.end_line
  end_column: self.end_column
  can_restart: self.can_restart
  instruction_pointer_reference: self.instruction_pointer_reference
  name: self.name.clone()
  source: source_option_to_proto(self.source)
  module_id: none // TODO Debugger Collab
  presentation_hint: none // TODO Debugger Collab
 }
}

pub fn stack_frame_from_proto(payload DapStackFrame) StackFrame {
 return StackFrame{
  id: payload.id
  line: payload.line
  column: payload.column
  end_line: payload.end_line
  end_column: payload.end_column
  can_restart: payload.can_restart
  instruction_pointer_reference: payload.instruction_pointer_reference
  name: payload.name
  source: source_option_from_proto(payload.source)
  module_id: none // TODO Debugger Collab
  presentation_hint: none // TODO Debugger Collab
 }
}

pub fn (id ModuleId) to_proto() DapId {
 return match id {
  NumberId { DapId(DapNumberId{value: id.value}) }
  StringId { DapId(DapStringId{value: id.value}) }
 }
}
pub fn module_id_from_proto(id DapId) ModuleId {
 return match id {
  DapNumberId { ModuleId(NumberId{value: id.value}) }
  DapStringId { ModuleId(StringId{value: id.value}) }
 }
}

pub fn (self Module) to_proto() DapModule {
 return DapModule{
  id: DapModuleId{id: self.id.to_proto()}
  name: self.name
  path: self.path
  is_optimized: self.is_optimized
  is_user_code: self.is_user_code
  version: self.version
  symbol_status: self.symbol_status
  symbol_file_path: self.symbol_file_path
  date_time_stamp: self.date_time_stamp
  address_range: self.address_range
 }
}

pub fn module_from_proto(payload DapModule) !Module {
 outer := payload.id or { return error('All DapModule proto messages must have an id') }
 inner := outer.id or { return error('All DapModuleID proto messages must have an id') }
 return Module{
  id: module_id_from_proto(inner)
  name: payload.name
  path: payload.path
  is_optimized: payload.is_optimized
  is_user_code: payload.is_user_code
  version: payload.version
  symbol_status: payload.symbol_status
  symbol_file_path: payload.symbol_file_path
  date_time_stamp: payload.date_time_stamp
  address_range: payload.address_range
 }
}

pub fn (self OutputEvent) to_proto() DapOutputEvent {
 return DapOutputEvent{
  category: category_to_number(self.category)
  output: self.output.clone()
  variables_reference: self.variables_reference
  source: source_option_to_proto(self.source)
  line: optional_u32(self.line)
  column: optional_u32(self.column)
  group: group_to_number(self.group)
 }
}

pub fn output_event_from_proto(payload DapOutputEvent) OutputEvent {
 return OutputEvent{
  category: category_from_number(payload.category)
  output: payload.output
  variables_reference: payload.variables_reference
  source: source_option_from_proto(payload.source)
  line: optional_u64(payload.line)
  column: optional_u64(payload.column)
  group: group_from_number(payload.group)
  data: none
  location_reference: none
 }
}

pub fn (self CompletionItem) to_proto() DapCompletionItem {
 return DapCompletionItem{
  label: self.label.clone()
  text: clone_text(&self)
  detail: clone_detail(&self)
  typ: completion_to_number(self.type_)
  start: self.start
  length: self.length
  selection_start: self.selection_start
  selection_length: self.selection_length
  sort_text: self.sort_text
 }
}

pub fn completion_item_from_proto(payload DapCompletionItem) CompletionItem {
 copied_text := clone_text(&payload)
 typ := completion_from_number(payload.typ) or { CompletionItemType.method } // todo(debugger): This might be a potential issue/bug because it defaults to a type when it's None
 return CompletionItem{
  label: payload.label
  detail: payload.detail
  text: copied_text
  type_: typ
  start: payload.start
  length: payload.length
  selection_start: payload.selection_start
  selection_length: payload.selection_length
  sort_text: payload.sort_text
 }
}

pub fn (self Thread) to_proto() DapThread {
 return DapThread{
  id: self.id
  name: self.name
 }
}

pub fn thread_from_proto(payload DapThread) Thread {
 return Thread{
  id: payload.id
  name: payload.name
 }
}
