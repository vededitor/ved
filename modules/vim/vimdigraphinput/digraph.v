// SPDX-License-Identifier: GPL-3.0-or-later
module vimdigraphinput

import strconv
import sync.arc
import modules.vim.vimdigraph

const empty_text = ''

pub struct Literal implements IClone {
pub:
	keystroke string
	character rune
}

pub struct Keystroke implements IClone {
pub:
	key string
	key_char ?rune
}

pub struct KeystrokeEvent {
pub:
	keystroke Keystroke
	has_action bool
}

// Keep the index with the settings so repeated lookups share the same Arc values.
pub struct Digraphs {
pub:
	custom map[string]arc.Arc[string]
	defaults map[string]arc.Arc[string] = builtin_digraphs()
}

pub struct Digraph {
pub:
	first rune
	second rune
	codepoint u32
}

fn builtin_digraphs() map[string]arc.Arc[string] {
	mut result := map[string]arc.Arc[string]{}
	fill_builtin_digraphs(mut result)
	return result
}

fn fill_builtin_digraphs(mut result map[string]arc.Arc[string]) {
	for entry in vimdigraph.default_digraphs {
		result['${entry.first}${entry.second}'] = arc.new(rune(entry.codepoint).str())
	}
}

pub fn default_digraphs(entries &[]Digraph, mut result map[string]arc.Arc[string]) {
	for entry in entries {
		assert valid_scalar(entry.codepoint)
		result['${entry.first}${entry.second}'] = arc.new(rune(entry.codepoint).str())
	}
}

// UI2 host boundary. These operations are supplied by the editor/window module;
// no GPUI widgets or Rust UI are introduced.
pub interface Ui2EditorHost {
	parse_keystroke(text &string) ?Keystroke
mut:
	register_literal_action()
	insert(text &string)
	input_ignored(text arc.Arc[string])
	defer_keystroke(keystroke Keystroke)
	log_error(message &string)
}

pub enum OperatorKind { literal other }

pub struct Operator implements IClone {
pub:
	kind OperatorKind
	prefix ?string
}

pub struct Vim {
pub mut:
	operators []Operator
	input_enabled bool = true
}

pub fn register(mut host Ui2EditorHost) {
	host.register_literal_action()
}

pub fn lookup_digraph(a rune, b rune, settings &Digraphs) arc.Arc[string] {
	input := '${a}${b}'
	reversed := '${b}${a}'
	if input in settings.custom { return settings.custom[input].clone() }
	if input in settings.defaults { return settings.defaults[input].clone() }
	if reversed in settings.custom { return settings.custom[reversed].clone() }
	if reversed in settings.defaults { return settings.defaults[reversed].clone() }
	return arc.new(b.str())
}

fn (mut vim Vim) pop_operator() {
	if vim.operators.len > 0 { vim.operators.delete_last() }
}

pub fn (mut vim Vim) insert_digraph(first rune, second rune, settings &Digraphs, mut host Ui2EditorHost) {
	text := lookup_digraph(first, second, settings)
	vim.pop_operator()
	if vim.input_enabled {
		host.insert(text.get())
	} else {
		host.input_ignored(text)
	}
}

pub fn (mut vim Vim) literal(action &Literal, mut host Ui2EditorHost) {
	if vim.operators.len == 0 {
		message := 'Literal called when no operator was on the stack. This likely means there is an invalid keymap config'
		host.log_error(&message)
		return
	}
	operator := &vim.operators[vim.operators.len - 1]
	if operator.kind == .literal {
		if prefix := operator.prefix {
			if keystroke := host.parse_keystroke(&action.keystroke) {
				host.defer_keystroke(keystroke)
			}
			vim.handle_literal_input(prefix.clone(), &empty_text, mut host)
			return
		}
	}
	vim.insert_literal(action.character, &empty_text, mut host)
}

pub fn (mut vim Vim) handle_literal_keystroke(event &KeystrokeEvent, prefix string, mut host Ui2EditorHost) {
	// handled by handle_literal_input
	if event.keystroke.key_char != none { return }
	if prefix.len > 0 {
		vim.handle_literal_input(prefix, &empty_text, mut host)
	} else {
		vim.pop_operator()
	}
	// give another chance to handle the binding outside
	// of waiting mode.
	if !event.has_action { host.defer_keystroke(event.keystroke.clone()) }
}

fn valid_scalar(value u32) bool {
	return value <= 0x10ffff && !(value >= 0xd800 && value <= 0xdfff)
}

fn parse_character(text &string, base int, byte_value bool) rune {
	number := strconv.parse_uint(*text, base, 32) or { return if byte_value { rune(255) } else { rune(0xfffd) } }
	if byte_value && number > 255 { return rune(255) }
	if !valid_scalar(u32(number)) { return rune(0xfffd) }
	return rune(number)
}

fn ascii_hex(value rune) bool {
	return (value >= `0` && value <= `9`) || (value >= `a` && value <= `f`) || (value >= `A` && value <= `F`)
}

pub fn (mut vim Vim) handle_literal_input(prefix string, text &string, mut host Ui2EditorHost) {
	mut pending := prefix
	first := if pending.len == 0 { rune(0) } else { pending.runes()[0] }
	next := if text.len == 0 { ` ` } else { text.runes()[0] }
	match first {
		`o`, `O` {
			if next >= `0` && next <= `7` {
				pending += next.str()
				if pending.len == 4 {
					digits := pending[1..]
					vim.insert_literal(parse_character(&digits, 8, true), &empty_text, mut host)
					return
				}
			} else {
				mut character := ?rune(none)
				if pending.len > 1 { digits := pending[1..]; character = parse_character(&digits, 8, true) }
				vim.insert_literal(character, text, mut host)
				return
			}
		}
		`x`, `X`, `u`, `U` {
			max_len := match first { `u` { 5 } `U` { 9 } else { 3 } }
			if ascii_hex(next) {
				pending += next.str()
				if pending.len == max_len {
					digits := pending[1..]
					vim.insert_literal(parse_character(&digits, 16, false), &empty_text, mut host)
					return
				}
			} else {
				mut character := ?rune(none)
				if pending.len > 1 { digits := pending[1..]; character = parse_character(&digits, 16, false) }
				vim.insert_literal(character, text, mut host)
				return
			}
		}
		`0`...`9` {
			// Upstream accepts hexadecimal digits here, then uses decimal parsing;
			// invalid decimal input intentionally becomes byte 255.
			if ascii_hex(next) {
				pending += next.str()
				if pending.len == 3 {
					vim.insert_literal(parse_character(&pending, 10, true), &empty_text, mut host)
					return
				}
			} else {
				vim.insert_literal(parse_character(&pending, 10, true), &empty_text, mut host)
				return
			}
		}
		else {
			if pending.len == 0 && (next in [`o`, `O`, `x`, `X`, `u`, `U`] || (next >= `0` && next <= `9`)) {
				pending += next.str()
			} else {
				vim.insert_literal(none, text, mut host)
				return
			}
		}
	}
	vim.pop_operator()
	vim.operators << Operator{kind: .literal, prefix: pending}
}

pub fn (mut vim Vim) insert_literal(character ?rune, suffix &string, mut host Ui2EditorHost) {
	vim.pop_operator()
	mut text := ''.to_owned()
	if value := character { text += if value == `\n` { '\x00' } else { value.str() } }
	text += *suffix
	if vim.input_enabled { host.insert(&text) } else { host.input_ignored(arc.new(text)) }
}
