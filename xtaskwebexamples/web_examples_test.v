module xtaskwebexamples

struct FakeHost {
mut:
	entries        []DirectoryEntry
	artifacts      []string
	commands       []Command
	files          map[string]string
	logs           []string
	program_status int
	bindgen_fail   string
	write_fail     bool
	server_status  int
}

fn (mut host FakeHost) environment(name &string) ?string {
	return if *name == 'CARGO' { 'custom-cargo'.to_owned() } else { none }
}

fn (mut host FakeHost) output(command Command) !int {
	assert command.program == 'wasm-bindgen'
	assert command.arguments == ['--version']
	return host.program_status
}

fn (mut host FakeHost) read_directory(path &string) ![]DirectoryEntry {
	assert *path == 'crates/gpui/examples'
	mut entries := []DirectoryEntry{}
	for entry in host.entries {
		entries << DirectoryEntry{name: entry.name.clone(), valid_unicode: entry.valid_unicode}
	}
	return entries
}

fn (mut host FakeHost) create_directory(path &string) ! {
	assert path.starts_with('target/web-examples')
}

fn (mut host FakeHost) exists(path &string) bool {
	return path.all_after_last('/').all_before_last('.wasm') in host.artifacts
}

fn (mut host FakeHost) write_file(path &string, contents string) ! {
	if host.write_fail {
		return error('disk full')
	}
	host.files[path.clone()] = contents
}

fn (mut host FakeHost) run(command Command) !int {
	status := if command.program == 'custom-cargo' {
		// --keep-going can fail globally while individual artifacts remain.
		7
	} else if command.program == 'wasm-bindgen' {
		if command.arguments.last() == host.bindgen_fail { 1 } else { 0 }
	} else {
		host.server_status
	}
	host.commands << command
	return status
}

fn (mut host FakeHost) log(message string) {
	host.logs << message
}

fn test_partial_builds_are_sorted_and_missing_and_bindgen_failures_are_skipped() {
	mut host := FakeHost{entries: [DirectoryEntry{name: 'c.rs'}, DirectoryEntry{name: 'b.rs'},
		DirectoryEntry{name: 'a.rs'}, DirectoryEntry{name: 'notes.txt'}, DirectoryEntry{name: '.rs'},
		DirectoryEntry{name: 'invalid.rs', valid_unicode: false}], artifacts: ['a', 'c'],
		bindgen_fail: 'c'}
	report := run_web_examples(WebExamplesArgs{release: true, no_serve: true}, mut host) or { panic(err) }
	assert report.succeeded == ['a']
	assert report.failed == ['b', 'c']
	assert !report.served
	assert host.commands.len == 3
	assert host.commands[0].arguments == ['build', '--target', 'wasm32-unknown-unknown',
		'-p', 'gpui', '--keep-going', '--example', 'a', '--example', 'b', '--example', 'c', '--release']
	assert host.commands[0].environment['RUSTC_BOOTSTRAP'] == '1'
	assert host.commands[1].arguments[0].contains('/release/examples/a.wasm')
	assert host.commands[1].environment['RUSTC_BOOTSTRAP'] == '1'
	assert host.files['target/web-examples/index.html'].contains('1 available')
	assert !host.files['target/web-examples/index.html'].contains('data-name="c"')
	assert host.files['target/web-examples/a/index.html'].contains("import init from './a.js'")
}

fn test_all_failed_and_missing_tool_errors_stop_followup_work() {
	mut missing := FakeHost{program_status: 1}
	run_web_examples(WebExamplesArgs{}, mut missing) or {
		assert err.msg() == '`wasm-bindgen` not found. Install with: cargo install wasm-bindgen-cli'
		assert missing.commands.len == 0
	}
	mut host := FakeHost{entries: [DirectoryEntry{name: 'a.rs'}]}
	run_web_examples(WebExamplesArgs{no_serve: true}, mut host) or {
		assert err.msg() == 'all 1 examples failed to build'
		assert host.files.len == 0
		return
	}
	assert false
}

fn test_server_headers_port_exit_and_file_write_context() {
	mut host := FakeHost{entries: [DirectoryEntry{name: 'hello.rs'}], artifacts: ['hello']}
	report := run_web_examples(WebExamplesArgs{port: 9001}, mut host) or { panic(err) }
	assert report.served
	assert host.commands.last().program == 'python3'
	assert host.commands.last().arguments[1].contains('Cross-Origin-Embedder-Policy')
	assert host.commands.last().arguments[1].contains('Cross-Origin-Opener-Policy')
	assert host.commands.last().arguments[1].contains('("127.0.0.1", 9001)')
	mut fail := FakeHost{entries: [DirectoryEntry{name: 'hello.rs'}], artifacts: ['hello'],
		write_fail: true}
	run_web_examples(WebExamplesArgs{}, mut fail) or {
		assert err.msg() == 'failed to write target/web-examples/hello/index.html: disk full'
		return
	}
	assert false
}

fn test_html_fallback_and_borrowed_names_remain_usable() {
	name := 'hello_web'.to_owned()
	page := make_example_html(&name)
	assert name == 'hello_web'
	assert page.contains("document.getElementById('loading').classList.add('hidden')")
	names := []string{}
	gallery := make_gallery_html(&names)
	assert gallery.contains('0 available')
	assert gallery.contains('src="./hello_web/"')
	assert gallery.contains("history.replaceState(null, '', '#' + name)")
}

fn test_gallery_inserts_placeholder_looking_names_only_once() {
 names := ['a{count}'.to_owned(), 'b{first}'.to_owned()]
 gallery := make_gallery_html(&names)
 assert gallery.contains('data-name="a{count}">a{count}</button>')
 assert gallery.contains('data-name="b{first}">b{first}</button>')
 assert gallery.contains('src="./a{count}/"')
 assert gallery.contains('2 available')
}
