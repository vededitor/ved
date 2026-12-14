// vtest vflags: -ownership
module snippetprovider

import os
import modules.language.snippetregistry
import time

fn temporary_directory() string {
	root := os.join_path(os.temp_dir(), 'zed-snippets-${os.getpid()}-${time.sys_mono_now()}')
	os.mkdir(root) or { panic(err) }
	return root
}

fn register_extensions(mut app snippetregistry.App) ! {
	registry := snippetregistry.global(&app)
	ruby := 'extension/ruby.json'
	local := '{"extension":{"prefix":"log","body":"log"}}'
	registry.register_snippets(&ruby, &local)!
	all := 'extension/snippets.json'
	contents := '{"any":{"body":"all"}}'
	registry.register_snippets(&all, &contents)!
}

fn snippet_names(provider &SnippetProvider, app &App, language string) []string {
	items := provider.snippets_for(&language, app)
	mut output := []string{}
	for i in 0 .. items.len { output << items[i].get().name.clone() }
	return output
}

fn test_order_and_shared_global_watcher() ! {
	root := temporary_directory()
	defer { os.rmdir_all(root) or {} }
	for dir in ['user', 'a', 'z'] {
		os.mkdir(os.join_path(root, dir))!
		os.write_file(os.join_path(root, dir, 'ruby.json'), '{"${dir}":{"prefix":"log","body":"x"}}')!
		os.write_file(os.join_path(root, dir, 'snippets.json'), '{"${dir}-all":{"body":"x"}}')!
	}
	user := os.join_path(root, 'user')
	mut app := init(&user, register_extensions)!
	first := new_provider([os.join_path(root, 'z'), os.join_path(root, 'a'), os.join_path(root, 'z')])
	assert first.directories.len == 2
	assert snippet_names(&first, &app, 'ruby') == ['a', 'z', 'user', 'extension', 'a-all', 'z-all', 'user-all', 'any']
	assert snippet_names(&first, &app, '') == ['a-all', 'z-all', 'user-all', 'any']
	mut second := new_provider([]string{})
	assert snippet_names(&second, &app, 'ruby') == ['user', 'extension', 'user-all', 'any']
	os.rm(os.join_path(user, 'ruby.json'))!
	second.refresh(mut app, 1000)
	assert snippet_names(&first, &app, 'ruby') == ['a', 'z', 'extension', 'a-all', 'z-all', 'user-all', 'any']
}

fn test_poll_recovers_from_missing_directory_and_invalid_edits() ! {
	root := temporary_directory()
	defer { os.rmdir_all(root) or {} }
	dir := os.join_path(root, 'project')
	mut app := App{}
	mut provider := new_provider([dir.clone()])
	os.mkdir(dir)!
	os.mkdir(os.join_path(dir, 'ignored.json'))!
	os.write_file(os.join_path(dir, 'uppercase.JSON'), '{"ignored":{"body":"ignored"}}')!
	path := os.join_path(dir, 'ruby.json')
	os.write_file(path, '{"old":{"body":"ok"}}')!
	provider.refresh(mut app, 999)
	assert snippet_names(&provider, &app, 'ruby').len == 0
	provider.refresh(mut app, 1000)
	language := 'ruby'
	before := provider.snippets_for(&language, &app)
	assert before.len == 1
	assert snippet_names(&provider, &app, 'uppercase').len == 0
	assert before[0].strong_count() == 2
	os.write_file(path, '{')!
	provider.refresh(mut app, 2000)
	assert snippet_names(&provider, &app, 'ruby') == ['old']
	os.write_file(path, r'{"bad":{"body":"${1"},"new":{"body":["one","two"]}}')!
	provider.refresh(mut app, 3000)
	assert snippet_names(&provider, &app, 'ruby') == ['new']
	assert before[0].get().name == 'old'
	assert before[0].strong_count() == 1
	os.rm(path)!
	provider.refresh(mut app, 4000)
	assert snippet_names(&provider, &app, 'ruby').len == 0
}
