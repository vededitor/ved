// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/repl/src/outputs/json.rs at 1ee5d079.
module repljson

import json2

pub enum ValueKind { object array string_value number boolean null_value }
pub enum Color { muted accent success modified info disabled }

// This owned tree is the serde_json::Value boundary. Object keys are sorted,
// matching serde_json's default BTreeMap order; numbers retain their JSON text.
pub struct Value {
pub:
	kind ValueKind
	text string
	keys []string
	children []Value
}

pub fn (value &Value) clone() Value {
	mut children := []Value{cap: value.children.len}
	for child in value.children { children << child.clone() }
	return Value{kind: value.kind, text: value.text.clone(), keys: value.keys.clone(), children: children}
}

pub fn parse_value(text string) !Value {
	value := json2.decode[json2.Any](text)!
	return convert_json(&value)
}

fn convert_json(value &json2.Any) Value {
	match value {
		map[string]json2.Any {
			mut keys := value.keys()
			keys.sort()
			mut children := []Value{cap: keys.len}
			for key in keys {
				child := value[key] or { json2.Any(json2.Null{}) }
				children << convert_json(&child)
			}
			return Value{kind: .object, keys: keys, children: children}
		}
		[]json2.Any {
			mut children := []Value{cap: value.len}
			for child in value { children << convert_json(&child) }
			return Value{kind: .array, children: children}
		}
		string { return Value{kind: .string_value, text: value.clone()} }
		bool { return Value{kind: .boolean, text: value.str()} }
		json2.Null { return Value{kind: .null_value} }
		else { return Value{kind: .number, text: json2.encode(*value)} }
	}
}

pub struct JsonView {
mut:
	root Value
	expanded_paths map[string]bool
pub mut:
	notifications u64
}

pub fn from_value(value Value) !JsonView {
	return JsonView{root: value, expanded_paths: {'root': true}}
}

pub fn (mut view JsonView) toggle_path(path &string) {
	current := view.expanded_paths[*path] or { false }
	view.expanded_paths[path.clone()] = !current
	view.notifications++
}

pub fn (view &JsonView) is_expanded(path &string) bool { return view.expanded_paths[*path] or { false } }

// Rust DefaultHasher currently uses SipHash-1-3 with zero keys. str::hash
// includes a final 0xff sentinel, keeping the same disclosure identities.
fn rotate(value u64, bits u32) u64 { return (value << bits) | (value >> (64 - bits)) }
fn sip_round(mut state []u64) {
	state[0] += state[1]; state[1] = rotate(state[1], 13); state[1] ^= state[0]; state[0] = rotate(state[0], 32)
	state[2] += state[3]; state[3] = rotate(state[3], 16); state[3] ^= state[2]
	state[0] += state[3]; state[3] = rotate(state[3], 21); state[3] ^= state[0]
	state[2] += state[1]; state[1] = rotate(state[1], 17); state[1] ^= state[2]; state[2] = rotate(state[2], 32)
}

pub fn path_hash(path &string) u64 {
	mut bytes := path.bytes()
	bytes << u8(0xff)
	mut state := [u64(0x736f6d6570736575), 0x646f72616e646f6d, 0x6c7967656e657261, 0x7465646279746573]
	mut offset := 0
	for offset + 8 <= bytes.len {
		mut word := u64(0)
		for index in 0 .. 8 { word |= u64(bytes[offset+index]) << u32(index*8) }
		state[3] ^= word; sip_round(mut state); state[0] ^= word
		offset += 8
	}
	mut last := u64(bytes.len) << 56
	for index in offset .. bytes.len { last |= u64(bytes[index]) << u32((index-offset)*8) }
	state[3] ^= last; sip_round(mut state); state[0] ^= last; state[2] ^= u64(0xff)
	for _ in 0 .. 3 { sip_round(mut state) }
	return state[0] ^ state[1] ^ state[2] ^ state[3]
}

pub struct Label {
pub:
	text string
	color Color
}

pub struct Node {
pub:
	path string
	disclosure_id u64
	disclosure bool
	expanded bool
	indent_px int
	gap_units int = 1
	full_width bool
	labels []Label
	children []Node
}

pub fn (view &JsonView) render_value(path string, key ?string, value &Value, depth int) Node {
	match value.kind {
		.object, .array {
			if value.children.len == 0 {
				literal := if value.kind == .object { '{}' } else { '[]' }
				return view.render_line(path, key, &literal, depth, .muted)
			}
			expanded := view.is_expanded(&path)
			mut labels := []Label{}
			if text := key { labels << Label{text: '${text}: ', color: .accent} }
			if !expanded {
				if value.kind == .object {
					labels << Label{text: '{', color: .muted}
					labels << Label{text: ' { ${value.children.len} fields } ', color: .muted}
					labels << Label{text: '}', color: .muted}
				} else {
					labels << Label{text: '[', color: .muted}
					labels << Label{text: ' [ ${value.children.len} items ] ', color: .muted}
					labels << Label{text: ']', color: .muted}
				}
			}
			mut children := []Node{}
			if expanded {
				for index, child in value.children {
					if value.kind == .object {
						name := value.keys[index].clone()
						child_path := '${path}.${name}'
						children << view.render_value(child_path, name, &child, depth+1)
					} else {
						children << view.render_value('${path}[${index}]', none, &child, depth+1)
					}
				}
			}
			identity := path_hash(&path)
			return Node{path: path, disclosure_id: identity, disclosure: true, expanded: expanded, indent_px: depth*12, labels: labels, children: children}
		}
		.string_value {
			text := '"${value.text}"'
			return view.render_line(path, key, &text, depth, .success)
		}
		.number { return view.render_line(path, key, &value.text, depth, .modified) }
		.boolean { return view.render_line(path, key, &value.text, depth, .info) }
		.null_value { literal := 'null'; return view.render_line(path, key, &literal, depth, .disabled) }
	}
}

pub fn (view &JsonView) render_line(path string, key ?string, value &string, depth int, color Color) Node {
	mut labels := []Label{}
	if text := key { labels << Label{text: '${text}: ', color: .accent} }
	labels << Label{text: value.clone(), color: color}
	return Node{path: path, indent_px: depth*16, labels: labels}
}

pub fn (view &JsonView) render() Node {
	root_clone := view.root.clone()
	return Node{full_width: true, children: [view.render_value('root'.to_owned(), none, &root_clone, 0)]}
}

fn pretty(value &Value, depth int) string {
	match value.kind {
		.object, .array {
			open := if value.kind == .object { '{' } else { '[' }
			close := if value.kind == .object { '}' } else { ']' }
			if value.children.len == 0 { return open + close }
			mut out := open + '\n'
			for index, child in value.children {
				out += '  '.repeat(depth+1)
				if value.kind == .object { out += json2.encode(value.keys[index].clone()) + ': ' }
				out += pretty(&child, depth+1)
				if index+1 < value.children.len { out += ',' }
				out += '\n'
			}
			return out + '  '.repeat(depth) + close
		}
		.string_value { return json2.encode(value.text.clone()) }
		.number, .boolean { return value.text.clone() }
		.null_value { return 'null'.to_owned() }
	}
}

pub fn (view &JsonView) clipboard_content() ?string { return pretty(&view.root, 0) }
pub fn (view &JsonView) has_clipboard_content() bool { return true }
pub fn (view &JsonView) has_buffer_content() bool { return true }

pub struct Buffer {
pub:
	text string
	language string = 'Plain Text'
	read_only bool = true
}

// The host consumes the readonly buffer description and attaches a native
// language::Buffer entity. A missing attachment is an explicit error.
pub interface BufferHost { create_buffer(Buffer) !u64 }
pub struct MissingBufferHost {}
pub fn (_ MissingBufferHost) create_buffer(_ Buffer) !u64 { return error('missing REPL language buffer adapter') }

pub fn (view &JsonView) buffer_content(host &BufferHost) ?u64 {
	text := view.clipboard_content() or { return none }
	return host.create_buffer(Buffer{text: text}) or { return none }
}

pub interface Renderer { render(Node) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ Node) ! { return error('missing JSON output GPUI renderer') }
