// vtest vflags: -ownership
module proxyallowlist

fn parsed(text string) HostPattern { return parse(&text) or { panic(err) } }

fn matches_text(p &HostPattern, text string) bool { return p.matches(&text) }

fn allows_text(p &Allowlist, text string) bool { return p.allows(&text) }

fn test_parse_canonicalizes_and_matches() {
	for input in [' GitHub.COM. ', 'münchen.de', '*.NPMJS.org'] {
		p := parse(&input) or { panic(err) }
		rendered := p.str()
		again := parse(&rendered) or { panic(err) }
		assert p.kind == again.kind && p.host == again.host
	}
	p := parsed('münchen.de')
	assert p.host == 'xn--mnchen-3ya.de'
	assert matches_text(&p, 'XN--MNCHEN-3YA.DE.')
	w := parsed('*.example.com')
	assert matches_text(&w, 'a.b.EXAMPLE.COM.')
	assert !matches_text(&w, 'example.com')
	assert !matches_text(&w, 'notexample.com')
}

fn test_rejections_and_local_policy() {
	for text in ['', ' ', '*.', 'foo.*.com', '*.*', 'foo..bar', 'example.com..', 'localhost',
		'*.localhost', 'a.localhost', '127.0.0.1', '[::1]', 'fe80::1'] {
		if _ := parse(&text) {
			assert false, text
		}
	}
	p := parsed('1.2.3.example')
	assert p.host == '1.2.3.example'
}

fn test_covers_and_allowlist() {
	w := parsed('*.github.com')
	exact := parsed('api.github.com')
	narrow := parsed('*.api.github.com')
	bare := parsed('github.com')
	assert w.covers(&exact) && w.covers(&narrow)
	assert !w.covers(&bare) && !narrow.covers(&w)
	assert !exact.covers(&narrow)
	list := from_patterns([w, bare])
	assert allows_text(&list, 'github.com') && allows_text(&list, 'api.github.com')
	assert !allows_text(&list, 'example.com')
	assert list.patterns().len == 2
	assert empty().is_deny_all()
	all := any_host()
	assert allows_text(&all, 'anything') && all.allows_any()
}
