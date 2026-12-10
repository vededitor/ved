// vtest vflags: -ownership
module vimdigraphinput

import sync.arc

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
