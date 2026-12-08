// vtest vflags: -ownership
module keymapcontext

fn test_defaults_primary_secondary_and_first_assignment() {
	mut context := new_with_defaults(.free_bsd)
	context.add('Editor')
	context.set('mode', 'normal')
	context.set('mode', 'insert')
	context.add('Editor')
	borrowed_literal_1 := 'os'
	assert context.get(&borrowed_literal_1)? == 'linux'
	borrowed_literal_2 := 'mode'
	assert context.get(&borrowed_literal_2)? == 'normal'
	primary := context.primary()?
	assert primary.key() == 'Editor'
	assert primary.value() == none
	secondary := context.secondary()
	assert secondary.len == 2 && secondary[0].key() == 'os' && secondary[1].key() == 'mode'
	assert context.str() == 'os=linux Editor mode=normal'
}

fn test_context_parse_extend_clear_and_unicode() {
	borrowed_literal_3 := '  Editor mode = visible 窗口=打开 '
	mut context := parse_context(&borrowed_literal_3)!
	borrowed_literal_4 := 'Pane mode=hidden other=yes'
	other := parse_context(&borrowed_literal_4)!
	context.extend(&other)
	borrowed_literal_5 := 'mode'
	assert context.get(&borrowed_literal_5)? == 'visible'
	borrowed_literal_6 := '窗口'
	assert context.get(&borrowed_literal_6)? == '打开'
	borrowed_literal_7 := 'Pane'
	assert context.contains(&borrowed_literal_7)
	borrowed_literal_8 := 'other'
	assert context.get(&borrowed_literal_8)? == 'yes'
	context.clear()
	assert context.is_empty()
	assert is_identifier_char(rune(0x345)) // Other_Alphabetic combining mark.
}

fn test_context_parser_rejects_nonprogressing_invalid_punctuation() {
	borrowed_literal_9 := 'Editor @'
	if _ := parse_context(&borrowed_literal_9) {
		assert false
	}
	borrowed_literal_10 := 'mode='
	borrowed_literal_11 := 'mode'
	assert parse_context(&borrowed_literal_10)!.get(&borrowed_literal_11)? == ''
}

fn test_predicate_precedence_and_formatter_round_trip() {
	borrowed_literal_12 := 'Workspace > Editor && mode == normal || Terminal'
	predicate := parse_predicate(&borrowed_literal_12)!
	assert predicate.kind == .descendant
	assert predicate.children[1].kind == .or_
	assert predicate.str() == 'Workspace > (Editor && mode == normal) || Terminal'
	formatted := predicate.str()
	parsed := parse_predicate(&formatted)!
	assert predicate.equals(&parsed)
	borrowed_literal_13 := 'A && (B && C)'
	assert parse_predicate(&borrowed_literal_13)!.str() == 'A && B && C'
	borrowed_literal_14 := 'A || (B || C)'
	assert parse_predicate(&borrowed_literal_14)!.str() == 'A || B || C'
}

fn test_predicate_context_depth_and_global_negation() {
	borrowed_literal_15 := 'Workspace'
	borrowed_literal_16 := 'Pane'
	borrowed_literal_17 := 'Editor mode=normal'
	contexts := [parse_context(&borrowed_literal_15)!, parse_context(&borrowed_literal_16)!,
		parse_context(&borrowed_literal_17)!]
	borrowed_literal_18 := 'Editor && mode == normal'
	assert parse_predicate(&borrowed_literal_18)!.eval(&contexts)
	borrowed_literal_19 := 'Workspace > Pane > Editor'
	assert parse_predicate(&borrowed_literal_19)!.eval(&contexts)
	borrowed_literal_20 := 'Pane'
	assert parse_predicate(&borrowed_literal_20)!.depth_of(&contexts)? == 2
	borrowed_literal_21 := '!Workspace'
	assert !parse_predicate(&borrowed_literal_21)!.eval(&contexts)
	borrowed_literal_22 := 'Pane > !Workspace'
	assert parse_predicate(&borrowed_literal_22)!.eval(&contexts)
	borrowed_literal_23 := 'mode != insert'
	assert parse_predicate(&borrowed_literal_23)!.eval(&contexts)
	borrowed_literal_24 := 'missing != value'
	assert parse_predicate(&borrowed_literal_24)!.eval(&contexts)
	empty := []KeyContext{}
	borrowed_literal_25 := '!Editor'
	assert !parse_predicate(&borrowed_literal_25)!.eval(&empty)
}

fn test_predicate_superset_rules() {
	borrowed_literal_26 := 'Editor'
	identifier_editor := parse_predicate(&borrowed_literal_26)!
	borrowed_literal_27 := 'Editor && mode == normal'
	and_predicate := parse_predicate(&borrowed_literal_27)!
	borrowed_literal_28 := 'Pane > Editor'
	descendant := parse_predicate(&borrowed_literal_28)!
	borrowed_literal_29 := 'Editor || Terminal'
	or_predicate := parse_predicate(&borrowed_literal_29)!
	assert identifier_editor.is_superset(&and_predicate)
	assert identifier_editor.is_superset(&descendant)
	assert or_predicate.is_superset(&identifier_editor)
	assert !identifier_editor.is_superset(&or_predicate)
	assert !and_predicate.is_superset(&identifier_editor)
}

fn test_vim_operators_and_invalid_predicates() {
	borrowed_literal_30 := 'vim_operator == >'
	assert parse_predicate(&borrowed_literal_30)!.value == '>'
	borrowed_literal_31 := 'vim_operator == g?'
	assert parse_predicate(&borrowed_literal_31)!.value == 'g?'
	borrowed_literal_32 := 'vim_operator == "'
	assert parse_predicate(&borrowed_literal_32)!.value == '"'
	borrowed_literal_33 := ', '
	for source in ['', '(', 'A &&borrowed_literal_33A == (B || C)', 'A @ B', '!'] {
		if _ := parse_predicate(&source) {
			assert false
		}
	}
}

fn test_owned_predicate_clone_keeps_independent_tree() {
	borrowed_literal_34 := 'A || B && C'
	predicate := parse_predicate(&borrowed_literal_34)!
	copy := predicate.clone()
	combined := predicate.new_child(identifier('Editor'))
	assert copy.str() == 'A || (B && C)'
	assert combined.children[0].equals(&copy)
}
