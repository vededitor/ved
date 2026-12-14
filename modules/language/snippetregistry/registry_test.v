// vtest vflags: -ownership
module snippetregistry

import sync.arc

fn (registry &SnippetRegistry) register(path string, contents string) ! {
	registry.register_snippets(&path, &contents)!
}

fn (registry &SnippetRegistry) lookup(kind string) []arc.Arc[Snippet] {
	return registry.get_snippets(&kind)
}

fn test_languages_file_order_and_replacement() ! {
	registry := new_registry()
	assert registry.lookup('unknown').len == 0
	assert registry.lookup('').len == 0
	registry.register('a/ruby.json', r'{"For":{"prefix":"for","body":"for ${1:i}"}}')!
	registry.register('b/ruby.json', '{"Alt":{"prefix":["for","floop"],"body":"loop"}}')!
	registry.register('rust.json', '{"Rust":{"body":"fn"}}')!
	before := registry.lookup('ruby')
	assert before.len == 2
	assert before[0].strong_count() == 2
	assert before[0].get().name == 'For'
	assert before[0].get().prefix == ['for']
	assert before[1].get().prefix == ['for', 'floop']
	registry.register('a/ruby.json', '{"While":{"prefix":"while","body":"while"}}')!
	after := registry.lookup('ruby')
	assert after.len == 2
	assert after[0].get().name == 'While'
	assert after[1].get().name == 'Alt'
	assert before[0].strong_count() == 1
	assert before[0].get().body == r'for ${1:i}'
	rust := registry.lookup('rust')
	assert rust.len == 1
	assert rust[0].get().prefix == ['Rust']
	registry.register('a/ruby.json', '{}')!
	assert registry.lookup('ruby').len == 1
}

fn test_global_file_jsonc_and_multiline_fields() ! {
	registry := new_registry()
	registry.register('ext/snippets.json', '{
		// All languages
		"Hello": {"prefix":null, "body":["one","two"], "description":["a","b"],},
	}')!
	all := registry.lookup('')
	assert all.len == 1
	assert all[0].get().prefix == ['Hello']
	assert all[0].get().body == 'one\ntwo'
	assert (all[0].get().description or { '' }) == 'a\nb'
	assert registry.lookup('snippets').len == 0
	registry.register('ext/source.js.json', '{"JS":{"body":"ok"}}')!
	assert registry.lookup('source.js').len == 1
}

fn test_file_errors_preserve_previous_registration_and_invalid_bodies_are_skipped() ! {
	registry := new_registry()
	registry.register('v.json', r'{"bad":{"body":"${1"},"good":{"body":"ok"}}')!
	for invalid in ['{', '[]', '{"missing":{}}', '{"x":{"body":42}}',
		'{"x":{"body":"one","body":"two"}}', '{"x":{"body":"a","prefix":[1]}}',
		'{"valid":{"body":"ok"},"invalid":{"body":[null]}}'] {
		mut rejected := false
		registry.register('v.json', invalid.clone()) or { rejected = true }
		assert rejected
		items := registry.lookup('v')
		assert items.len == 1
		assert items[0].get().name == 'good'
	}
}

fn test_application_slots_share_handles_and_can_be_reset() ! {
	mut app := App{}
	if _ := try_global(&app) { assert false }
	init_global(mut app)
	first := global(&app)
	second := try_global(&app) or { panic('missing global') }
	first.register('v.json', '{"test":{"body":"ok"}}')!
	assert second.lookup('v').len == 1
	init_global(mut app)
	fresh := global(&app)
	assert fresh.lookup('v').len == 0
	assert first.lookup('v').len == 1
}
