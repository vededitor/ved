// SPDX-License-Identifier: Apache-2.0
module keymapcontext

pub enum OperatingSystem {
	mac
	linux
	free_bsd
	windows
	ios
	android
	unknown
}

pub struct ContextEntry implements Owned, IClone {
pub:
	key   string
	value ?string
}

pub struct KeyContext implements Owned, IClone {
mut:
	entries []ContextEntry
}

// ContextEntryView retains a named borrow of the context that owns its entry.
pub struct ContextEntryView['a] {
	context &'a KeyContext
	index   int
}

pub fn (view &ContextEntryView['a]) key['a]() string {
	return view.context.entries[view.index].key.clone()
}

pub fn (view &ContextEntryView['a]) value['a]() ?string {
	if value := view.context.entries[view.index].value { return value.clone() }
	return none
}

pub fn new_with_defaults(system OperatingSystem) KeyContext {
	mut context := KeyContext{}
	value := match system {
		.mac { 'macos' }
		.linux, .free_bsd { 'linux' }
		.windows { 'windows' }
		.ios { 'ios' }
		.android { 'android' }
		.unknown { 'unknown' }
	}
	context.set('os', value)
	return context
}

pub fn (context &'a KeyContext) primary['a]() ?ContextEntryView['a] {
	for index in 0 .. context.entries.len {
		if context.entries[index].value == none { return ContextEntryView['a]{context, index} }
	}
	return none
}

pub fn (context &'a KeyContext) secondary['a]() []ContextEntryView['a] {
	mut result := []ContextEntryView['a]{}
	mut primary_index := -1
	for index in 0 .. context.entries.len {
		if context.entries[index].value == none {
			primary_index = index
			break
		}
	}
	for index in 0 .. context.entries.len {
		if index != primary_index { result << ContextEntryView['a]{context, index} }
	}
	return result
}

pub fn try_from(source &string) !KeyContext { return parse_context(source) }

pub fn parse_context(source &string) !KeyContext {
	mut parser := Parser{ chars: source.runes() }
	mut context := KeyContext{}
	parser.skip_whitespace()
	parse_context_expr(mut parser, mut context)!
	return context
}

fn parse_context_expr(mut parser Parser, mut context KeyContext) ! {
	for parser.position < parser.chars.len {
		start := parser.position
		for parser.position < parser.chars.len && is_identifier_char(parser.chars[parser.position]) {
			parser.position++
		}
		// The Rust recursive parser makes no progress for malformed punctuation.
		// Reject that input explicitly instead of recursing until stack exhaustion.
		if parser.position == start {
			return error('unexpected character `${parser.chars[parser.position]}`')
		}
		key := parser.chars[start..parser.position].string()
		parser.skip_whitespace()
		borrowed_literal_3 := '='
		if parser.take(&borrowed_literal_3) {
			parser.skip_whitespace()
			value_start := parser.position
			for parser.position < parser.chars.len && is_identifier_char(parser.chars[parser.position]) {
				parser.position++
			}
			value := parser.chars[value_start..parser.position].string()
			parser.skip_whitespace()
			context.set(key, value)
		} else {
			context.add(key)
		}
	}
}

pub fn (context &KeyContext) is_empty() bool { return context.entries.len == 0 }

pub fn (mut context KeyContext) clear() { context.entries = []ContextEntry{} }

pub fn (mut context KeyContext) extend(other &KeyContext) {
	for index in 0 .. other.entries.len {
		entry := &other.entries[index]
		if !context.contains(&entry.key) { context.entries << entry.clone() }
	}
}

pub fn (mut context KeyContext) add(identifier string) {
	if !context.contains(&identifier) { context.entries << ContextEntry{ key: identifier } }
}

pub fn (mut context KeyContext) set(key string, value string) {
	if !context.contains(&key) { context.entries << ContextEntry{ key: key, value: value } }
}

pub fn (context &KeyContext) contains(key &string) bool {
	for index in 0 .. context.entries.len { if context.entries[index].key == *key { return true } }
	return false
}

// get returns an owning snapshot of the Rust borrowed SharedString value.
// primary/secondary provide lifetime-bound views where callers retain an entry.
pub fn (context &KeyContext) get(key &string) ?string {
	for index in 0 .. context.entries.len {
		if context.entries[index].key == *key {
			if value := context.entries[index].value { return value.clone() }
			return none
		}
	}
	return none
}

pub fn (context &KeyContext) str() string {
	mut result := ''
	for index in 0 .. context.entries.len {
		entry := &context.entries[index]
		if index != 0 { result += ' ' }
		result += entry.key
		if value := entry.value { result += '=${value}' }
	}
	return result
}
