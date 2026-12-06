module acpelicitation

import sync.arc

// These typed SDK boundaries retain validated JSON opaquely. JSON decoding and
// encoding belong to agent_client_protocol, outside this source translation.
pub struct JsonValue implements IClone {
pub:
	encoded string
}

pub struct Unsupported implements IClone {
pub:
	name string
}

pub struct RequestNumber {
pub:
	value i64
}

pub struct RequestString {
pub:
	value arc.Arc[string]
}

pub struct NullRequestId {}

pub type RequestId = RequestNumber | RequestString | NullRequestId

pub struct SessionScope {
pub:
	session_id arc.Arc[string]
	tool_call_id OptionalSharedId
}

pub struct RequestScope {
pub:
	request_id RequestId
}

pub type Scope = SessionScope | RequestScope | Unsupported

pub enum SchemaType {
	object
	unsupported
}

pub enum StringFormat {
	email
	uri
	date
	date_time
	unsupported
}

pub struct EnumOption implements IClone {
pub:
	value string
	title string
	description ?string
	meta ?JsonValue
}

pub struct V1StringProperty implements IClone {
pub:
	title ?string
	description ?string
	min_length ?u64
	max_length ?u64
	format ?StringFormat
	default_value ?string
	enum_values ?[]string
	one_of ?[]EnumOption
	meta ?JsonValue
pub mut:
	pattern ?string
}

pub struct StringProperty implements IClone {
pub:
	title ?string
	description ?string
	min_length ?u64
	max_length ?u64
	format ?StringFormat
	default_value ?string
	enum_values ?[]string
	one_of ?[]EnumOption
	meta ?JsonValue
}

pub struct NumberProperty implements IClone {
pub:
	title ?string
	description ?string
	minimum ?f64
	maximum ?f64
	default_value ?f64
	meta ?JsonValue
}

pub struct IntegerProperty implements IClone {
pub:
	title ?string
	description ?string
	minimum ?i64
	maximum ?i64
	default_value ?i64
	meta ?JsonValue
}

pub struct BooleanProperty implements IClone {
pub:
	title ?string
	description ?string
	default_value ?bool
	meta ?JsonValue
}

pub struct StringItems implements IClone {
pub:
	values []string
	meta ?JsonValue
}

pub struct TitledItems implements IClone {
pub:
	options []EnumOption
	meta ?JsonValue
}

pub struct OtherItems implements IClone {
pub:
	type_name string
	fields map[string]JsonValue
}

pub type Items = StringItems | TitledItems | OtherItems | Unsupported

pub struct ArrayProperty {
pub:
	title ?string
	description ?string
	min_items ?u64
	max_items ?u64
	items Items
	default_value ?[]string
	meta ?JsonValue
}

pub struct OtherProperty implements IClone {
pub:
	type_name string
	fields map[string]JsonValue
}

pub type V1Property = V1StringProperty | NumberProperty | IntegerProperty | BooleanProperty | ArrayProperty | OtherProperty | Unsupported
pub type V2Property = StringProperty | NumberProperty | IntegerProperty | BooleanProperty | ArrayProperty | OtherProperty | Unsupported

pub struct V1Schema {
pub:
	type_ SchemaType
	title ?string
	properties map[string]V1Property
	required ?[]string
	description ?string
	meta ?JsonValue
}

pub struct V2Schema {
pub:
	type_ SchemaType
	title ?string
	properties map[string]V2Property
	required ?[]string
	description ?string
	meta ?JsonValue
}

pub struct V1FormMode {
pub:
	scope Scope
	requested_schema V1Schema
}

pub struct V2FormMode {
pub:
	scope Scope
	requested_schema V2Schema
}

pub struct UrlMode {
pub:
	scope Scope
	elicitation_id arc.Arc[string]
	url string
}

pub struct OtherMode {
pub:
	mode string
	scope Scope
	fields map[string]JsonValue
}

pub type V1Mode = V1FormMode | UrlMode | OtherMode | Unsupported
pub type V2Mode = V2FormMode | UrlMode | OtherMode | Unsupported

pub struct V1Request {
pub:
	mode V1Mode
	message string
	meta ?JsonValue
}

pub struct V2Request {
pub:
	mode V2Mode
	message string
	meta ?JsonValue
}

pub struct StringContent implements IClone {
pub:
	value string
}

pub struct IntegerContent {
pub:
	value i64
}

pub struct NumberContent {
pub:
	value f64
}

pub struct BooleanContent {
pub:
	value bool
}

pub struct StringArrayContent implements IClone {
pub:
	value []string
}

pub type ContentValue = StringContent | IntegerContent | NumberContent | BooleanContent | StringArrayContent | Unsupported

pub struct AcceptAction {
pub:
	content ?map[string]ContentValue
}

pub struct DeclineAction {}
pub struct CancelAction {}

pub struct OtherAction implements IClone {
pub:
	action string
	fields map[string]JsonValue
}

pub type Action = AcceptAction | DeclineAction | CancelAction | OtherAction | Unsupported

pub struct V2Response {
pub:
	action Action
	meta ?JsonValue
}

pub struct V1Response {
pub:
	action Action
	meta ?JsonValue
}

// Private zero-or-one storage avoids the current compiler's Option[Arc] temporary
// cleanup path while preserving optional presence and actual shared backing.
pub struct OptionalSharedId {
	values []arc.Arc[string]
}

pub fn some_id(owner arc.Arc[string]) OptionalSharedId {
	return OptionalSharedId{values: [owner]}
}

pub fn (value &OptionalSharedId) is_some() bool { return value.values.len == 1 }

pub fn (value &OptionalSharedId) get() arc.Arc[string] {
	assert value.values.len == 1
	return value.values[0].clone()
}

pub fn (value &OptionalSharedId) clone() OptionalSharedId {
	if value.values.len == 0 { return OptionalSharedId{} }
	return some_id(value.values[0].clone())
}
