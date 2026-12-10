// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

// C and C++ outline items, as Zed's outline.scm for each captures them:
// macro definitions, structs, unions, enums and their enumerators,
// typedefs, function definitions and declarations, and fields. C++ adds
// namespaces, classes, and variable declarations, and keeps storage classes
// and pointer fields that C's query leaves out.

enum CScope {
	file
	record
	block
}

const c_storage_classes = ['static', 'extern', 'register', 'inline', 'thread_local', '__inline']
const c_type_qualifiers = ['const', 'volatile', 'restrict', '_Atomic', 'constexpr', 'constinit', 'consteval', 'mutable']
const c_function_specifiers = ['virtual', 'explicit', 'friend']
const c_primitive_words = ['void', 'char', 'short', 'int', 'long', 'float', 'double', 'signed', 'unsigned', 'bool',
	'_Bool', '_Complex', 'auto', 'wchar_t', 'char8_t', 'char16_t', 'char32_t']
const c_statement_words = ['if', 'for', 'while', 'switch', 'return', 'else', 'do', 'case', 'default', 'goto', 'break',
	'continue', 'try', 'catch', 'throw', 'delete', 'using', 'static_assert', 'sizeof', 'new', 'co_return', 'co_await',
	'co_yield', 'public', 'private', 'protected', 'template', 'typename', 'concept', 'requires', 'asm', '__asm__']
const c_declarator_suffixes = ['const', 'volatile', 'override', 'final', 'noexcept', '&', '&&']

// CDeclarator is one declarator of a declaration, in token indices.
struct CDeclarator {
mut:
	start      int
	pointers   []int
	name_start int
	name_end   int
	// The function parameter list, or -1.
	open  int = -1
	close int = -1
	// The end of the declarator itself, and of its initializer.
	end      int
	init_end int
	plain    bool
}

fn (outline &OutlineScanner) c_kind(index int) bool {
	return outline.identifier(index) || outline.byte(index) == `~`
}

fn (mut outline OutlineScanner) c_file(cpp bool) {
	outline.c_statements(0, outline.tokens.len, .file, cpp)
}

fn (outline &OutlineScanner) row_start(index int) bool {
	return index == 0 || outline.tokens[index - 1].row < outline.tokens[index].row
}

// c_directive_end returns the index after a preprocessor directive, which
// runs to the end of its row and continues after a backslash.
fn (outline &OutlineScanner) c_directive_end(index int, limit int) int {
	mut at := index + 1
	for at < limit && (outline.tokens[at].row == outline.tokens[at - 1].row || outline.byte(at - 1) == `\\`) {
		at++
	}
	return at
}

fn (mut outline OutlineScanner) c_statements(from int, to int, scope CScope, cpp bool) {
	mut at := from
	for at < to {
		ch := outline.byte(at)
		if ch == `#` && outline.row_start(at) {
			end := outline.c_directive_end(at, to)
			if outline.is(at + 1, 'define') && outline.identifier(at + 2) { outline.c_define(at, end) }
			at = end
			continue
		}
		if ch in [`;`, `}`, `)`, `]`] {
			at++
			continue
		}
		// Access specifiers and labels.
		if outline.identifier(at) && outline.byte(at + 1) == `:` && outline.tokens[at + 1].end == outline.tokens[at + 1].start + 1 {
			at += 2
			continue
		}
		end := outline.c_statement_end(at, to)
		outline.c_statement(at, end, scope, cpp)
		at = imax(end, at + 1)
	}
}

// c_statement_end returns the index after a statement: its semicolon, or
// the block that ends a function, a namespace or a control statement.
fn (outline &OutlineScanner) c_statement_end(index int, limit int) int {
	mut at := index
	mut parens := false
	mut assigned := false
	for at < limit {
		ch := outline.byte(at)
		if ch == `;` { return at + 1 }
		if ch == `#` && outline.row_start(at) && at > index { return at }
		if ch == `=` { assigned = true }
		if ch == `{` {
			end := outline.skip_group(at, limit)
			previous := outline.byte(at - 1)
			body := at > index && ((parens && !assigned && previous != `,`) || previous == `)`
				|| outline.word_in(at - 1, ['else', 'do', 'try', 'override', 'final', 'noexcept', 'const']))
			if body || outline.is(index, 'namespace') || outline.is(index + 1, 'namespace') || outline.is(index, 'extern') {
				return end
			}
			at = end
			continue
		}
		if ch == `(` {
			parens = true
			at = outline.skip_group(at, limit)
			continue
		}
		if ch == `[` {
			at = outline.skip_group(at, limit)
			continue
		}
		at++
	}
	return limit
}

fn (mut outline OutlineScanner) c_define(index int, end int) {
	name := index + 2
	mut captures := [capture(outline.tokens[index].start, outline.tokens[index + 1].end, false),
		outline.token_capture(name, true)]
	// A function-like macro's parameters follow its name directly.
	if outline.byte(name + 1) == `(` && outline.tokens[name + 1].start == outline.tokens[name].end {
		close := outline.skip_group(name + 1, end) - 1
		captures << outline.token_capture(name + 1, false)
		captures << outline.token_capture(close, false)
	}
	// The node ends with the newline.
	mut item_end := outline.tokens[end - 1].end
	if item_end < outline.text.len && (*outline.text)[item_end] == `\n` { item_end++ }
	outline.items << OutlineItem{ start: outline.tokens[index].start, end: item_end, captures: captures }
}

// c_scan finds blocks and records inside a statement that is not a
// declaration.
fn (mut outline OutlineScanner) c_scan(from int, to int, cpp bool) {
	mut at := from
	for at < to {
		if outline.word_in(at, ['struct', 'union', 'enum']) || (cpp && outline.is(at, 'class') && at > 0 && outline.byte(at - 1) != `<`
			&& outline.byte(at - 1) != `,`) {
			next := outline.c_record(at, to, cpp)
			if next > at {
				at = next
				continue
			}
		}
		ch := outline.byte(at)
		if ch == `{` {
			end := outline.skip_group(at, to)
			outline.c_statements(at + 1, end - 1, .block, cpp)
			at = end
			continue
		}
		at++
	}
}

fn (mut outline OutlineScanner) c_statement(from int, to int, scope CScope, cpp bool) {
	mut at := from
	if cpp && outline.is(at, 'template') && outline.byte(at + 1) == `<` {
		at = outline.skip_angles(at + 1, to)
	}
	if cpp && (outline.is(at, 'namespace') || (outline.is(at, 'inline') && outline.is(at + 1, 'namespace'))) {
		outline.c_namespace(at, to)
		return
	}
	if outline.is(at, 'extern') && at + 1 < to && outline.tokens[at + 1].kind == .literal && outline.byte(at + 2) == `{` {
		end := outline.skip_group(at + 2, to)
		outline.c_statements(at + 3, end - 1, .file, cpp)
		return
	}
	if outline.word_in(at, c_statement_words) {
		outline.c_scan(at, to, cpp)
		return
	}
	if outline.is(at, 'typedef') {
		outline.c_typedef(from, at, to, cpp)
		return
	}
	// Specifiers, then the type, then the declarators.
	mut specifiers := []int{}
	for at < to && (outline.word_in(at, c_storage_classes) || outline.word_in(at, c_type_qualifiers)
		|| outline.word_in(at, c_function_specifiers)) {
		specifiers << at
		at++
	}
	type_start := at
	mut type_end := outline.c_type(at, to, cpp)
	// Constructors and destructors have no type.
	if type_end > type_start && scope != .block && outline.byte(type_end) == `(` && type_end == type_start + 1 {
		type_end = type_start
	}
	if outline.byte(type_start) == `~` { type_end = type_start }
	if type_end == type_start && !(scope != .block && outline.c_kind(type_start)) {
		outline.c_scan(from, to, cpp)
		return
	}
	at = type_end
	// Specifiers may follow the type, as in `int const x`.
	for at < to && outline.word_in(at, c_type_qualifiers) {
		specifiers << at
		at++
	}
	mut declarators := []CDeclarator{}
	for at < to {
		declarator := outline.c_declarator(at, to) or { break }
		at = declarator.init_end
		declarators << declarator
		if outline.byte(at) != `,` { break }
		at++
	}
	if declarators.len == 0 {
		drop_owned(specifiers)
		drop_owned(declarators)
		// A record's type already added its items.
		if !outline.word_in(type_start, ['struct', 'union', 'enum', 'class']) { outline.c_scan(from, to, cpp) }
		return
	}
	statement_end := outline.tokens[to - 1].end
	first_end := declarators[0].init_end
	body := if declarators[0].open >= 0 && declarators.len == 1 { outline.c_body(first_end, to) } else { -1 }
	for declarator in declarators {
		mut captures := []OutlineCapture{}
		for specifier in specifiers {
			storage := outline.word_in(specifier, c_storage_classes)
			if outline.word_in(specifier, c_function_specifiers) { continue }
			if cpp || (!storage && declarator.open >= 0) { captures << outline.token_capture(specifier, false) }
		}
		if type_end > type_start {
			captures << capture(outline.tokens[type_start].start, outline.tokens[type_end - 1].end, false)
		}
		if declarator.open >= 0 {
			// Functions: definitions, declarations and methods. Their
			// parameters may name structs.
			outline.c_scan(declarator.open + 1, declarator.close, cpp)
			if declarator.pointers.len > 2 || (!cpp && declarator.pointers.len > 0 && outline.byte(declarator.pointers[0]) == `&`) {
				drop_owned(captures)
				continue
			}
			for pointer in declarator.pointers { captures << outline.token_capture(pointer, false) }
			captures << capture(outline.tokens[declarator.name_start].start, outline.tokens[declarator.name_end - 1].end, true)
			captures << outline.token_capture(declarator.open, false)
			captures << outline.token_capture(declarator.close, false)
			if body >= 0 {
				outline.items << OutlineItem{ start: outline.tokens[from_specifiers(specifiers, type_start)].start,
					end: outline.tokens[body - 1].end, captures: captures }
				outline.c_statements(outline.c_body_open(first_end, to) + 1, body - 1, .block, cpp)
			} else if scope == .record && cpp {
				outline.items << OutlineItem{ start: outline.tokens[declarator.start].start, end: outline.tokens[declarator.end - 1].end,
					captures: captures, root_start: outline.tokens[from].start, root_end: statement_end }
			} else if scope != .record {
				outline.items << OutlineItem{ start: outline.tokens[from_specifiers(specifiers, type_start)].start,
					end: statement_end, captures: captures }
			} else {
				drop_owned(captures)
			}
			continue
		}
		if type_end == type_start {
			drop_owned(captures)
			continue
		}
		if scope == .record {
			// Fields: C names only plain ones, C++ also pointers.
			if !cpp && (!declarator.plain || declarator.pointers.len > 0) {
				drop_owned(captures)
				continue
			}
			if cpp && (!declarator.plain || declarator.pointers.len > 1 || (declarator.pointers.len == 1
				&& outline.byte(declarator.pointers[0]) != `*`)) {
				drop_owned(captures)
				continue
			}
			for pointer in declarator.pointers { captures << outline.token_capture(pointer, false) }
			captures << capture(outline.tokens[declarator.name_start].start, outline.tokens[declarator.name_end - 1].end, true)
			if cpp {
				outline.items << OutlineItem{ start: outline.tokens[declarator.start].start, end: outline.tokens[declarator.end - 1].end,
					captures: captures, root_start: outline.tokens[from].start, root_end: statement_end }
			} else {
				outline.items << OutlineItem{ start: outline.tokens[from].start, end: statement_end, captures: captures }
			}
			continue
		}
		// C++ variables: an identifier, or any declarator with an initializer.
		initialized := declarator.init_end > declarator.end
		if !cpp || !(initialized || (declarator.plain && declarator.pointers.len == 0)) {
			drop_owned(captures)
			continue
		}
		captures << capture(outline.tokens[declarator.start].start, outline.tokens[declarator.end - 1].end, true)
		outline.items << OutlineItem{ start: outline.tokens[declarator.start].start, end: outline.tokens[declarator.init_end - 1].end,
			captures: captures, root_start: outline.tokens[from].start, root_end: statement_end }
	}
	drop_owned(specifiers)
	// Lambdas and blocks in initializers.
	for declarator in declarators {
		if declarator.open < 0 { outline.c_scan(declarator.end, declarator.init_end, cpp) }
	}
	drop_owned(declarators)
}

// from_specifiers returns where a declaration's node starts: at its first
// specifier, or at its type.
fn from_specifiers(specifiers []int, type_start int) int {
	if specifiers.len > 0 { return imin(specifiers[0], type_start) }
	return type_start
}

// c_body returns the index after a function body that follows a
// declarator, or -1 for a declaration.
fn (outline &OutlineScanner) c_body(from int, to int) int {
	open := outline.c_body_open(from, to)
	if open < 0 { return -1 }
	return outline.skip_group(open, to)
}

fn (outline &OutlineScanner) c_body_open(from int, to int) int {
	mut at := from
	for at < to {
		ch := outline.byte(at)
		if ch == `{` { return at }
		if ch == `;` || ch == `=` { return -1 }
		if ch in [`(`, `[`] {
			at = outline.skip_group(at, to)
			continue
		}
		at++
	}
	return -1
}

// c_type returns the index after a type specifier at index, adding the
// items of a struct, union, enum or class that it declares.
fn (mut outline OutlineScanner) c_type(index int, to int, cpp bool) int {
	mut at := index
	if outline.word_in(at, ['struct', 'union', 'enum']) || (cpp && outline.is(at, 'class')) {
		return outline.c_record(at, to, cpp)
	}
	if outline.is(at, 'typename') { at++ }
	if outline.word_in(at, c_primitive_words) {
		for at < to && outline.word_in(at, c_primitive_words) { at++ }
		return at
	}
	if outline.is(at, 'decltype') && outline.byte(at + 1) == `(` { return outline.skip_group(at + 1, to) }
	if outline.is(at, '::') { at++ }
	if !outline.identifier(at) || outline.word_in(at, c_statement_words) { return index }
	for {
		at++
		if cpp && outline.byte(at) == `<` { at = outline.skip_angles(at, to) }
		if outline.is(at, '::') && outline.identifier(at + 1) {
			at++
			continue
		}
		break
	}
	return at
}

// c_record parses a struct, union, enum or class specifier, which is an
// item when it has a name, and returns the index after it.
fn (mut outline OutlineScanner) c_record(index int, to int, cpp bool) int {
	mut at := index + 1
	mut captures := [outline.token_capture(index, false)]
	enumeration := outline.is(index, 'enum')
	if enumeration && cpp && (outline.is(at, 'class') || outline.is(at, 'struct')) {
		captures << outline.token_capture(at, false)
		at++
	}
	mut name := -1
	if outline.identifier(at) && !outline.word_in(at, ['final']) {
		name = at
		at++
		for outline.is(at, '::') && outline.identifier(at + 1) { at += 2 }
		if cpp && outline.byte(at) == `<` { at = outline.skip_angles(at, to) }
	}
	if outline.is(at, 'final') { at++ }
	// A base clause or an enum's underlying type.
	if outline.byte(at) == `:` && outline.tokens[at].end == outline.tokens[at].start + 1 {
		mut base := at + 1
		for base < to && outline.byte(base) !in [`{`, `;`] {
			base = if outline.byte(base) == `<` && cpp { outline.skip_angles(base, to) } else { base + 1 }
		}
		if outline.byte(base) == `{` { at = base }
	}
	mut end := at
	if outline.byte(at) == `{` {
		end = outline.skip_group(at, to)
		if enumeration {
			outline.c_enumerators(at + 1, end - 1)
		} else {
			outline.c_statements(at + 1, end - 1, .record, cpp)
		}
	}
	if name >= 0 {
		captures << outline.token_capture(name, true)
		outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[end - 1].end, captures: captures }
	} else {
		drop_owned(captures)
	}
	return end
}

fn (mut outline OutlineScanner) c_enumerators(from int, to int) {
	mut at := from
	for at < to {
		mut stop := at
		for stop < to && outline.byte(stop) != `,` {
			stop = if outline.byte(stop) in [`(`, `[`, `{`] { outline.skip_group(stop, to) } else { stop + 1 }
		}
		if outline.identifier(at) {
			outline.items << OutlineItem{ start: outline.tokens[at].start, end: outline.tokens[stop - 1].end,
				captures: [outline.token_capture(at, true)] }
		}
		at = stop + 1
	}
}

fn (mut outline OutlineScanner) c_namespace(index int, to int) {
	mut at := index
	mut captures := []OutlineCapture{}
	if outline.is(at, 'inline') {
		captures << outline.token_capture(at, false)
		at++
	}
	captures << outline.token_capture(at, false)
	at++
	mut name_end := at
	for outline.identifier(name_end) || outline.is(name_end, '::') { name_end++ }
	open := outline.find(name_end, to, '{')
	end := if open < to { outline.skip_group(open, to) } else { to }
	if open < to { outline.c_statements(open + 1, end - 1, .file, true) }
	if name_end > at {
		captures << capture(outline.tokens[at].start, outline.tokens[name_end - 1].end, true)
		outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[end - 1].end, captures: captures }
	} else {
		drop_owned(captures)
	}
}

// c_typedef adds a typedef, named by its declarator, and the record its
// type declares.
fn (mut outline OutlineScanner) c_typedef(from int, keyword int, to int, cpp bool) {
	mut at := keyword + 1
	for at < to && outline.word_in(at, c_type_qualifiers) { at++ }
	type_end := outline.c_type(at, to, cpp)
	mut last := to - 1
	if outline.byte(last) == `;` { last-- }
	if type_end <= at || type_end > last {
		outline.c_scan(keyword + 1, to, cpp)
		return
	}
	mut declarator := type_end
	for declarator < last && outline.word_in(declarator, c_type_qualifiers) { declarator++ }
	// The first declarator names the typedef.
	mut stop := declarator
	for stop <= last && outline.byte(stop) != `,` {
		stop = if outline.byte(stop) in [`(`, `[`, `{`] { outline.skip_group(stop, to) } else { stop + 1 }
	}
	outline.items << OutlineItem{ start: outline.tokens[from].start, end: outline.tokens[to - 1].end, captures: [
		outline.token_capture(keyword, false), capture(outline.tokens[declarator].start, outline.tokens[stop - 1].end, true)] }
}

// c_declarator parses a declarator: pointers and references, a name or a
// parenthesized declarator, then parameters or array sizes, and an
// initializer.
fn (outline &OutlineScanner) c_declarator(index int, to int) ?CDeclarator {
	mut at := index
	mut result := CDeclarator{ start: index }
	for at < to && (outline.byte(at) in [`*`, `&`] || outline.is(at, '&&')) {
		result.pointers << at
		at++
		for at < to && outline.word_in(at, c_type_qualifiers) { at++ }
	}
	result.name_start = at
	if outline.byte(at) == `(` && outline.byte(at + 1) in [`*`, `&`, `^`] {
		at = outline.skip_group(at, to)
		result.plain = false
	} else {
		if outline.byte(at) == `~` { at++ }
		if outline.is(at, '::') { at++ }
		if !outline.identifier(at) { return none }
		if outline.is(at, 'operator') {
			at++
			if outline.byte(at) == `(` && outline.byte(at + 1) == `)` {
				at += 2
			} else {
				for at < to && outline.byte(at) != `(` { at++ }
			}
		} else {
			at++
			for {
				if outline.byte(at) == `<` && outline.c_template_arguments(at, to) {
					at = outline.skip_angles(at, to)
				}
				if outline.is(at, '::') && (outline.identifier(at + 1) || outline.byte(at + 1) == `~`) {
					at += if outline.byte(at + 1) == `~` { 3 } else { 2 }
					continue
				}
				break
			}
		}
		result.plain = true
	}
	result.name_end = at
	if result.name_end <= result.name_start { return none }
	if outline.byte(at) == `(` {
		result.open = at
		at = outline.skip_group(at, to)
		result.close = at - 1
		result.plain = false
		if outline.byte(result.name_start) == `(` {
			// A function pointer: the whole declarator is the name.
			result.name_end = at
			result.open = -1
			result.close = -1
		}
		// Qualifiers, a trailing return type, and `= 0` or `= default`.
		for at < to {
			if outline.word_in(at, c_declarator_suffixes) {
				at++
				continue
			}
			if outline.is(at, 'noexcept') && outline.byte(at + 1) == `(` {
				at = outline.skip_group(at + 1, to)
				continue
			}
			if outline.is(at, '->') {
				at++
				for at < to && outline.byte(at) !in [`{`, `;`, `,`, `=`] && !outline.word_in(at, ['override', 'final']) {
					at = if outline.byte(at) == `<` { outline.skip_angles(at, to) } else { at + 1 }
				}
				continue
			}
			break
		}
	}
	for outline.byte(at) == `[` {
		at = outline.skip_group(at, to)
		result.plain = false
	}
	result.end = at
	// The initializer runs to the next comma or the statement's end.
	if outline.byte(at) == `=` || (outline.byte(at) == `{` && result.open < 0) || (outline.byte(at) == `:` && result.open >= 0) {
		if outline.byte(at) == `{` {
			at = outline.skip_group(at, to)
		} else if outline.byte(at) == `:` {
			// A constructor's member initializers precede its body.
			for at < to && outline.byte(at) != `{` {
				at = if outline.byte(at) in [`(`, `[`] { outline.skip_group(at, to) } else { at + 1 }
			}
		} else {
			mut angles := 0
			for at < to && !(outline.byte(at) in [`,`, `;`] && angles == 0) {
				if outline.byte(at) == `<` { angles++ }
				if outline.byte(at) == `>` && angles > 0 { angles-- }
				at = if outline.byte(at) in [`(`, `[`, `{`] { outline.skip_group(at, to) } else { at + 1 }
			}
		}
	}
	result.init_end = at
	return result
}

// c_template_arguments reports whether a `<` opens template arguments that
// close on the same statement, as in `vector<int>`.
fn (outline &OutlineScanner) c_template_arguments(open int, to int) bool {
	end := outline.skip_angles(open, to)
	return end < to && end > open + 1 && outline.byte(end - 1) == `>`
}
