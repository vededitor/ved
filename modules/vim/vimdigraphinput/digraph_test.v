// vtest vflags: -ownership
module vimdigraphinput

import sync.arc
import modules.vim.vimdigraph

struct TestHost {
mut:
	inserted string
	ignored string
	deferred []Keystroke
	errors []string
	registered bool
}
fn (_ &TestHost) parse_keystroke(value &string) ?Keystroke {
	if *value == 'invalid' { return none }
	return Keystroke{key: value.clone()}
}
fn (mut host TestHost) register_literal_action() { host.registered = true }
fn (mut host TestHost) insert(value &string) { host.inserted += *value }
fn (mut host TestHost) input_ignored(value arc.Arc[string]) { host.ignored += *value.get() }
fn (mut host TestHost) defer_keystroke(value Keystroke) { host.deferred << value }
fn (mut host TestHost) log_error(value &string) { host.errors << value.clone() }

fn feed(mut vim Vim, text string, mut host TestHost) {
	mut prefix := ''.to_owned()
	if vim.operators.len > 0 {
		if current := vim.operators[vim.operators.len - 1].prefix { prefix = current.clone() }
	}
	vim.handle_literal_input(prefix, &text, mut host)
}

fn test_digraph_lookup_precedence_reversal_and_shared_values() {
	default_entries := [Digraph{first: `o`, second: `:`, codepoint: 0xf6}]
	mut defaults := map[string]arc.Arc[string]{}
 default_digraphs(&default_entries, mut defaults)
 settings := Digraphs{defaults: defaults, custom: {
		':o': arc.new('override'.to_owned())
		':)': arc.new('👨‍💻'.to_owned())
	}}
	assert *lookup_digraph(`o`, `:`, &settings).get() == 'ö'
	assert *lookup_digraph(`:`, `o`, &settings).get() == 'override'
	assert *lookup_digraph(`)`, `:`, &settings).get() == '👨‍💻'
	assert *lookup_digraph(`a`, `z`, &settings).get() == 'z'
	mut vim := Vim{operators: [Operator{kind: .other}]}
	mut host := TestHost{}
	register(mut host)
	assert host.registered
	vim.insert_digraph(`o`, `:`, &settings, mut host)
	assert host.inserted == 'ö' && vim.operators.len == 0
	vim.input_enabled = false
	vim.insert_digraph(`:`, `)`, &settings, mut host)
	assert host.ignored == '👨‍💻'
}

fn test_literal_radices_unicode_overflow_newline_and_suffix() {
	mut vim := Vim{}
	mut host := TestHost{}
	for key in ['0', '0', '0', 'x', '6', '5', 'U', '1', 'F', '6', '4', '0', ' '] { feed(mut vim, key.clone(), mut host) }
	assert host.inserted == '\x00e🙀 '
	for key in ['o', '7', '7', '7'] { feed(mut vim, key.clone(), mut host) }
	assert host.inserted.ends_with('ÿ')
	for key in ['u', 'D', '8', '0', '0'] { feed(mut vim, key.clone(), mut host) }
	assert host.inserted.ends_with('�')
	for key in ['0', '1', '0'] { feed(mut vim, key.clone(), mut host) }
	assert host.inserted.ends_with('\x00')
	for key in ['9', 'f', 'f'] { feed(mut vim, key.clone(), mut host) }
	assert host.inserted.ends_with('ÿ')
	for key in ['x', 'z'] { feed(mut vim, key.clone(), mut host) }
	assert host.inserted.ends_with('z')
}

fn test_keystrokes_flush_pending_literals_and_defer_bindings() {
	mut vim := Vim{operators: [Operator{kind: .literal, prefix: '9'}]}
	mut host := TestHost{}
	vim.handle_literal_keystroke(&KeystrokeEvent{keystroke: Keystroke{key: 'escape'}}, '9'.to_owned(), mut host)
	assert host.inserted == '\t' && host.deferred.len == 1
	vim.operators << Operator{kind: .literal, prefix: ''}
	vim.handle_literal_keystroke(&KeystrokeEvent{keystroke: Keystroke{key: 'x', key_char: `x`}}, ''.to_owned(), mut host)
	assert vim.operators.len == 1 && host.deferred.len == 1
	vim.operators = [Operator{kind: .literal, prefix: 'x65'}]
	vim.literal(&Literal{keystroke: 'escape', character: `\x1b`}, mut host)
	assert host.inserted == '\te' && host.deferred.len == 2
	vim.literal(&Literal{keystroke: 'escape', character: `\x1b`}, mut host)
	assert host.errors.len == 1
}

fn test_builtin_table_matches_every_pinned_pair() {
	settings := Digraphs{}
	assert settings.defaults.len == vimdigraph.default_count()
	for entry in vimdigraph.default_digraphs {
		text := lookup_digraph(entry.first, entry.second, &settings)
		assert *text.get() == rune(entry.codepoint).str()
	}
	forward := lookup_digraph(`o`, `:`, &settings)
	reverse := lookup_digraph(`:`, `o`, &settings)
	assert *forward.get() == 'ö'
	assert arc.ptr_eq(&forward, &reverse)
	assert *lookup_digraph(`N`, `U`, &settings).get() == '\x00'
}

fn test_custom_entries_override_only_the_matching_order() {
	settings := Digraphs{custom: {':o': arc.new('custom'.to_owned())}}
	assert *lookup_digraph(`o`, `:`, &settings).get() == 'ö'
	assert *lookup_digraph(`:`, `o`, &settings).get() == 'custom'
	mut vim := Vim{}
	mut host := TestHost{}
	for pair in ["a'", 'e`', 'i:', 'o~', 'u-'] {
		vim.operators << Operator{kind: .other}
		vim.insert_digraph(rune(pair[0]), rune(pair[1]), &settings, mut host)
	}
	assert host.inserted == 'áèïõū'
	assert vim.operators.len == 0
}

fn retained_digraph() arc.Arc[string] {
	settings := Digraphs{}
	return lookup_digraph(`o`, `:`, &settings)
}

fn test_lookup_outlives_builtin_index() {
	text := retained_digraph()
	assert *text.get() == 'ö'
	assert text.strong_count() == 1
}
