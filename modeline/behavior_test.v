module modeline

fn parsed(lines []string) ModelineSettings {
	return parse_modeline(&lines, &[]string{}) or { panic('expected settings') }
}

fn test_no_modelines_and_invalid_markers() {
	for line in ['This is regular content', 'ex: filetype=shell', 'avim:ft=rust',
		'/* vim700: set ft=c: */', '/* vim>702: set ft=c: */', 'vim: set :',
		'example: this could be confused with ex:', '-*--*-'] {
		assert parse_modeline(&[line], &[]string{}) == none
	}
}

fn test_emacs_bare_and_properties() {
	bare := parsed(['/* -*- rust -*- */'])
	assert bare.mode or { '' } == 'rust'
	s := parsed(['/* -*- mode: rust; tab-width: 4; indent-tabs-mode: nil; c-basic-offset: 2; fill-column: 90; electric-indent-mode: t; require-final-newline: t; show-trailing-whitespace: nil; -*- */'])
	assert s.mode or { '' } == 'rust'
	assert s.tab_size or { 0 } == 4
	assert s.indent_size or { 0 } == 2
	assert s.preferred_line_length or { 0 } == 90
	assert !(s.hard_tabs or { true })
	assert s.auto_indent or { false }
	assert s.ensure_final_newline or { false }
	assert !(s.show_trailing_whitespace or { true })
}

fn test_emacs_precedence_and_last_block_override() {
	first := ['# vim: set ft=wrong:', '# -*- require-final-newline: t; -*-', '# -*- mode: ignored; -*-']
	last := ['/* Local Variables: */', '/* mode: old-c */', '/* mode: c */', '/* End: */',
		'/* mode: ignored */']
	s := parse_modeline(&first, &last) or { panic('expected settings') }
	assert s.mode or { '' } == 'c'
	assert s.ensure_final_newline or { false }
	assert s.tab_size == none
}

fn test_local_variables_prefix_suffix_and_continuation() {
	last := ['# Local Variables:', '# compile-command: "cc foo.c -Dfoo=bar -Dhack=whatever \\',
		'#   -Dmumble=blaah"', '# End:']
	s := parse_modeline(&[]string{}, &last) or { panic('expected settings') }
	assert s.emacs_extra_variables == [EmacsVariable{'compile-command', '"cc foo.c -Dfoo=bar -Dhack=whatever -Dmumble=blaah"'}]
	broken := ['/* Local Variables: */', '/* mode: c */', '# tab-width: 9', '/* mode: wrong */']
	b := parse_modeline(&[]string{}, &broken) or { panic('expected settings') }
	assert b.mode or { '' } == 'c'
	assert b.tab_size == none
}

fn test_numeric_boundaries_and_unicode_emacs_keys() {
	s := parsed(['-*- tab-width: 0; c-basic-offset: 4294967296; fill-column: -1; MODE: rust; CUSTOM: yes; -*-'])
	assert s.tab_size == none
	assert s.indent_size == none
	assert s.preferred_line_length == none
	assert s.mode or { '' } == 'rust'
	assert s.emacs_extra_variables == [EmacsVariable{'custom', 'yes'}]
	good := parsed(['-*- tab-width: +4; python-indent-offset: 4294967295; -*-'])
	assert good.tab_size or { 0 } == 4
	assert good.indent_size or { 0 } == u32(4294967295)
}

fn test_vim_first_form_and_whitespace() {
	for line in ['vi:noai:sw=3 ts=6', '  vi:noai:sw=3:ts=6', '\u2003vi:noai:sw=3\u2003ts=6'] {
		s := parsed([line])
		assert !(s.auto_indent or { true })
		assert s.indent_size or { 0 } == 3
		assert s.tab_size or { 0 } == 6
	}
	ex := parsed(['\tex: filetype=shell'])
	assert ex.mode or { '' } == 'shell'
}

fn test_vim_second_form_and_short_set() {
	for line in ['/* vim: set ai tw=75: */', '/* Vim: set ai tw=75: */', '// vi: se ai tw=75: ignored'] {
		s := parsed([line])
		assert s.auto_indent or { false }
		assert s.preferred_line_length or { 0 } == 75
		assert s.vim_extra_variables.len == 0
	}
}

fn test_vim_flags_and_extras() {
	s := parsed(['vim: set ft=python ts=8 sw=4 noet noai noeol encoding=utf-8 wrap:'])
	assert s.mode or { '' } == 'python'
	assert s.tab_size or { 0 } == 8
	assert s.indent_size or { 0 } == 4
	assert s.hard_tabs or { false }
	assert !(s.auto_indent or { true })
	assert !(s.ensure_final_newline or { true })
	assert s.vim_extra_variables.len == 2
	assert s.vim_extra_variables[0].name == 'encoding'
	assert s.vim_extra_variables[0].value or { '' } == 'utf-8'
	assert s.vim_extra_variables[1].name == 'wrap'
	assert s.vim_extra_variables[1].value == none
}

fn test_vim_colon_escaping_and_trailing_backslash() {
	s := parsed([r"/* vim: set fdm=expr fde=getline(v\:lnum)=~'{'?'>1'\:'1': */"])
	assert s.vim_extra_variables.len == 2
	assert s.vim_extra_variables[1].value or { '' } == "getline(v:lnum)=~'{'?'>1':'1'"
	trailing := 'a:b\\'
	assert split_colon_unescape(&trailing) == ['a', 'b\\']
	escaped := 'a\\:b:c'
	assert split_colon_unescape(&escaped) == ['a:b', 'c']
}

fn test_first_vim_regex_precedence_and_first_emacs_wins() {
	s := parsed(['vim:ft=first /* Vim: set ft=second: */'])
	assert s.mode or { '' } == 'second'
	e := parsed(['vim:ft=vim', '-*- mode: emacs; -*-', '-*- mode: ignored; -*-'])
	assert e.mode or { '' } == 'emacs'
}

fn test_last_vim_fallback_and_retained_results() {
	last := ['/* vim: set ft=c: */']
	s := parse_modeline(&[]string{}, &last) or { panic('expected settings') }
	assert s.mode or { '' } == 'c'
	first := ['vim:ft=first']
	p := parse_modeline(&first, &last) or { panic('expected settings') }
	assert p.mode or { '' } == 'first'
	cloned := p.clone()
	assert cloned.mode or { '' } == 'first'
}

fn test_emacs_regex_newline_whitespace_and_later_delimiter() {
	s := parsed(['-*-\n rust \n-*-'])
	assert s.mode or { '' } == 'rust'
	later := parsed(['-*-a\nb-*-c-*-'])
	assert later.mode or { '' } == 'c'
	nested := parsed(['-*--*-rust-*-'])
	assert nested.mode or { '' } == '-*-rust'
	assert parse_modeline(&['-*-\n\n-*-'], &[]string{}) == none
}
