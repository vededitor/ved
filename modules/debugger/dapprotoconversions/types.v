module dapprotoconversions

pub enum ScopePresentationHint {
    locals
    arguments
    registers
    return_value
    unknown
    unsupported
}

pub enum DapScopePresentationHint {
    arguments = 0
    locals = 1
    registers = 2
    return_value = 3
    scope_unknown = 4
}

pub enum SourcePresentationHint {
    normal
    emphasize
    deemphasize
    unknown
}

pub enum DapSourcePresentationHint {
    source_normal = 0
    emphasize = 1
    deemphasize = 2
    source_unknown = 3
}

pub enum ChecksumAlgorithm {
    md5
    sha1
    sha256
    timestamp
}

pub enum DapChecksumAlgorithm {
    unspecified = 0
    md5 = 1
    sha1 = 2
    sha256 = 3
    timestamp = 4
}

pub enum SteppingGranularity {
    statement
    line
    instruction
}

pub enum DapSteppingGranularity {
    statement = 0
    line = 1
    instruction = 2
}

pub enum OutputEventCategory {
    console
    important
    stdout
    stderr
    unknown
    telemetry
    unsupported
}

pub enum DapOutputCategory {
    console_output = 0
    important = 1
    stdout = 2
    stderr = 3
    unknown = 4
}

pub enum OutputEventGroup {
    start
    start_collapsed
    end
}

pub enum DapOutputEventGroup {
    start = 0
    start_collapsed = 1
    end = 2
}

pub enum EvaluateArgumentsContext {
    variables
    watch
    hover
    repl
    clipboard
    unknown
    unsupported
}

pub enum DapEvaluateContext {
    repl = 0
    watch = 1
    hover = 2
    clipboard = 3
    evaluate_variables = 4
    evaluate_unknown = 5
}

pub enum CompletionItemType {
    class_type
    color
    constructor
    customcolor
    enum_type
    field
    file
    function
    interface_type
    keyword
    method
    module_type
    property
    reference
    snippet
    text
    unit
    value
    variable
}

pub enum DapCompletionItemType {
    method = 0
    function = 1
    constructor = 2
    field = 3
    variable = 4
    class_type = 5
    interface_type = 6
    module_type = 7
    property = 8
    unit = 9
    value = 10
    enum_type = 11
    keyword = 12
    snippet = 13
    text = 14
    color = 15
    completion_item_file = 16
    reference = 17
    customcolor = 19
}

pub enum StackPresentationHint {
 normal
 label
 subtle
 unknown
}
pub struct JsonValue {
pub:
 json string
}
pub struct VariablePresentationHint {
pub:
 json string
}
pub struct Scope {
pub:
    name string
    presentation_hint ?ScopePresentationHint
    variables_reference u64
    named_variables ?u64
    indexed_variables ?u64
    expensive bool
    source ?Source
    line ?u64
    end_line ?u64
    column ?u64
    end_column ?u64
}

pub struct DapScope {
pub:
    name string
    presentation_hint ?int
    variables_reference u64
    named_variables ?u64
    indexed_variables ?u64
    expensive bool
    source ?DapSource
    line ?u64
    end_line ?u64
    column ?u64
    end_column ?u64
}

pub struct Variable {
pub:
    name string
    value string
    type_ ?string
    evaluate_name ?string
    presentation_hint ?VariablePresentationHint
    variables_reference u64
    named_variables ?u64
    indexed_variables ?u64
    memory_reference ?string
    declaration_location_reference ?u64
    value_location_reference ?u64
}

pub struct DapVariable {
pub:
    name string
    value string
    typ ?string
    evaluate_name ?string
    variables_reference u64
    named_variables ?u64
    indexed_variables ?u64
    memory_reference ?string
}

pub struct Checksum {
pub:
    algorithm ChecksumAlgorithm
    checksum string
}

pub struct DapChecksum {
pub:
    algorithm int
    checksum string
}

pub struct Source {
pub:
    name ?string
    path ?string
    source_reference ?u64
    presentation_hint ?SourcePresentationHint
    origin ?string
    sources ?[]Source
    adapter_data ?JsonValue
    checksums ?[]Checksum
}

pub struct DapSource {
pub:
    name ?string
    path ?string
    source_reference ?u64
    presentation_hint ?int
    origin ?string
    sources []DapSource
    adapter_data ?[]u8
    checksums []DapChecksum
}

pub struct StackFrame {
pub:
    id u64
    name string
    source ?Source
    line u64
    column u64
    end_line ?u64
    end_column ?u64
    can_restart ?bool
    instruction_pointer_reference ?string
    module_id ?ModuleId
    presentation_hint ?StackPresentationHint
}

pub struct DapStackFrame {
pub:
    id u64
    name string
    source ?DapSource
    line u64
    column u64
    end_line ?u64
    end_column ?u64
    can_restart ?bool
    instruction_pointer_reference ?string
    module_id ?DapModuleId
    presentation_hint ?int
}

pub struct NumberId {
pub:
    value u32
}

pub struct StringId {
pub:
    value string
}

pub struct DapNumberId {
pub:
    value u32
}

pub struct DapStringId {
pub:
    value string
}

pub struct DapModuleId {
pub:
    id ?DapId
}

pub struct Module {
pub:
    id ModuleId
    name string
    path ?string
    is_optimized ?bool
    is_user_code ?bool
    version ?string
    symbol_status ?string
    symbol_file_path ?string
    date_time_stamp ?string
    address_range ?string
}

pub struct DapModule {
pub:
    id ?DapModuleId
    name string
    path ?string
    is_optimized ?bool
    is_user_code ?bool
    version ?string
    symbol_status ?string
    symbol_file_path ?string
    date_time_stamp ?string
    address_range ?string
}

pub struct OutputEvent {
pub:
    category ?OutputEventCategory
    output string
    variables_reference ?u64
    source ?Source
    line ?u64
    column ?u64
    group ?OutputEventGroup
    data ?JsonValue
    location_reference ?u64
}

pub struct DapOutputEvent {
pub:
    category ?int
    output string
    variables_reference ?u64
    source ?DapSource
    line ?u32
    column ?u32
    group ?int
}

pub struct CompletionItem {
pub:
    label string
    text ?string
    detail ?string
    type_ ?CompletionItemType
    start ?u64
    length ?u64
    selection_start ?u64
    selection_length ?u64
    sort_text ?string
}

pub struct DapCompletionItem {
pub:
    label string
    text ?string
    detail ?string
    typ ?int
    start ?u64
    length ?u64
    selection_start ?u64
    selection_length ?u64
    sort_text ?string
}

pub struct Thread {
pub:
    id i64
    name string
}

pub struct DapThread {
pub:
    id i64
    name string
}

pub type ModuleId = NumberId | StringId
pub type DapId = DapNumberId | DapStringId

