// SPDX-License-Identifier: GPL-3.0-or-later
module vimcommand

import math

pub fn unicode_space(c rune) bool {
	return c in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f,
		0x205f, 0x3000] || (c >= 0x2000 && c <= 0x200a)
}

fn trim_start(text &string) string {
	mut offset := 0
	for c in text.runes() {
		if !unicode_space(c) { break }
		offset += c.str().len
	}
	return text[offset..].clone()
}

fn trim_text(text &string) string {
	chars := text.runes()
	mut first := 0
	mut last := chars.len
	for first < last && unicode_space(chars[first]) { first++ }
	for last > first && unicode_space(chars[last - 1]) { last-- }
	return chars[first..last].string()
}

fn saturating_u32_add(a u32, b u32) u32 { return u32(math.min(u64(a) + u64(b), u64(0xffffffff))) }

fn saturating_i32_add(a i32, b i32) i32 {
	return i32(math.max(i64(-2147483648), math.min(i64(2147483647), i64(a) + i64(b))))
}

fn add_signed(a u32, b i32) u32 {
	return u32(math.max(i64(0), math.min(i64(4294967295), i64(a) + i64(b))))
}

pub struct Cursor {
pub mut:
	index int
}

pub fn parse_u32(chars &[]rune, mut at Cursor) u32 {
	mut result := u32(0)
	for at.index < chars.len && chars[at.index] >= `0` && chars[at.index] <= `9` {
		result = saturating_u32_add(u32(math.min(u64(result) * 10, u64(0xffffffff))), u32(chars[at.index] - `0`))
		at.index++
	}
	return result
}

pub fn parse_offset(chars &[]rune, mut at Cursor) i32 {
	mut result := i32(0)
	for at.index < chars.len && chars[at.index] in [`+`, `-`] {
		sign := if chars[at.index] == `+` { i32(1) } else { i32(-1) }
		at.index++
		mut amount := sign
		if at.index < chars.len && chars[at.index] >= `0` && chars[at.index] <= `9` {
			// Rust casts saturated u32 to i32 before saturating multiplication.
			n := i32(parse_u32(chars, mut at))
			amount = i32(math.max(i64(-2147483648), math.min(i64(2147483647), i64(n) * i64(sign))))
		}
		result = saturating_i32_add(result, amount)
	}
	return result
}

pub fn parse_position(chars &[]rune, mut at Cursor) ?Position {
	if at.index >= chars.len { return none }
	c := chars[at.index]
	if c >= `0` && c <= `9` {
		row := parse_u32(chars, mut at)
		return Position{ kind: .line, row: row, offset: parse_offset(chars, mut at) }
	}
	if c == `'` {
		at.index++
		if at.index >= chars.len { return none }
		name := chars[at.index]
		at.index++
		return Position{ kind: .mark, name: name, offset: parse_offset(chars, mut at) }
	}
	if c == `.` {
		at.index++
		return Position{ kind: .current_line, offset: parse_offset(chars, mut at) }
	}
	if c in [`+`, `-`] {
		return Position{ kind: .current_line, offset: parse_offset(chars, mut at) }
	}
	if c == `$` {
		at.index++
		return Position{ kind: .last_line, offset: parse_offset(chars, mut at) }
	}
	return none
}

pub fn parse_range(query &string) ParsedRange {
	chars := query.runes()
	mut at := Cursor{}
	if chars.len > 0 && chars[0] == `%` {
		return ParsedRange{ range: buffer_range_all(), query: chars[1..].string() }
	}
	if chars.len > 0 && chars[0] == `*` {
		return ParsedRange{ range: CommandRange{ start: Position{ kind: .mark, name: `<` }, end: Position{ kind: .mark, name: `>` } }, query: chars[1..].string() }
	}
	start := parse_position(&chars, mut at)
	if at.index < chars.len && chars[at.index] in [`,`, `;`] {
		at.index++
		end := parse_position(&chars, mut at)
		return ParsedRange{ range: CommandRange{ start: start or { Position{ kind: .current_line } }, end: end }, query: chars[at.index..].string() }
	}
	if value := start {
		return ParsedRange{ range: CommandRange{ start: value }, query: chars[at.index..].string() }
	}
	return ParsedRange{ query: chars[at.index..].string() }
}

pub fn range_head(range CommandRange) Position { return range.end or { range.start } }

pub fn range_as_count(range CommandRange) ?u32 {
	if range.start.kind == .line && range.start.offset == 0 && range.end == none {
		return range.start.row
	}
	return none
}

pub fn buffer_range_all() CommandRange {
	return CommandRange{ start: Position{ kind: .line, row: 1 }, end: Position{ kind: .last_line } }
}

pub fn command_new(prefix string, suffix string, value Action) Command {
	return Command{ prefix: prefix, suffix: suffix, actions: [value] }
}

pub fn command_str(prefix string, suffix string, name string) Command {
	return Command{ prefix: prefix, suffix: suffix, action_name: name }
}

pub fn command_bang(command Command, value Action) Command {
	mut out := command.clone()
	out.bang_actions = [value]
	return out
}

pub fn command_args(command Command, handler ArgumentHandler) Command {
	mut out := command.clone()
	out.argument_handler = handler
	return out
}

pub fn command_filename(command Command, handler ArgumentHandler) Command {
	mut out := command.clone()
	out.argument_handler = handler
	out.has_filename = true
	return out
}

pub fn command_range(command Command, handler RangeHandler) Command {
	mut out := command.clone()
	out.range_handler = handler
	return out
}

pub fn command_default_range(command Command, range CommandRange) Command {
	mut out := command.clone()
	out.default_range = range
	return out
}

pub fn get_parsed_query(command &Command, query &string) ParsedQueryResult {
	if !query.starts_with(command.prefix) { return ParsedQueryResult{} }
	chars := query[command.prefix.len..].runes()
	suffix := command.suffix.runes()
	mut at := 0
	for at < chars.len && at < suffix.len && chars[at] == suffix[at] { at++ }
	rest := chars[at..].string()
	has_bang := rest.starts_with('!')
	rest_without_bang := if has_bang { rest[1..].clone() } else { rest.clone() }
	has_space := rest_without_bang.starts_with(' ')
	if !has_bang && !has_space && rest_without_bang.len > 0 { return ParsedQueryResult{} }
	return ParsedQueryResult{ values: [ParsedQuery{ args: trim_start(&rest_without_bang), has_bang: has_bang, has_space: has_space }] }
}

pub fn act_on_range(value Action, range CommandRange) Action {
	return prepend_action(ActionNode{ kind: .with_range, range: range, restore_selection: true }, value)
}

pub fn select_range(value Action, range CommandRange) Action {
	return prepend_action(ActionNode{ kind: .with_range, range: range }, value)
}

pub fn wrap_count(value Action, range CommandRange) ActionResult {
	if count := range_as_count(range) {
		return one_action(prepend_action(ActionNode{ kind: .with_count, count: count }, value))
	}
	consume_action(value)
	return no_action()
}

fn apply_arguments(value Action, args string, handler ArgumentHandler) ActionResult {
	match handler {
		.none {
			consume_action(value)
			return no_action()
		}
		.save {
			intent := value.nodes[0].save_intent
			return one_action(node_action(ActionNode{ kind: .save, text: args, save_intent: intent }))
		}
		.edit { return one_action(node_action(ActionNode{ kind: .edit, text: args })) }
		.read { return one_action(node_action(ActionNode{ kind: .read, text: args })) }
		.split_horizontal, .split_vertical {
			return one_action(node_action(ActionNode{ kind: .split, text: args, flag: handler == .split_vertical }))
		}
		.normal { return one_action(node_action(ActionNode{ kind: .normal, text: args })) }
		.marks { return one_action(node_action(ActionNode{ kind: .delete_marks, text: args })) }
		.reflow {
			if args.len == 0 { return no_action() }
			mut parsed := u64(0)
			mut at := 0
			if args[0] == `+` { at++ }
			if at == args.len { return no_action() }
			for at < args.len {
				c := args[at]
				if c < `0` || c > `9` { return no_action() }
				digit := u64(c - `0`)
				if parsed > (u64(0xffffffffffffffff) - digit) / 10 { return no_action() }
				parsed = parsed * 10 + digit
				at++
			}
			return one_action(node_action(ActionNode{ kind: .external, name: 'vim::Rewrap', number: parsed }))
		}
	}
}

fn apply_range(value Action, range CommandRange, handler RangeHandler) ActionResult {
	match handler {
		.none {
			consume_action(value)
			return no_action()
		}
		.save, .read, .normal {
			mut out := value.clone()
			out.nodes[0].range = range
			return one_action(out)
		}
		.select_range { return one_action(select_range(value, range)) }
		.act_on_range { return one_action(act_on_range(value, range)) }
		.count { return wrap_count(value, range) }
		.yank {
			consume_action(value)
			return one_action(node_action(ActionNode{ kind: .yank, range: range }))
		}
	}
}

pub fn parse_command(command &Command, query &string, range ?CommandRange, resolver &Resolver) !ActionResult {
	parsed_results := get_parsed_query(command, query)
	if parsed_results.values.len == 0 { return no_action() }
	parsed := &parsed_results.values[0]
	mut selected := []Action{}
	if parsed.has_bang && command.bang_actions.len > 0 {
		selected << command.bang_actions[0].clone()
	} else if command.actions.len > 0 {
		selected << command.actions[0].clone()
	} else if command.action_name.len > 0 {
		built := resolver.build(resolver.context_id, &command.action_name)!
		if built.values.len == 0 { return no_action() }
		selected << built.values[0].clone()
	} else {
		return no_action()
	}
	original := selected.pop()
	mut applied := []Action{}
	if parsed.args.len == 0 {
		applied << original
	} else {
		args := if command.has_filename { trim_text(&parsed.args) } else { parsed.args.clone() }
		result := apply_arguments(original, args, command.argument_handler)
		if result.values.len == 0 { return no_action() }
		applied << result.values[0].clone()
	}
	value := applied.pop()
	effective := range or { command.default_range or { return one_action(value) } }
	return apply_range(value, effective, command.range_handler)
}

pub fn generate_positions(text &string, query &string) []int {
	chars := query.runes()
	mut result := []int{}
	if chars.len == 0 { return result }
	mut at := 0
	mut offset := 0
	for c in text.runes() {
		if c == chars[at] {
			result << offset
			at++
			if at == chars.len { break }
		}
		offset += c.str().len
	}
	return result
}

pub fn parse_shell(query &string, range ?CommandRange) ActionResult {
	bang := query.index('!') or { return no_action() }
	prefix := query[..bang].clone()
	before := trim_text(&prefix)
	if !'read'.starts_with(before) { return no_action() }
	after := query[bang + 1..].clone()
	return one_action(node_action(ActionNode{ kind: .shell_exec, text: trim_text(&after), range: range, flag: before.len > 0 }))
}
