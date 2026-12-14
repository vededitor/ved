// Zed crates/settings_content/src/fallible_options.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module fallibleoptions

pub struct ParseStatus {
pub:
	success bool
	message string
}
pub struct ParseResult[T] {
pub:
	value ?T
	status ParseStatus
}
// Explicit per-parse owner replaces thread-local RefCell error storage.
pub struct Recovery {
pub mut:
	enabled bool
	errors []string
}
pub type Decoder[T] = fn (&string, mut Recovery) !T
pub type ValueDecoder[T] = fn (&string) !T

pub fn parse_json[T](json_text &string, decode Decoder[T]) ParseResult[T] {
	mut recovery := Recovery{enabled: true}
	value := decode(json_text, mut recovery) or {
		return ParseResult[T]{status: ParseStatus{message: err.msg()}}
	}
	status := if recovery.errors.len == 0 { ParseStatus{success:true} } else { ParseStatus{message: recovery.errors.join('\n')} }
	return ParseResult[T]{value: value, status: status}
}
pub fn deserialize[T](value &string, decode ValueDecoder[T], mut recovery Recovery) !T {
	return decode(value) or {
		if !recovery.enabled { return error(err.msg()) }
		recover_deserialization_error(err.msg(), mut recovery)
		T{}
	}
}
fn recover_deserialization_error(message string, mut recovery Recovery) {
	if recovery.enabled { recovery.errors << message }
}
// The JSON parser supplies an owned object with raw JSON values. Each named
// field is removed before the remaining object is passed to section decoders.
pub fn take_option_field[T](mut object map[string]string, key &string, decode ValueDecoder[T], mut recovery Recovery) !T {
	value := object[*key] or { return T{} }
	object.delete(*key)
	return deserialize[T](&value, decode, mut recovery)
}
pub fn take_default_field[T](mut object map[string]string, key &string, decode ValueDecoder[T]) !T {
	value := object[*key] or { return T{} }
	object.delete(*key)
	return decode(&value)
}
pub fn section[T](rest &string, decode ValueDecoder[T]) !T { return decode(rest) }
// Rust flattened_deserialize generates field-specific implementations. V
// callers provide their explicit typed decoder and this named-key inventory.
pub fn named_deserialize_keys(options &[]string, defaults &[]string) []string {
	mut keys := []string{cap: options.len+defaults.len}
	for i in 0 .. options.len { keys << (*options)[i].clone() }
	for i in 0 .. defaults.len { keys << (*defaults)[i].clone() }
	return keys
}
