// Zed crates/gpui_shared_string/gpui_shared_string.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuisharedstring

import sync.arc
import json

// A shared string is an immutable string that can be cheaply cloned in GPUI
// tasks. Essentially an abstraction over an Arc<str> and &'static str,
// originally backed by SmolStr. V uses Arc for the backing string; it does
// not yet have SmolStr's inline short-string optimization.
pub struct SharedString {
	text arc.Arc[string]
}

pub fn (value &SharedString) clone() SharedString {
	return SharedString{text: value.text.clone()}
}

pub fn (value &SharedString) eq(other &SharedString) bool {
	return arc.ptr_eq(&value.text, &other.text) || *value.as_str() == *other.as_str()
}

// Hash the same string contents regardless of backing allocation.
pub interface StringHasher {
mut:
	hash_string(text &string)
}
pub fn (value &SharedString) hash(mut state StringHasher) {
	state.hash_string(value.as_str())
}

// Creates a static SharedString from a &'static str.
pub fn new_static(text &string) SharedString {
	return from_string(text.clone())
}

// Creates a SharedString.
pub fn new(text &string) SharedString {
	return from_string(text.clone())
}

// Get a &str from the underlying string.
pub fn (value &'a SharedString) as_str['a]() &'a string {
	return value.text.get()
}

pub fn (value &'a SharedString) deref['a]() &'a string { return value.as_str() }
pub fn (value &'a SharedString) as_ref['a]() &'a string { return value.as_str() }
pub fn (value &'a SharedString) borrow['a]() &'a string { return value.as_ref() }

pub fn inline_schema() bool { return true }
pub fn schema_name() string { return 'String' }
pub fn json_schema() string { return '{"type":"string"}' }

pub fn default_string() SharedString {
	return from_string(''.to_owned())
}

pub fn (value &SharedString) str() string { return value.as_str().clone() }
pub fn (value &SharedString) debug() string { return json.encode(value.as_str().clone()) }

pub fn (value &SharedString) eq_string(other &string) bool {
	return *value.as_str() == *other
}

pub fn (value &SharedString) compare(other &SharedString) int {
	if *value.as_str() < *other.as_str() { return -1 }
	if *value.as_str() > *other.as_str() { return 1 }
	return 0
}

pub fn from_shared(s &SharedString) SharedString { return s.clone() }
pub fn from_str(s &string) SharedString { return new(s) }
pub fn from_char(c rune) SharedString { return from_string(c.str()) }
pub fn from_mut_str(s &string) SharedString { return new(s) }
pub fn from_string_ref(s &string) SharedString { return new(s) }
pub fn from_string(text string) SharedString { return SharedString{text: arc.new(text)} }
pub fn from_boxed_string(text string) SharedString { return from_string(text) }
pub fn from_arc(text arc.Arc[string]) SharedString { return SharedString{text: text} }
pub fn from_arc_ref(text &arc.Arc[string]) SharedString { return from_arc(text.clone()) }

// Cow's borrowed form becomes an owned copy; owned form uses from_string.
pub fn from_borrowed_cow(text &string) SharedString { return new(text) }

pub fn (text SharedString) into_arc() arc.Arc[string] { return text.text }
pub fn (text SharedString) into_string() string { return text.as_str().clone() }

pub fn (text &SharedString) serialize() string { return json.encode(text.as_str().clone()) }
pub fn deserialize(encoded &string) !SharedString {
	return from_string(json.decode(string, *encoded)!)
}
