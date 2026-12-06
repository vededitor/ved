// SPDX-License-Identifier: GPL-3.0-or-later
module settingscontent

// Rust's generic serde/JsonSchema bounds become an explicit element codec.
// The collection owns decoded elements and borrows elements when serializing.
pub interface ElementCodec[T] {
	decode(source &string) !T
	encode(value &T) string
	schema() string
}

pub fn extending_vec_from_json[T](source &string, codec &ElementCodec[T]) !ExtendingVec[T] {
	json_validate(source)!
	mut values := []T{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		raw := (*source)[span.start..span.end]
		values << codec.decode(&raw)!
	}
	return extending_vec(values)
}

pub fn (value &ExtendingVec[T]) to_json[T](codec &ElementCodec[T]) string {
	mut entries := []string{}
	for entry in &value.values { entries << codec.encode(entry) }
	return '[' + entries.join(',') + ']'
}

pub fn extending_set_from_json[T](source &string, codec &ElementCodec[T]) !ExtendingSet[T] {
	value := extending_vec_from_json[T](source, codec)!
	return extending_set(value.into_values())
}

pub fn (value &ExtendingSet[T]) to_json[T](codec &ElementCodec[T]) string {
	mut entries := []string{}
	for entry in &value.values { entries << codec.encode(entry) }
	return '[' + entries.join(',') + ']'
}

pub fn collection_json_schema[T](codec &ElementCodec[T], unique bool) string {
	return '{"type":"array","items":' + codec.schema() + if unique {
		',"uniqueItems":true}'
	} else {
		'}'
	}
}

pub fn splicing_vec_from_json(source &string) !SplicingVec {
	json_validate(source)!
	mut values := []string{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		raw := (*source)[span.start..span.end]
		values << string_from_json(&raw)!
	}
	return splicing_vec(values)
}

pub fn (value &SplicingVec) to_json() string {
	mut entries := []string{}
	for entry in &value.values { entries << quote_text(entry) }
	return '[' + entries.join(',') + ']'
}
