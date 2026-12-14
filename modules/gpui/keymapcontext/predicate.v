// SPDX-License-Identifier: Apache-2.0
module keymapcontext

import unicode

pub enum PredicateKind {
	identifier
	equal
	not_equal
	descendant
	not_
	and_
	or_
}

// Owned children model Rust's unique Box tree. No child points into a temporary.
pub struct Predicate implements Owned {
pub:
	kind     PredicateKind
	key      string
	value    string
	children []Predicate
}

pub fn identifier(name string) Predicate { return Predicate{ key: name } }

pub fn (predicate &Predicate) clone() Predicate {
	mut children := []Predicate{}
	for index in 0 .. predicate.children.len { children << predicate.children[index].clone() }
	return Predicate{ kind: predicate.kind, key: predicate.key.clone(), value: predicate.value.clone(), children: children }
}

fn (predicate &Predicate) equals(other &Predicate) bool {
	if predicate.kind != other.kind || predicate.key != other.key || predicate.value != other.value
		|| predicate.children.len != other.children.len {
		return false
	}
	for index in 0 .. predicate.children.len {
		if !predicate.children[index].equals(&other.children[index]) { return false }
	}
	return true
}

pub fn parse_predicate(source &string) !Predicate {
	mut parser := Parser{ chars: source.runes() }
	parser.skip_whitespace()
	predicate := parser.parse_expr(0)!
	if parser.position < parser.chars.len {
		return error('unexpected character `${parser.chars[parser.position]}`')
	}
	return predicate
}

pub fn (predicate &Predicate) depth_of(contexts &[]KeyContext) ?int {
	for depth := contexts.len; depth >= 0; depth-- {
		if predicate.eval_inner(&(*contexts)[..depth], contexts) { return depth }
	}
	return none
}

pub fn (predicate &Predicate) eval(contexts &[]KeyContext) bool {
	return predicate.eval_inner(contexts, contexts)
}

pub fn (predicate &Predicate) eval_inner(contexts &[]KeyContext, all_contexts &[]KeyContext) bool {
	if contexts.len == 0 { return false }
	context := &(*contexts)[contexts.len - 1]
	match predicate.kind {
		.identifier { return context.contains(&predicate.key) }
		.equal {
			return if value := context.get(&predicate.key) {
				value == predicate.value
			} else {
				false
			}
		}
		.not_equal {
			return if value := context.get(&predicate.key) {
				value != predicate.value
			} else {
				true
			}
		}
		.not_ {
			for index in 0 .. all_contexts.len {
				if predicate.children[0].eval_inner(&(*all_contexts)[..index + 1], all_contexts) {
					return false
				}
			}
			return true
		}
		.descendant {
			for index in 0 .. contexts.len - 1 {
				if predicate.children[0].eval_inner(&(*contexts)[..index + 1], all_contexts) {
					return predicate.children[1].eval_inner(&(*contexts)[index + 1..], &(*contexts)[index + 1..])
				}
			}
			return false
		}
		.and_ {
			return predicate.children[0].eval_inner(contexts, all_contexts) && predicate.children[1].eval_inner(contexts, all_contexts)
		}
		.or_ {
			return predicate.children[0].eval_inner(contexts, all_contexts) || predicate.children[1].eval_inner(contexts, all_contexts)
		}
	}
}

pub fn (predicate &Predicate) is_superset(other &Predicate) bool {
	if predicate.equals(other) { return true }
	if predicate.kind == .or_ {
		return predicate.children[0].is_superset(other) || predicate.children[1].is_superset(other)
	}
	match other.kind {
		.descendant { return predicate.is_superset(&other.children[1]) }
		.and_ {
			return predicate.is_superset(&other.children[0]) || predicate.is_superset(&other.children[1])
		}
		else { return false }
	}
}

pub fn (predicate Predicate) new_or(other Predicate) Predicate {
	return Predicate{ kind: .or_, children: [predicate, other] }
}

pub fn (predicate Predicate) new_and(other Predicate) Predicate {
	return Predicate{ kind: .and_, children: [predicate, other] }
}

pub fn (predicate Predicate) new_child(other Predicate) Predicate {
	return Predicate{ kind: .descendant, children: [predicate, other] }
}

pub fn (predicate Predicate) new_eq(other Predicate) !Predicate {
	if predicate.kind != .identifier || other.kind != .identifier {
		return error('operands of == must be identifiers')
	}
	return Predicate{ kind: .equal, key: predicate.key, value: other.key }
}

pub fn (predicate Predicate) new_neq(other Predicate) !Predicate {
	if predicate.kind != .identifier || other.kind != .identifier {
		return error('operands of != must be identifiers')
	}
	return Predicate{ kind: .not_equal, key: predicate.key, value: other.key }
}

pub fn (predicate &Predicate) str() string {
	and_separator := ' && '
	or_separator := ' || '
	return match predicate.kind {
		.identifier { predicate.key.clone() }
		.equal { '${predicate.key} == ${predicate.value}' }
		.not_equal { '${predicate.key} != ${predicate.value}' }
		.descendant { '${predicate.children[0]} > ${predicate.children[1]}' }
		.not_ {
			if predicate.children[0].kind == .identifier {
				'!${predicate.children[0].key}'
			} else {
				'!(${predicate.children[0]})'
			}
		}
		.and_ { predicate.fmt_joined(&and_separator, .and_) }
		.or_ { predicate.fmt_joined(&or_separator, .or_) }
	}
}

fn (predicate &Predicate) fmt_joined(separator &string, operator PredicateKind) string {
	mut state := FormatState{}
	predicate.fmt_joined_inner(separator, operator, mut state)
	return state.text
}

struct FormatState {
mut:
	first bool = true
	text  string
}

fn (predicate &Predicate) fmt_joined_inner(separator &string, operator PredicateKind, mut state FormatState) {
	if predicate.kind == operator {
		predicate.children[0].fmt_joined_inner(separator, operator, mut state)
		predicate.children[1].fmt_joined_inner(separator, operator, mut state)
	} else {
		if !state.first { state.text += *separator }
		state.first = false
		parens := (operator == .and_ && predicate.kind == .or_) || (operator == .or_ && predicate.kind == .and_)
		if parens { state.text += '(${predicate.str()})' } else { state.text += predicate.str() }
	}
}

struct Parser {
	chars []rune
mut:
	position int
}

fn (mut parser Parser) take(token &string) bool {
	runes := token.runes()
	if parser.position + runes.len > parser.chars.len { return false }
	for index in 0 .. runes.len {
		if parser.chars[parser.position + index] != runes[index] { return false }
	}
	parser.position += runes.len
	return true
}

fn (mut parser Parser) parse_expr(min_precedence int) !Predicate {
	mut predicate := parser.parse_primary()!
	for {
		mut matched := false
		for operator in ['>', '&&', '||', '==', '!='] {
			precedence := match operator {
				'>' { 1 }
				'||' { 2 }
				'&&' { 3 }
				else { 4 }
			}
			if precedence >= min_precedence && parser.take(&operator) {
				parser.skip_whitespace()
				right := parser.parse_expr(precedence + 1)!
				previous := predicate
				next_predicate := match operator {
					'>' { previous.new_child(right) }
					'&&' { previous.new_and(right) }
					'||' { previous.new_or(right) }
					'==' { previous.new_eq(right)! }
					else { previous.new_neq(right)! }
				}
				predicate = next_predicate
				matched = true
				break
			}
		}
		if !matched { break }
	}
	return predicate
}

fn (mut parser Parser) parse_primary() !Predicate {
	if parser.position == parser.chars.len { return error('unexpected end') }
	next := parser.chars[parser.position]
	if next == `(` {
		parser.position++
		parser.skip_whitespace()
		predicate := parser.parse_expr(0)!
		borrowed_literal_2 := ')'
		if !parser.take(&borrowed_literal_2) { return error("expected a ')'") }
		parser.skip_whitespace()
		return predicate
	} else if next == `!` {
		parser.position++
		parser.skip_whitespace()
		predicate := parser.parse_expr(5)!
		return Predicate{ kind: .not_, children: [predicate] }
	} else if is_identifier_char(next) {
		start := parser.position
		for parser.position < parser.chars.len && (is_identifier_char(parser.chars[parser.position]) || is_vim_operator_char(parser.chars[parser.position])) {
			parser.position++
		}
		name := parser.chars[start..parser.position].string()
		parser.skip_whitespace()
		return identifier(name)
	} else if is_vim_operator_char(next) {
		parser.position++
		parser.skip_whitespace()
		return identifier(next.str())
	}
	return error('unexpected character `${next}`')
}

fn is_identifier_char(character rune) bool {
	return unicode.is_alphabetic(character) || unicode.is_number(character) || character == `_` || character == `-`
}

fn is_vim_operator_char(character rune) bool {
	return character in [`>`, `<`, `~`, `"`, `?`]
}

fn (mut parser Parser) skip_whitespace() {
	for parser.position < parser.chars.len && unicode.is_space(parser.chars[parser.position]) {
		parser.position++
	}
}
